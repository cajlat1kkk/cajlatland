// Receives only text-input transactions. No keyboard grab or virtual keyboard.
#include <gio/gio.h>
#include <wayland-client.h>
#include <stdio.h>
#include <signal.h>
#include <sys/signalfd.h>
#include <poll.h>
#include <errno.h>
#include <unistd.h>
#include <glib/gstdio.h>
#include <string.h>
#include "method.h"
#include "runtime.h"

typedef struct {
    struct wl_seat *seat;
    struct zwp_input_method_manager_v2 *manager;
    struct wl_display *display;
    unsigned serial, cursor, last_cursor, fingerprint;
    gboolean active, allowed, fresh, snapshot, stopped;
    char tail[196], manual[4001];
    gboolean selected, removed_word, tracked;
    unsigned rejected_hash, start;
    Focus focus;
    char *pause_file;
} State;

static void reset(State *s) {
    memset(s->tail, 0, sizeof s->tail);
    memset(s->manual, 0, sizeof s->manual);
    s->tracked = FALSE;
    s->selected = FALSE;
    s->fingerprint = 0;
    s->snapshot = FALSE;
}

static void activate(void *data, struct zwp_input_method_v2 *im) {
    State *s = data;
    reset(s);
    s->active = current_focus(&s->focus, TRUE, FALSE);
    // Normal purpose and no hints are the protocol defaults.
    s->allowed = TRUE;
    s->fresh = TRUE;
}
static void deactivate(void *data, struct zwp_input_method_v2 *im) {
    State *s = data;
    reset(s);
    s->active = s->allowed = FALSE;
}
static void surrounding(void *data, struct zwp_input_method_v2 *im, const char *text,
                        uint32_t cursor, uint32_t anchor) {
    State *s = data;
    memset(s->tail, 0, sizeof s->tail);
    s->snapshot = FALSE;
    memset(s->manual, 0, sizeof s->manual);
    if (!s->active || cursor > strlen(text) || anchor > strlen(text)) {
        reset(s);
        return;
    }
    s->selected = cursor != anchor;
    if (s->selected) {
        unsigned length = MAX(cursor, anchor) - MIN(cursor, anchor);
        if (length < sizeof s->manual)
            memcpy(s->manual, text + MIN(cursor, anchor), length);
        s->fingerprint = 0;
        return;
    }
    if (s->tracked && cursor <= s->start) {
        if (cursor == s->start)
            s->removed_word = TRUE;
        else
            s->tracked = FALSE;
    }
    // Keep at most one candidate token and a boundary until done, even if
    // the toolkit sends an entire paragraph. Suppress truncated tokens.
    size_t end = cursor;
    if (end && g_ascii_isspace(text[end - 1]))
        end--;
    size_t start = end;
    while (start && !g_ascii_isspace(text[start - 1]))
        start--;
    if (cursor - start >= sizeof s->tail) {
        s->fingerprint = 0;
        return;
    }
    memcpy(s->tail, text + start, cursor - start);
    memcpy(s->manual, s->tail, cursor - start);
    s->cursor = cursor;
    s->snapshot = TRUE;
}
static void content(void *data, struct zwp_input_method_v2 *im, uint32_t hints, uint32_t purpose) {
    State *s = data;
    s->allowed = (purpose == 0 || purpose == 1) && !(hints & (64u | 128u));
    if (!s->allowed)
        reset(s);
}
static void cause(void *d, struct zwp_input_method_v2 *im, uint32_t reason) {}
static void done(void *data, struct zwp_input_method_v2 *im) {
    State *s = data;
    s->serial++;
    if (!s->active || !s->allowed) {
        reset(s);
        s->fresh = FALSE;
        return;
    }
    if (!s->snapshot) {
        s->fresh = FALSE;
        return;
    }
    size_t n = strlen(s->tail);
    char delim = n ? s->tail[n - 1] : 0;
    gboolean boundary = delim && strchr(" \t\n!?;:,.", delim);
    unsigned full_hash = g_str_hash(s->tail);
    if (boundary)
        s->tail[n - 1] = 0;
    unsigned hash = g_str_hash(s->tail);
    gboolean typed =
        boundary && !s->fresh && s->cursor == s->last_cursor + 1 && hash == s->fingerprint;
    s->fresh = FALSE;
    s->snapshot = FALSE;
    s->last_cursor = s->cursor;
    s->fingerprint = full_hash;
    if (typed && g_utf8_strlen(s->tail, -1) >= 3) {
        Settings options = settings();
        char out[512];
        if (corrected(s->tail, options, out, sizeof out) && same_focus(&s->focus, TRUE)) {
            gboolean rejected = s->tracked && s->removed_word && hash == s->rejected_hash &&
                                s->cursor - n == s->start;
            if (rejected) {
                ignored_word(s->tail, TRUE);
                return;
            }
            s->start = s->cursor - n;
            s->rejected_hash = hash;
            s->tracked = TRUE;
            s->removed_word = FALSE;
            s->manual[0] = 0;
            g_autofree char *insert = g_strdup_printf("%s%c", out, delim);
            zwp_input_method_v2_delete_surrounding_text(im, n, 0);
            zwp_input_method_v2_commit_string(im, insert);
            zwp_input_method_v2_commit(im, s->serial);
            wl_display_flush(s->display);
            const char *group = text_group(out);
            if (options.layout && group && g_strcmp0(group, text_group(s->tail)))
                keyboard_group(group);
        }
    }
    memset(s->tail, 0, sizeof s->tail);
}
static void gesture(State *s, struct zwp_input_method_v2 *im, int sig) {
    Settings options = settings();
    if (!options.enabled)
        return;
    if (sig == SIGWINCH || sig == SIGUSR2) {
        Focus permitted;
        if (!current_focus(&permitted, FALSE, TRUE))
            return;
        if (sig == SIGWINCH) {
            if (options.single)
                keyboard_group(NULL);
        } else if (options.chord) {
            if (g_file_test(s->pause_file, G_FILE_TEST_EXISTS))
                g_unlink(s->pause_file);
            else
                g_file_set_contents(s->pause_file, "1", 1, NULL);
        }
        return;
    }
    if (!options.twice || !s->active || !s->allowed || !*s->manual || !same_focus(&s->focus, TRUE))
        return;
    char out[8004];
    if (!cs_convert(s->manual, !text_group(s->manual) && previous_russian(), out, sizeof out) ||
        strlen(out) > 4000)
        return;
    if (!s->selected)
        zwp_input_method_v2_delete_surrounding_text(im, strlen(s->manual), 0);
    zwp_input_method_v2_commit_string(im, out);
    zwp_input_method_v2_commit(im, s->serial);
    wl_display_flush(s->display);
    const char *group = text_group(out);
    if (group)
        keyboard_group(group);
    memset(s->manual, 0, sizeof s->manual);
}
static void unavailable(void *d, struct zwp_input_method_v2 *im) { ((State *)d)->stopped = TRUE; }
static const struct zwp_input_method_v2_listener listener = {
    activate, deactivate, surrounding, cause, content, done, unavailable};
static void global(void *d, struct wl_registry *r, uint32_t n, const char *iface, uint32_t v) {
    State *s = d;
    if (!s->seat && !strcmp(iface, "wl_seat"))
        s->seat = wl_registry_bind(r, n, &wl_seat_interface, 1);
    if (!strcmp(iface, "zwp_input_method_manager_v2"))
        s->manager = wl_registry_bind(r, n, &zwp_input_method_manager_v2_interface, 1);
}
static void removed(void *d, struct wl_registry *r, uint32_t n) {}
int main(int argc, char **argv) {
    cs_warmup();
    State s = {0};
    struct wl_display *display = wl_display_connect(NULL);
    if (!display)
        return 1;
    s.display = display;
    struct wl_registry *registry = wl_display_get_registry(display);
    static const struct wl_registry_listener globals = {global, removed};
    wl_registry_add_listener(registry, &globals, &s);
    if (wl_display_roundtrip(display) < 0 || !s.manager || !s.seat)
        return 1;
    struct zwp_input_method_v2 *im =
        zwp_input_method_manager_v2_get_input_method(s.manager, s.seat);
    zwp_input_method_v2_add_listener(im, &listener, &s);
    s.pause_file = g_build_filename(g_get_user_runtime_dir(), "cajlatland-switcher.paused", NULL);
    sigset_t mask;
    sigemptyset(&mask);
    sigaddset(&mask, SIGUSR1);
    sigaddset(&mask, SIGUSR2);
    sigaddset(&mask, SIGWINCH);
    sigprocmask(SIG_BLOCK, &mask, NULL);
    int fd = signalfd(-1, &mask, SFD_CLOEXEC);
    if (fd < 0)
        return 1;
    int fifo = gesture_fifo("cajlatland-switcher.shift");
    if (fifo < 0)
        return 1;
    struct pollfd fds[] = {
        {wl_display_get_fd(display), POLLIN, 0}, {fd, POLLIN, 0}, {fifo, POLLIN, 0}};
    while (!s.stopped) {
        if (wl_display_dispatch_pending(display) < 0)
            break;
        fds[0].events = POLLIN;
        if (wl_display_flush(display) < 0) {
            if (errno != EAGAIN)
                break;
            fds[0].events |= POLLOUT;
        }
        if (poll(fds, 3, -1) < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (fds[0].revents & (POLLERR | POLLNVAL | POLLHUP))
            break;
        if ((fds[0].revents & POLLIN) && wl_display_dispatch(display) < 0)
            break;
        if (fds[2].revents & POLLIN) {
            char events[64];
            ssize_t count = read(fifo, events, sizeof events);
            for (ssize_t i = 0; i < count; i++) {
                if (events[i] == 's')
                    gesture(&s, im, SIGWINCH);
                if (events[i] == 'd')
                    gesture(&s, im, SIGUSR1);
                if (events[i] == 'p')
                    gesture(&s, im, SIGUSR2);
            }
        }
        if (fds[1].revents & POLLIN) {
            struct signalfd_siginfo info;
            if (read(fd, &info, sizeof info) == sizeof info)
                gesture(&s, im, info.ssi_signo);
        }
    }
    close(fifo);
    close(fd);
    wl_display_disconnect(display);
    return s.stopped ? 0 : 1;
}
