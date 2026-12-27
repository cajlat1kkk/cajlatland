/* Universal Hyprland input switcher.
 * Receives compositor key events over a non-blocking Unix datagram socket from
 * switcher-shift.lua, synthesizes replacements into ANY focused application
 * (Wayland, XWayland, Firefox, Electron, Chromium, GTK, Qt, SDL, etc.) via
 * zwp_virtual_keyboard_v1, and passively monitors zwp_input_method_v2 and
 * hyprland_lock_notifier_v1 to protect password fields and lockscreens. */
#define _GNU_SOURCE
#include <errno.h>
#include <gio/gio.h>
#include <glib/gstdio.h>
#include <linux/input-event-codes.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/signalfd.h>
#include <sys/socket.h>
#include <unistd.h>
#include <wayland-client.h>
#include <xkbcommon/xkbcommon.h>

#include "lock-notify.h"
#include "method.h"
#include "runtime.h"
#include "virtual-keyboard.h"

#define ECHO_CAP 2048
#define MOD_SHIFT 1u
#define MOD_CTRL 2u
#define MOD_ALT 4u
#define MOD_SUPER 8u

typedef struct {
    uint32_t evdev;
    gboolean shift;
    uint32_t group;
} CharKey;

typedef struct {
    uint32_t xkb_code;
    gint64 expire_us;
} EchoEntry;

typedef struct {
    struct wl_display *display;
    struct wl_seat *seat;
    struct zwp_input_method_manager_v2 *im_mgr;
    struct zwp_input_method_v2 *im;
    struct zwp_virtual_keyboard_manager_v1 *vk_mgr;
    int keymap_fd;
    uint32_t keymap_len;
    struct hyprland_lock_notifier_v1 *lock_mgr;
    struct hyprland_lock_notification_v1 *lock_notif;

    struct xkb_context *xkb_ctx;
    struct xkb_keymap *xkb_km;
    struct xkb_state *xkb_state;
    uint32_t shift_bit, lock_bit;
    uint32_t us_group, ru_group;
    GHashTable *char_map;

    int cur_group; /* logical: 0 = us, 1 = ru */
    gboolean caps_lock;
    gboolean locked;
    gboolean stopped;

    /* Passive zwp_input_method_v2 observer state (password guard + selection). */
    unsigned im_serial;
    gboolean im_active, im_private, im_selected;
    char im_selection[4001];

    /* Cached window focus & live typing buffer (up to 4 tokens on current line). */
    Focus focus;
    gboolean focus_ok;
    gboolean focus_stale;
    char last_event_addr[40];
    GString *buf;
    char last_word[256];
    int last_word_group;
    gint64 last_key_us;
    gint64 last_word_us;

    UndoState undo;

    /* Expected synthetic virtual-keyboard press echo queue. */
    EchoEntry echo[ECHO_CAP];
    size_t echo_head, echo_tail;
    uint32_t vk_time;

    /* Hyprland .socket2.sock line buffer. */
    int hypr_fd;
    GString *hypr_buf;

    char *pause_file;
    char *sock_path;
} State;

static uint32_t xkb_group_for(const State *s, int logical_group) {
    return logical_group == 1 ? s->ru_group : s->us_group;
}

static void clear_typing(State *s, gboolean clear_undo) {
    g_string_truncate(s->buf, 0);
    s->last_word[0] = '\0';
    s->last_word_us = 0;
    if (clear_undo)
        s->undo.active = FALSE;
}

static uint32_t now_ms(State *s) {
    uint32_t ms = (uint32_t)(g_get_monotonic_time() / 1000);
    if (ms <= s->vk_time)
        ms = s->vk_time + 1;
    s->vk_time = ms;
    return ms;
}

static void echo_push(State *s, uint32_t xkb_code) {
    size_t next = (s->echo_tail + 1) % ECHO_CAP;
    if (next == s->echo_head)
        s->echo_head = (s->echo_head + 1) % ECHO_CAP;
    s->echo[s->echo_tail].xkb_code = xkb_code;
    s->echo[s->echo_tail].expire_us = g_get_monotonic_time() + 1200000;
    s->echo_tail = next;
}

static gboolean echo_consume(State *s, uint32_t xkb_code) {
    gint64 now = g_get_monotonic_time();
    while (s->echo_head != s->echo_tail && s->echo[s->echo_head].expire_us < now)
        s->echo_head = (s->echo_head + 1) % ECHO_CAP;
    if (s->echo_head == s->echo_tail)
        return FALSE;
    if (s->echo[s->echo_head].xkb_code == xkb_code) {
        s->echo_head = (s->echo_head + 1) % ECHO_CAP;
        return TRUE;
    }
    return FALSE;
}

static void vk_flush(State *s) {
    while (wl_display_flush(s->display) < 0) {
        if (errno != EAGAIN)
            break;
        struct pollfd pfd = {wl_display_get_fd(s->display), POLLOUT, 0};
        if (poll(&pfd, 1, 5) <= 0)
            break;
    }
}

/* --- XKB keymap & virtual keyboard synthesis --- */

static gboolean setup_xkb_and_vk(State *s) {
    s->xkb_ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    if (!s->xkb_ctx)
        return FALSE;

    XkbRules kr = {0};
    s->us_group = 0;
    s->ru_group = 1;
    struct xkb_rule_names names = {.layout = "us,ru"};
    if (query_xkb_rules(&kr, &s->cur_group, &s->caps_lock) && kr.layout[0]) {
        g_auto(GStrv) groups = g_strsplit(kr.layout, ",", -1);
        int found_us = -1, found_ru = -1;
        for (int i = 0; groups && groups[i]; i++) {
            if (found_us < 0 && !strcmp(groups[i], "us"))
                found_us = i;
            if (found_ru < 0 && !strcmp(groups[i], "ru"))
                found_ru = i;
        }
        if (found_us >= 0 && found_ru >= 0) {
            s->us_group = (uint32_t)found_us;
            s->ru_group = (uint32_t)found_ru;
            names.rules = kr.rules[0] ? kr.rules : NULL;
            names.model = kr.model[0] ? kr.model : NULL;
            names.layout = kr.layout;
            names.variant = kr.variant[0] ? kr.variant : NULL;
            names.options = kr.options[0] ? kr.options : NULL;
        }
    }

    s->xkb_km = xkb_keymap_new_from_names(s->xkb_ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    if (!s->xkb_km) {
        struct xkb_rule_names fallback = {.layout = "us,ru"};
        s->us_group = 0;
        s->ru_group = 1;
        s->xkb_km = xkb_keymap_new_from_names(s->xkb_ctx, &fallback, XKB_KEYMAP_COMPILE_NO_FLAGS);
    }
    if (!s->xkb_km)
        return FALSE;
    s->xkb_state = xkb_state_new(s->xkb_km);
    if (!s->xkb_state)
        return FALSE;

    xkb_mod_index_t shift_i = xkb_keymap_mod_get_index(s->xkb_km, XKB_MOD_NAME_SHIFT);
    xkb_mod_index_t lock_i = xkb_keymap_mod_get_index(s->xkb_km, XKB_MOD_NAME_CAPS);
    s->shift_bit = shift_i != XKB_MOD_INVALID ? (1u << shift_i) : 1u;
    s->lock_bit = lock_i != XKB_MOD_INVALID ? (1u << lock_i) : 2u;

    /* Build reverse table (gunichar, logical_group 0=us/1=ru) -> (evdev_keycode, shift, xkb_group). */
    s->char_map = g_hash_table_new_full(g_direct_hash, g_direct_equal, NULL, g_free);
    xkb_keycode_t min_kc = xkb_keymap_min_keycode(s->xkb_km);
    xkb_keycode_t max_kc = xkb_keymap_max_keycode(s->xkb_km);
    for (uint32_t logical = 0; logical < 2; logical++) {
        uint32_t xkb_grp = logical == 1 ? s->ru_group : s->us_group;
        for (xkb_level_index_t lvl = 0; lvl < 2; lvl++) {
            for (xkb_keycode_t kc = min_kc; kc <= max_kc; kc++) {
                if (kc < 9 || (kc >= 79 && kc <= 91))
                    continue; /* Skip non-evdev and numpad duplicates. */
                const xkb_keysym_t *syms = NULL;
                int n = xkb_keymap_key_get_syms_by_level(s->xkb_km, kc, xkb_grp, lvl, &syms);
                if (n != 1)
                    continue;
                uint32_t ch = xkb_keysym_to_utf32(syms[0]);
                if (ch == 0 || ch < 0x20 || ch > 0xFFFF)
                    continue;
                gpointer key = GUINT_TO_POINTER((ch << 1) | logical);
                if (!g_hash_table_contains(s->char_map, key)) {
                    CharKey *ck = g_new(CharKey, 1);
                    ck->evdev = (uint32_t)(kc - 8);
                    ck->shift = (lvl == 1);
                    ck->group = xkb_grp;
                    g_hash_table_insert(s->char_map, key, ck);
                }
            }
        }
    }

    if (!s->vk_mgr || !s->seat)
        return FALSE;
    char *km_str = xkb_keymap_get_as_string(s->xkb_km, XKB_KEYMAP_FORMAT_TEXT_V1);
    if (!km_str)
        return FALSE;
    size_t km_len = strlen(km_str) + 1;
    int fd = memfd_create("cajlatland-vk-keymap", MFD_CLOEXEC);
    if (fd < 0) {
        free(km_str);
        return FALSE;
    }
    gboolean wrote = (ftruncate(fd, (off_t)km_len) == 0 &&
                      write(fd, km_str, km_len) == (ssize_t)km_len);
    free(km_str);
    if (!wrote) {
        close(fd);
        return FALSE;
    }
    s->keymap_fd = fd;
    s->keymap_len = (uint32_t)km_len;
    return TRUE;
}

static void vk_tap(State *s, struct zwp_virtual_keyboard_v1 *vk, uint32_t evdev, uint32_t mods,
                   uint32_t xkb_group) {
    if (!vk)
        return;
    zwp_virtual_keyboard_v1_modifiers(vk, mods, 0, 0, xkb_group);
    echo_push(s, evdev + 8);
    zwp_virtual_keyboard_v1_key(vk, now_ms(s), evdev, 1);
    zwp_virtual_keyboard_v1_key(vk, now_ms(s), evdev, 0);
    vk_flush(s);
    g_usleep(220);
}

static void vk_backspaces(State *s, struct zwp_virtual_keyboard_v1 *vk, int count) {
    if (!vk || count <= 0)
        return;
    zwp_virtual_keyboard_v1_modifiers(vk, 0, 0, 0, s->us_group);
    for (int i = 0; i < count; i++) {
        echo_push(s, KEY_BACKSPACE + 8);
        zwp_virtual_keyboard_v1_key(vk, now_ms(s), KEY_BACKSPACE, 1);
        zwp_virtual_keyboard_v1_key(vk, now_ms(s), KEY_BACKSPACE, 0);
        vk_flush(s);
        g_usleep(180);
    }
}

static const CharKey *lookup_char(State *s, gunichar ch, uint32_t pref_logical) {
    if (ch > 0xFFFF)
        return NULL;
    const CharKey *ck =
        g_hash_table_lookup(s->char_map, GUINT_TO_POINTER((ch << 1) | pref_logical));
    if (!ck)
        ck = g_hash_table_lookup(s->char_map, GUINT_TO_POINTER((ch << 1) | (1u - pref_logical)));
    return ck;
}

static gboolean can_type_utf8(State *s, const char *utf8) {
    for (const char *p = utf8; *p; p = g_utf8_next_char(p)) {
        gunichar ch = g_utf8_get_char(p);
        if (ch == ' ' || ch == '\t' || ch == '\n')
            continue;
        if (!lookup_char(s, ch, 0))
            return FALSE;
    }
    return TRUE;
}

static void vk_type_utf8(State *s, struct zwp_virtual_keyboard_v1 *vk, const char *utf8,
                         uint32_t pref_logical) {
    if (!vk || !utf8)
        return;
    uint32_t pref_xkb = xkb_group_for(s, (int)pref_logical);
    for (const char *p = utf8; *p; p = g_utf8_next_char(p)) {
        gunichar ch = g_utf8_get_char(p);
        if (ch == ' ') {
            vk_tap(s, vk, KEY_SPACE, 0, pref_xkb);
            continue;
        }
        if (ch == '\t') {
            vk_tap(s, vk, KEY_TAB, 0, pref_xkb);
            continue;
        }
        if (ch == '\n') {
            vk_tap(s, vk, KEY_ENTER, 0, pref_xkb);
            continue;
        }
        const CharKey *ck = lookup_char(s, ch, pref_logical);
        if (!ck)
            continue;
        vk_tap(s, vk, ck->evdev, ck->shift ? s->shift_bit : 0, ck->group);
    }
    zwp_virtual_keyboard_v1_modifiers(vk, 0, 0, 0, pref_xkb);
    vk_flush(s);
}

static void vk_replace(State *s, int del_chars, const char *replacement, uint32_t pref_logical) {
    if (!s->vk_mgr || !s->seat || s->keymap_fd < 0)
        return;
    /* Brief yield so the focused app finishes consuming the triggering key. */
    g_usleep(900);
    struct zwp_virtual_keyboard_v1 *vk =
        zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(s->vk_mgr, s->seat);
    if (!vk)
        return;
    lseek(s->keymap_fd, 0, SEEK_SET);
    zwp_virtual_keyboard_v1_keymap(vk, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, s->keymap_fd,
                                   s->keymap_len);
    vk_backspaces(s, vk, del_chars);
    vk_type_utf8(s, vk, replacement, pref_logical);
    zwp_virtual_keyboard_v1_modifiers(vk, 0, 0, 0, xkb_group_for(s, (int)pref_logical));
    wl_display_roundtrip(s->display);
    zwp_virtual_keyboard_v1_destroy(vk);
    wl_display_roundtrip(s->display);
}

static void set_layout_group(State *s, const char *group_name, gboolean force) {
    if (!group_name || !*group_name)
        return;
    int grp = force ? keyboard_group_force(group_name) : keyboard_group_sync(group_name);
    s->cur_group = grp >= 0 ? grp : (!strcmp(group_name, "ru") ? 1 : 0);
}

/* --- Undo & typing buffer management --- */

static gboolean undo_valid(const State *s, gint64 max_age_us) {
    return s->undo.active && (g_get_monotonic_time() - s->undo.when_us) <= max_age_us &&
           s->focus_ok && !strcmp(s->undo.focus_addr, s->focus.address);
}

static gboolean perform_undo(State *s, gboolean restore_delim, int already_erased_chars) {
    if (!current_focus(&s->focus, FALSE, FALSE) ||
        strcmp(s->undo.focus_addr, s->focus.address) != 0) {
        s->undo.active = FALSE;
        return FALSE;
    }
    s->focus_ok = TRUE;
    s->focus_stale = FALSE;
    gboolean has_delim = !s->undo.delim_erased && s->undo.delim == ' ';
    int total_del =
        (int)g_utf8_strlen(s->undo.repl, -1) + (has_delim ? 1 : 0) - already_erased_chars;
    if (total_del < 0)
        total_del = 0;
    g_autofree char *insert = (restore_delim && has_delim)
                                  ? g_strdup_printf("%s%c", s->undo.orig, s->undo.delim)
                                  : g_strdup(s->undo.orig);
    uint32_t orig_grp = (uint32_t)s->cur_group;
    if (s->undo.orig_group[0])
        orig_grp = !strcmp(s->undo.orig_group, "ru") ? 1u : 0u;
    else {
        const char *g = text_group(s->undo.orig);
        if (g)
            orig_grp = !strcmp(g, "ru") ? 1u : 0u;
    }
    vk_replace(s, total_del, insert, orig_grp);
    const char *restore_grp =
        s->undo.orig_group[0] ? s->undo.orig_group : (s->cur_group == 1 ? "ru" : "us");
    set_layout_group(s, restore_grp, TRUE);
    record_undo_rejection(s->undo.orig);
    s->undo.active = FALSE;
    clear_typing(s, FALSE);
    return TRUE;
}

static void trim_buf_tokens(State *s) {
    /* Keep at most 3 preceding tokens + trailing space (<= 140 bytes). */
    while (s->buf->len > 140) {
        const char *sp = strchr(s->buf->str, ' ');
        if (!sp) {
            g_string_truncate(s->buf, 0);
            return;
        }
        g_string_erase(s->buf, 0, (gssize)(sp - s->buf->str + 1));
    }
    int spaces = 0;
    for (size_t i = 0; i < s->buf->len; i++)
        if (s->buf->str[i] == ' ')
            spaces++;
    while (spaces > 3) {
        const char *sp = strchr(s->buf->str, ' ');
        if (!sp)
            break;
        g_string_erase(s->buf, 0, (gssize)(sp - s->buf->str + 1));
        spaces--;
    }
}

static void update_last_word(State *s, gboolean with_space) {
    const char *text = s->buf->str;
    size_t len = s->buf->len;
    if (len == 0) {
        s->last_word[0] = '\0';
        return;
    }
    const char *end = text + len;
    const char *start = end;
    while (start > text && start[-1] != ' ')
        start--;
    size_t wlen = (size_t)(end - start);
    if (wlen == 0 || wlen + 2 >= sizeof s->last_word) {
        s->last_word[0] = '\0';
        return;
    }
    memcpy(s->last_word, start, wlen);
    if (with_space) {
        s->last_word[wlen] = ' ';
        s->last_word[wlen + 1] = '\0';
    } else {
        s->last_word[wlen] = '\0';
    }
    s->last_word_group = s->cur_group;
    s->last_word_us = g_get_monotonic_time();
}

static gboolean is_modifier_xkb(uint32_t xkb) {
    return xkb == 50 || xkb == 62 ||   /* Shift_L / Shift_R */
           xkb == 37 || xkb == 105 ||  /* Control_L / Control_R */
           xkb == 64 || xkb == 108 ||  /* Alt_L / Alt_R */
           xkb == 133 || xkb == 134 || /* Super_L / Super_R */
           xkb == 92 || xkb == 203;    /* ISO_Level3_Shift / Mode_switch */
}

static gboolean is_nav_or_submit_xkb(uint32_t xkb) {
    return xkb == 36 || xkb == 104 ||  /* Return / KP_Enter */
           xkb == 23 ||                /* Tab */
           xkb == 111 || xkb == 116 || /* Up / Down */
           xkb == 113 || xkb == 114 || /* Left / Right */
           xkb == 110 || xkb == 115 || /* Home / End */
           xkb == 112 || xkb == 117 || /* Page_Up / Page_Down */
           xkb == 118 || xkb == 119;   /* Insert / Delete */
}

static void ensure_focus(State *s) {
    if (s->focus_stale || !s->focus_ok) {
        s->focus_ok = current_focus(&s->focus, FALSE, FALSE);
        s->focus_stale = FALSE;
    }
}

static void handle_key(State *s, uint32_t xkb_code, uint32_t state, uint32_t mods) {
    if (state != 1)
        return; /* Act only on key press. */
    if (echo_consume(s, xkb_code))
        return;
    if (s->locked || s->im_private) {
        clear_typing(s, TRUE);
        return;
    }
    if (xkb_code == 66) { /* Caps_Lock */
        s->caps_lock = !s->caps_lock;
        query_keyboard_state(&s->cur_group, &s->caps_lock);
        return;
    }
    if (is_modifier_xkb(xkb_code))
        return;

    /* Any Ctrl / Alt / Super shortcut invalidates our local cursor estimate. */
    if (mods & (MOD_CTRL | MOD_ALT | MOD_SUPER)) {
        clear_typing(s, TRUE);
        return;
    }

    ensure_focus(s);
    if (!s->focus_ok) {
        clear_typing(s, TRUE);
        return;
    }

    gint64 now = g_get_monotonic_time();
    if (s->last_key_us && (now - s->last_key_us) > 8 * G_USEC_PER_SEC)
        clear_typing(s, FALSE);
    s->last_key_us = now;

    /* Escape: instant undo if an auto-replacement just happened. */
    if (xkb_code == 9) {
        if (s->buf->len == 0 && undo_valid(s, 5 * G_USEC_PER_SEC))
            perform_undo(s, TRUE, 0);
        else
            clear_typing(s, TRUE);
        return;
    }

    /* BackSpace: 1st BackSpace deletes trailing space cleanly; 2nd BackSpace undoes. */
    if (xkb_code == 22) {
        if (s->buf->len == 0 && undo_valid(s, 3500000)) {
            if (!s->undo.delim_erased && s->undo.delim == ' ') {
                s->undo.delim_erased = TRUE;
                return;
            }
            /* The app already processed this 2nd BackSpace (1 char of repl erased). */
            perform_undo(s, FALSE, 1);
            return;
        }
        s->undo.active = FALSE;
        if (s->buf->len > 0) {
            const char *prev = g_utf8_prev_char(s->buf->str + s->buf->len);
            g_string_truncate(s->buf, (gsize)(prev - s->buf->str));
            update_last_word(s, FALSE);
        }
        return;
    }

    /* Navigation / Enter / Tab reset buffer safely (never BackSpace across fields). */
    if (is_nav_or_submit_xkb(xkb_code)) {
        clear_typing(s, TRUE);
        return;
    }

    /* Space: word-completion trigger! */
    if (xkb_code == 65) {
        s->undo.active = FALSE;
        if (s->buf->len == 0 || s->buf->str[s->buf->len - 1] == ' ') {
            clear_typing(s, FALSE);
            return;
        }
        Settings opts = settings();
        if (!opts.enabled || !(opts.layout || opts.typos)) {
            clear_typing(s, FALSE);
            return;
        }
        /* Re-verify focused window right before evaluating/injecting. */
        s->focus_ok = current_focus(&s->focus, FALSE, FALSE);
        s->focus_stale = FALSE;
        if (!s->focus_ok || s->locked || s->im_private) {
            clear_typing(s, TRUE);
            return;
        }

        char out[512];
        size_t replace_bytes = 0;
        unsigned kind = 0;
        if (corrected_phrase(s->buf->str, opts, &replace_bytes, &kind, out, sizeof out) &&
            can_type_utf8(s, out)) {
            const char *orig_slice = s->buf->str + s->buf->len - replace_bytes;
            int orig_chars = (int)g_utf8_strlen(orig_slice, (gssize)replace_bytes);
            const char *target_group = text_group(out);
            const char *source_group = text_group(orig_slice);
            if (!source_group && (kind & 1u) && target_group)
                source_group = !strcmp(target_group, "ru") ? "us" : "ru";
            gboolean switched = opts.layout && (kind & 1u) && target_group &&
                                g_strcmp0(target_group, source_group);
            uint32_t pref_logical = (uint32_t)s->cur_group;
            if (target_group)
                pref_logical = !strcmp(target_group, "ru") ? 1u : 0u;

            g_autofree char *insert = g_strdup_printf("%s ", out);
            vk_replace(s, orig_chars + 1, insert, pref_logical);
            if (switched)
                set_layout_group(s, target_group, TRUE);
            else if (s->cur_group == 1)
                set_layout_group(s, "ru", TRUE);

            s->undo.active = TRUE;
            g_strlcpy(s->undo.orig, orig_slice, sizeof s->undo.orig);
            g_strlcpy(s->undo.repl, out, sizeof s->undo.repl);
            g_strlcpy(s->undo.orig_group, (switched && source_group) ? source_group : "",
                      sizeof s->undo.orig_group);
            s->undo.delim = ' ';
            s->undo.when_us = g_get_monotonic_time();
            g_strlcpy(s->undo.focus_addr, s->focus.address, sizeof s->undo.focus_addr);
            s->undo.delim_erased = FALSE;
            clear_typing(s, FALSE);
            return;
        }

        /* No correction yet: keep recent short words for phrase lookback (e.g. "z yt pyf."). */
        update_last_word(s, TRUE);
        g_string_append_c(s->buf, ' ');
        trim_buf_tokens(s);
        return;
    }

    /* Regular printable key: translate via xkbcommon using active layout & shift/caps. */
    s->undo.active = FALSE;
    uint32_t depressed = (mods & MOD_SHIFT) ? s->shift_bit : 0u;
    uint32_t locked = s->caps_lock ? s->lock_bit : 0u;
    xkb_state_update_mask(s->xkb_state, depressed, 0, locked, 0, 0,
                          xkb_group_for(s, s->cur_group));
    char utf8[16];
    int n = xkb_state_key_get_utf8(s->xkb_state, xkb_code, utf8, sizeof utf8);
    if (n <= 0 || (unsigned char)utf8[0] < 0x20)
        return;

    if (s->buf->len + (size_t)n > 220)
        clear_typing(s, FALSE);
    g_string_append_len(s->buf, utf8, n);
    update_last_word(s, FALSE);
}

/* --- Shift gestures (single Shift, double Shift, chord pause) --- */

static void toggle_layout_now(State *s) {
    int grp = keyboard_group_sync(NULL);
    if (grp >= 0)
        s->cur_group = grp;
}

static void handle_gesture(State *s, char kind) {
    Settings opts = settings();
    if (!opts.enabled || s->locked)
        return;
    if (kind == 's') {
        if (opts.single)
            toggle_layout_now(s);
        return;
    }
    if (kind == 'p') {
        if (opts.chord) {
            if (g_file_test(s->pause_file, G_FILE_TEST_EXISTS))
                g_unlink(s->pause_file);
            else
                g_file_set_contents(s->pause_file, "1", 1, NULL);
        }
        return;
    }
    if (kind != 'd' || !opts.twice)
        return;

    s->focus_ok = current_focus(&s->focus, FALSE, FALSE);
    s->focus_stale = FALSE;

    /* 1. Exact Undo if right after an auto-replacement. */
    if (s->focus_ok && !s->im_selected && !s->im_private && undo_valid(s, 5 * G_USEC_PER_SEC)) {
        perform_undo(s, TRUE, 0);
        return;
    }
    s->undo.active = FALSE;

    /* 2. Active selection reported directly by Wayland text-input. */
    if (s->focus_ok && !s->im_private && s->im_active && s->im_selected && s->im_selection[0]) {
        char out[8004];
        if (cs_convert(s->im_selection, !text_group(s->im_selection) && (s->cur_group == 1), out,
                       sizeof out) &&
            strlen(out) <= 4000) {
            zwp_input_method_v2_commit_string(s->im, out);
            zwp_input_method_v2_commit(s->im, s->im_serial);
            vk_flush(s);
            const char *group = text_group(out);
            if (group)
                set_layout_group(s, group, FALSE);
            s->im_selection[0] = '\0';
            s->im_selected = FALSE;
            clear_typing(s, FALSE);
            return;
        }
    }

    /* 3. Convert the last typed word from our universal key buffer. */
    gint64 now = g_get_monotonic_time();
    if (s->focus_ok && !s->im_private && s->last_word[0] &&
        (now - s->last_word_us) <= 10 * G_USEC_PER_SEC) {
        char out[512];
        if (cs_convert(s->last_word, !text_group(s->last_word) && (s->last_word_group == 1), out,
                       sizeof out) &&
            can_type_utf8(s, out)) {
            int del_chars = (int)g_utf8_strlen(s->last_word, -1);
            const char *group = text_group(out);
            uint32_t pref_logical =
                group ? (!strcmp(group, "ru") ? 1u : 0u) : (uint32_t)s->cur_group;
            vk_replace(s, del_chars, out, pref_logical);
            const char *final_grp = group ? group : (s->cur_group == 1 ? "ru" : "us");
            set_layout_group(s, final_grp, TRUE);
            g_strlcpy(s->last_word, out, sizeof s->last_word);
            s->last_word_group = (int)pref_logical;
            s->last_word_us = g_get_monotonic_time();
            g_string_truncate(s->buf, 0);
            return;
        }
    }

    /* 4. No recent word/undo/selection: treat rapid 2nd Shift tap as a layout toggle. */
    if (opts.single)
        toggle_layout_now(s);
}

static void handle_datagram(State *s, const char *msg) {
    if (!msg || !*msg)
        return;
    if (msg[0] == 'K' && msg[1] == ' ') {
        unsigned code = 0, st = 0, mods = 0;
        if (sscanf(msg + 2, "%u %u %u", &code, &st, &mods) == 3)
            handle_key(s, code, st, mods);
    } else if (msg[0] == 'F') {
        clear_typing(s, TRUE);
        s->im_private = FALSE;
        s->im_selected = FALSE;
        s->im_selection[0] = '\0';
        s->focus_stale = TRUE;
    } else if (msg[0] == 's' || msg[0] == 'd' || msg[0] == 'p') {
        handle_gesture(s, msg[0]);
    }
}

/* --- Hyprland .socket2.sock real-time layout & window events (zero-IPC) --- */

static void handle_hypr_line(State *s, const char *line) {
    if (g_str_has_prefix(line, "activelayout>>")) {
        const char *body = line + strlen("activelayout>>");
        const char *comma = strchr(body, ',');
        if (!comma)
            return;
        if (g_str_has_prefix(body, "hl-virtual-keyboard") || g_str_has_prefix(body, "video-bus") ||
            g_str_has_prefix(body, "power-button") || g_str_has_prefix(body, "sleep-button"))
            return;
        const char *keymap = comma + 1;
        gboolean is_ru = strstr(keymap, "Russian") != NULL || strstr(keymap, "russian") != NULL ||
                         !g_ascii_strncasecmp(keymap, "ru", 2);
        s->cur_group = is_ru ? 1 : 0;
    } else if (g_str_has_prefix(line, "activewindowv2>>")) {
        const char *addr = line + strlen("activewindowv2>>");
        if (strcmp(addr, s->last_event_addr) == 0)
            return;
        g_strlcpy(s->last_event_addr, addr, sizeof s->last_event_addr);
        clear_typing(s, TRUE);
        s->im_private = FALSE;
        s->focus_ok = current_focus(&s->focus, FALSE, FALSE);
        s->focus_stale = FALSE;
    }
}

static void read_hypr_events(State *s) {
    char buf[2048];
    ssize_t n = recv(s->hypr_fd, buf, sizeof buf, 0);
    if (n <= 0) {
        if (n == 0 || (errno != EAGAIN && errno != EWOULDBLOCK)) {
            close(s->hypr_fd);
            s->hypr_fd = -1;
            g_string_truncate(s->hypr_buf, 0);
        }
        return;
    }
    g_string_append_len(s->hypr_buf, buf, n);
    char *nl;
    while ((nl = strchr(s->hypr_buf->str, '\n')) != NULL) {
        size_t len = (size_t)(nl - s->hypr_buf->str);
        *nl = '\0';
        handle_hypr_line(s, s->hypr_buf->str);
        g_string_erase(s->hypr_buf, 0, (gssize)(len + 1));
    }
    if (s->hypr_buf->len > 8192)
        g_string_truncate(s->hypr_buf, 0);
}

/* --- Passive Wayland listeners (password guard, selection, lockscreen) --- */

static void im_activate(void *data, struct zwp_input_method_v2 *im) {
    State *s = data;
    s->im_active = TRUE;
    s->im_private = FALSE;
    s->im_selected = FALSE;
    s->im_selection[0] = '\0';
}
static void im_deactivate(void *data, struct zwp_input_method_v2 *im) {
    State *s = data;
    s->im_active = FALSE;
    s->im_private = FALSE;
    s->im_selected = FALSE;
    s->im_selection[0] = '\0';
}
static void im_surrounding(void *data, struct zwp_input_method_v2 *im, const char *text,
                           uint32_t cursor, uint32_t anchor) {
    State *s = data;
    s->im_selected = FALSE;
    s->im_selection[0] = '\0';
    size_t len = strlen(text);
    if (!s->im_active || cursor > len || anchor > len || cursor == anchor)
        return;
    unsigned span = MAX(cursor, anchor) - MIN(cursor, anchor);
    if (span > 0 && span < sizeof s->im_selection) {
        memcpy(s->im_selection, text + MIN(cursor, anchor), span);
        s->im_selection[span] = '\0';
        s->im_selected = TRUE;
    }
}
static void im_cause(void *d, struct zwp_input_method_v2 *im, uint32_t reason) {}
static void im_content(void *data, struct zwp_input_method_v2 *im, uint32_t hints,
                       uint32_t purpose) {
    State *s = data;
    /* Protect password / pin / hidden / sensitive text fields immediately. */
    gboolean priv = (purpose != 0 && purpose != 1) || (hints & (64u | 128u));
    s->im_private = priv;
    if (priv)
        clear_typing(s, TRUE);
}
static void im_done(void *data, struct zwp_input_method_v2 *im) { ((State *)data)->im_serial++; }
static void im_unavailable(void *data, struct zwp_input_method_v2 *im) {
    State *s = data;
    s->im_active = FALSE;
}
static const struct zwp_input_method_v2_listener im_listener = {
    im_activate, im_deactivate, im_surrounding, im_cause, im_content, im_done, im_unavailable};

static void lock_locked(void *data, struct hyprland_lock_notification_v1 *n) {
    State *s = data;
    s->locked = TRUE;
    clear_typing(s, TRUE);
}
static void lock_unlocked(void *data, struct hyprland_lock_notification_v1 *n) {
    State *s = data;
    s->locked = FALSE;
    clear_typing(s, TRUE);
}
static const struct hyprland_lock_notification_v1_listener lock_listener = {lock_locked,
                                                                           lock_unlocked};

static void global_add(void *d, struct wl_registry *r, uint32_t n, const char *iface, uint32_t v) {
    State *s = d;
    if (!s->seat && !strcmp(iface, "wl_seat"))
        s->seat = wl_registry_bind(r, n, &wl_seat_interface, 1);
    else if (!s->im_mgr && !strcmp(iface, "zwp_input_method_manager_v2"))
        s->im_mgr = wl_registry_bind(r, n, &zwp_input_method_manager_v2_interface, 1);
    else if (!s->vk_mgr && !strcmp(iface, "zwp_virtual_keyboard_manager_v1"))
        s->vk_mgr = wl_registry_bind(r, n, &zwp_virtual_keyboard_manager_v1_interface, 1);
    else if (!s->lock_mgr && !strcmp(iface, "hyprland_lock_notifier_v1"))
        s->lock_mgr = wl_registry_bind(r, n, &hyprland_lock_notifier_v1_interface, 1);
}
static void global_rem(void *d, struct wl_registry *r, uint32_t n) {}

int main(int argc, char **argv) {
    cs_warmup();
    State s = {0};
    s.buf = g_string_sized_new(256);
    s.hypr_buf = g_string_sized_new(512);
    s.hypr_fd = -1;
    s.keymap_fd = -1;

    s.display = wl_display_connect(NULL);
    if (!s.display)
        return 1;
    struct wl_registry *registry = wl_display_get_registry(s.display);
    static const struct wl_registry_listener globals = {global_add, global_rem};
    wl_registry_add_listener(registry, &globals, &s);
    if (wl_display_roundtrip(s.display) < 0 || !s.seat || !s.vk_mgr)
        return 1;

    s.focus_ok = current_focus(&s.focus, FALSE, FALSE);

    if (!setup_xkb_and_vk(&s))
        return 1;

    if (s.im_mgr) {
        s.im = zwp_input_method_manager_v2_get_input_method(s.im_mgr, s.seat);
        zwp_input_method_v2_add_listener(s.im, &im_listener, &s);
    }
    if (s.lock_mgr) {
        s.lock_notif = hyprland_lock_notifier_v1_get_lock_notification(s.lock_mgr);
        hyprland_lock_notification_v1_add_listener(s.lock_notif, &lock_listener, &s);
    }
    wl_display_roundtrip(s.display);

    s.pause_file = g_build_filename(g_get_user_runtime_dir(), "cajlatland-switcher.paused", NULL);
    s.sock_path = g_build_filename(g_get_user_runtime_dir(), "cajlatland-switcher.sock", NULL);

    sigset_t mask;
    sigemptyset(&mask);
    sigaddset(&mask, SIGUSR1);
    sigaddset(&mask, SIGUSR2);
    sigaddset(&mask, SIGWINCH);
    sigaddset(&mask, SIGTERM);
    sigaddset(&mask, SIGINT);
    sigprocmask(SIG_BLOCK, &mask, NULL);
    int sig_fd = signalfd(-1, &mask, SFD_CLOEXEC);
    int fifo_fd = gesture_fifo("cajlatland-switcher.shift");
    int sock_fd = dgram_socket("cajlatland-switcher.sock");
    s.hypr_fd = connect_hypr_events();
    if (sig_fd < 0 || fifo_fd < 0 || sock_fd < 0)
        return 1;

    while (!s.stopped) {
        if (wl_display_dispatch_pending(s.display) < 0)
            break;
        struct pollfd fds[5] = {
            {wl_display_get_fd(s.display), POLLIN, 0},
            {sock_fd, POLLIN, 0},
            {fifo_fd, POLLIN, 0},
            {sig_fd, POLLIN, 0},
            {s.hypr_fd, s.hypr_fd >= 0 ? POLLIN : 0, 0},
        };
        if (wl_display_flush(s.display) < 0) {
            if (errno != EAGAIN)
                break;
            fds[0].events |= POLLOUT;
        }
        int timeout = (s.hypr_fd < 0) ? 2000 : -1;
        int rc = poll(fds, 5, timeout);
        if (rc < 0) {
            if (errno == EINTR)
                continue;
            break;
        }
        if (s.hypr_fd < 0)
            s.hypr_fd = connect_hypr_events();
        if (fds[0].revents & (POLLERR | POLLNVAL | POLLHUP))
            break;
        if ((fds[0].revents & POLLIN) && wl_display_dispatch(s.display) < 0)
            break;
        if (fds[4].revents & (POLLIN | POLLHUP | POLLERR))
            read_hypr_events(&s);
        if (fds[1].revents & POLLIN) {
            char msg[256];
            ssize_t count;
            while ((count = recv(sock_fd, msg, sizeof msg - 1, MSG_DONTWAIT)) > 0) {
                msg[count] = '\0';
                handle_datagram(&s, msg);
            }
        }
        if (fds[2].revents & POLLIN) {
            char events[64];
            ssize_t count = read(fifo_fd, events, sizeof events);
            for (ssize_t i = 0; i < count; i++)
                handle_gesture(&s, events[i]);
        }
        if (fds[3].revents & POLLIN) {
            struct signalfd_siginfo info;
            if (read(sig_fd, &info, sizeof info) == sizeof info) {
                if (info.ssi_signo == SIGTERM || info.ssi_signo == SIGINT)
                    s.stopped = TRUE;
                else if (info.ssi_signo == SIGWINCH)
                    handle_gesture(&s, 's');
                else if (info.ssi_signo == SIGUSR1)
                    handle_gesture(&s, 'd');
                else if (info.ssi_signo == SIGUSR2)
                    handle_gesture(&s, 'p');
            }
        }
    }

    unlink(s.sock_path);
    close(sock_fd);
    close(fifo_fd);
    close(sig_fd);
    if (s.hypr_fd >= 0)
        close(s.hypr_fd);
    if (s.keymap_fd >= 0)
        close(s.keymap_fd);
    if (s.lock_notif)
        hyprland_lock_notification_v1_destroy(s.lock_notif);
    if (s.im)
        zwp_input_method_v2_destroy(s.im);
    wl_display_disconnect(s.display);
    if (s.char_map)
        g_hash_table_destroy(s.char_map);
    if (s.xkb_state)
        xkb_state_unref(s.xkb_state);
    if (s.xkb_km)
        xkb_keymap_unref(s.xkb_km);
    if (s.xkb_ctx)
        xkb_context_unref(s.xkb_ctx);
    g_string_free(s.buf, TRUE);
    g_string_free(s.hypr_buf, TRUE);
    g_free(s.pause_file);
    g_free(s.sock_path);
    return 0;
}
