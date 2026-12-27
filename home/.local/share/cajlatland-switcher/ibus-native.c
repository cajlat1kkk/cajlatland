/* Only the active toolkit input context is used. Each focus transition drops
 * the preedit and its associated window. Offsets in IBus are Unicode chars. */
#include <ibus.h>
#include <glib-unix.h>
#include <unistd.h>
#include <signal.h>
#include <string.h>
#include "runtime.h"

#define ENGINE_NAME "cajlatland-switcher"
typedef struct {
    IBusEngine parent;
    gboolean trusted, scoped, token_fragment;
    Focus focus;
    GString *word;
    GString *recent_short;
    int recent_short_count;
    gint64 recent_short_us;
    const char *pending_group;
    UndoState undo;
} Switcher;
typedef IBusEngineClass SwitcherClass;
G_DEFINE_TYPE(Switcher, switcher, IBUS_TYPE_ENGINE)
static Switcher *focused;
gboolean selection_init(gpointer);
char *field_selection(int pid);
gboolean select_previous_word(const Focus *expected, char *out, size_t capacity);
gboolean select_trailing_text(const Focus *expected, const char *expected_utf8);

static void clear_word(Switcher *s) { g_string_truncate(s->word, 0); }
static void clear_recent(Switcher *s) {
    g_string_truncate(s->recent_short, 0);
    s->recent_short_count = 0;
    s->recent_short_us = 0;
}
static void preedit(Switcher *s) {
    ibus_engine_update_preedit_text_with_mode(
        IBUS_ENGINE(s), ibus_text_new_from_string(s->word->str), g_utf8_strlen(s->word->str, -1),
        s->word->len != 0, IBUS_ENGINE_PREEDIT_COMMIT);
}
static void commit(IBusEngine *im, const char *text) {
    ibus_engine_commit_text(im, ibus_text_new_from_string(text));
}
static void flush_word(Switcher *s) {
    if (!s->word->len)
        return;
    g_autofree char *saved = g_strdup(s->word->str);
    clear_word(s);
    preedit(s);
    commit(IBUS_ENGINE(s), saved);
}
static gboolean plain(IBusEngine *im) {
    guint purpose, hints;
    ibus_engine_get_content_type(im, &purpose, &hints);
    return (purpose == IBUS_INPUT_PURPOSE_FREE_FORM || purpose == IBUS_INPUT_PURPOSE_ALPHA) &&
           !(hints & (IBUS_INPUT_HINT_PRIVATE | IBUS_INPUT_HINT_HIDDEN_TEXT));
}
static gboolean is_compose_client(IBusEngine *im, const Switcher *s) {
    return (im->client_capabilities & IBUS_CAP_PREEDIT_TEXT) &&
           (s->focus.browser || !(im->client_capabilities & IBUS_CAP_SURROUNDING_TEXT));
}
static void focus_in(IBusEngine *im, const char *path, const char *client) {
    Switcher *s = (Switcher *)im;
    g_auto(GStrv) parts = g_strsplit(client ? client : "", ":", 2);
    s->trusted = parts[0] &&
                 (!g_strcmp0(parts[0], "gtk3-im") || !g_strcmp0(parts[0], "gtk4-im") ||
                  !g_ascii_strcasecmp(parts[0], "qt") || !g_strcmp0(parts[0], "QIBusInputContext"));
    clear_word(s);
    clear_recent(s);
    s->scoped = FALSE;
    s->pending_group = NULL;
    s->token_fragment = FALSE;
    s->undo.active = FALSE;
    focused = s;
    if (s->trusted && plain(im))
        ibus_engine_get_surrounding_text(im, NULL, NULL, NULL);
}
static void focus_out(IBusEngine *im, const char *path) {
    Switcher *s = (Switcher *)im;
    clear_word(s);
    clear_recent(s);
    s->trusted = FALSE;
    s->scoped = FALSE;
    s->pending_group = NULL;
    s->undo.active = FALSE;
    if (focused == s)
        focused = NULL;
}
static void reset(IBusEngine *im) {
    Switcher *s = (Switcher *)im;
    clear_word(s);
    clear_recent(s);
    s->token_fragment = FALSE;
    s->undo.active = FALSE;
}
static void enable(IBusEngine *im) { ibus_engine_get_surrounding_text(im, NULL, NULL, NULL); }
static void content_type(IBusEngine *im, guint purpose, guint hints) {
    Switcher *s = (Switcher *)im;
    if ((purpose != IBUS_INPUT_PURPOSE_FREE_FORM && purpose != IBUS_INPUT_PURPOSE_ALPHA) ||
        (hints & (IBUS_INPUT_HINT_PRIVATE | IBUS_INPUT_HINT_HIDDEN_TEXT))) {
        s->undo.active = FALSE;
        if (s->word->len) {
            clear_word(s);
            preedit(s);
        }
    } else if (s->trusted)
        ibus_engine_get_surrounding_text(im, NULL, NULL, NULL);
}
static gboolean scope(Switcher *s) {
    if (!s->scoped)
        s->scoped = current_focus(&s->focus, FALSE, FALSE);
    return s->scoped;
}
static char *context_word(IBusEngine *im, gboolean manual, int *chars, gboolean *selected) {
    if (!(im->client_capabilities & IBUS_CAP_SURROUNDING_TEXT))
        return NULL;
    IBusText *context = NULL;
    guint cursor, anchor;
    ibus_engine_get_surrounding_text(im, &context, &cursor, &anchor);
    if (!context)
        return NULL;
    const char *text = ibus_text_get_text(context);
    glong len = g_utf8_strlen(text, -1);
    if (cursor > (guint)len || anchor > (guint)len)
        return NULL;
    *selected = cursor != anchor;
    if (*selected && !manual)
        return NULL;
    const char *end = g_utf8_offset_to_pointer(text, MAX(cursor, anchor));
    const char *start = end;
    if (*selected) {
        if (MAX(cursor, anchor) - MIN(cursor, anchor) > 2000)
            return NULL;
        start = g_utf8_offset_to_pointer(text, MIN(cursor, anchor));
    } else {
        if (manual)
            while (start > text && (start[-1] == ' ' || start[-1] == '\t'))
                start--;
        while (start > text) {
            const char *prev = g_utf8_prev_char(start);
            if (g_unichar_isspace(g_utf8_get_char(prev)))
                break;
            start = prev;
            if (end - start > 256)
                return NULL;
        }
    }
    *chars = g_utf8_strlen(start, end - start);
    return *chars ? g_strndup(start, end - start) : NULL;
}
static char *context_phrase(IBusEngine *im, gboolean *selected) {
    if (!(im->client_capabilities & IBUS_CAP_SURROUNDING_TEXT))
        return NULL;
    IBusText *context = NULL;
    guint cursor, anchor;
    ibus_engine_get_surrounding_text(im, &context, &cursor, &anchor);
    if (!context)
        return NULL;
    const char *text = ibus_text_get_text(context);
    glong len = g_utf8_strlen(text, -1);
    if (cursor > (guint)len || anchor > (guint)len)
        return NULL;
    *selected = cursor != anchor;
    if (*selected || cursor == 0)
        return NULL;
    const char *end = g_utf8_offset_to_pointer(text, cursor);
    const char *p = end;
    const char *last_ch = g_utf8_prev_char(p);
    if (g_unichar_isspace(g_utf8_get_char(last_ch)))
        return NULL;
    const char *start = end;
    for (int tokens = 0; tokens < 4 && p > text; tokens++) {
        const char *tok_end = p;
        if (tokens > 0) {
            while (tok_end > text) {
                const char *prev = g_utf8_prev_char(tok_end);
                gunichar ch = g_utf8_get_char(prev);
                if (ch == '\n' || ch == '\r')
                    goto done;
                if (!g_unichar_isspace(ch))
                    break;
                tok_end = prev;
            }
            if (tok_end == text)
                break;
        }
        const char *tok_start = tok_end;
        while (tok_start > text) {
            const char *prev = g_utf8_prev_char(tok_start);
            gunichar ch = g_utf8_get_char(prev);
            if (g_unichar_isspace(ch))
                break;
            tok_start = prev;
            if (end - tok_start > 220) {
                if (tokens == 0)
                    return NULL;
                goto done;
            }
        }
        if (tok_start == tok_end)
            break;
        start = tok_start;
        p = tok_start;
    }
done:
    return start < end ? g_strndup(start, end - start) : NULL;
}
/* Synchronous GTK clients display the committed text after the reply.
 * Handle the layout change after that reply, ahead of the next input. */
static gboolean apply_layout(gpointer data) {
    Switcher *s = data;
    const char *group = s->pending_group;
    s->pending_group = NULL;
    if (group && s == focused && s->scoped && same_focus(&s->focus, FALSE))
        keyboard_group(group);
    return G_SOURCE_REMOVE;
}
static void schedule_layout(Switcher *s, const char *group) {
    if (!group || !*group)
        return;
    const char *literal = !strcmp(group, "ru") ? "ru" : "us";
    if (!s->pending_group)
        g_idle_add_full(G_PRIORITY_HIGH, apply_layout, g_object_ref(s), g_object_unref);
    s->pending_group = literal;
}
static gboolean undo_valid(const Switcher *s, gint64 max_age_us) {
    return s->undo.active && (g_get_monotonic_time() - s->undo.when_us) <= max_age_us &&
           s->scoped && !strcmp(s->undo.focus_addr, s->focus.address);
}
static gboolean perform_undo(Switcher *s, gboolean restore_delim) {
    if (!same_focus(&s->focus, FALSE)) {
        s->undo.active = FALSE;
        return FALSE;
    }
    IBusEngine *im = IBUS_ENGINE(s);
    gboolean compose = is_compose_client(im, s);
    gboolean has_delim = !s->undo.delim_erased && s->undo.delim == ' ';
    g_autofree char *expected = has_delim
        ? g_strdup_printf("%s%c", s->undo.repl, s->undo.delim)
        : g_strdup(s->undo.repl);
    g_autofree char *replacement = (restore_delim && has_delim)
        ? g_strdup_printf("%s%c", s->undo.orig, s->undo.delim)
        : g_strdup(s->undo.orig);
    if (!compose) {
        IBusText *context = NULL;
        guint cursor, anchor;
        ibus_engine_get_surrounding_text(im, &context, &cursor, &anchor);
        if (!context || cursor != anchor)
            return FALSE;
        const char *text = ibus_text_get_text(context);
        glong total_chars = g_utf8_strlen(text, -1);
        if (cursor > (guint)total_chars)
            return FALSE;
        const char *end_ptr = g_utf8_offset_to_pointer(text, cursor);
        size_t exp_bytes = strlen(expected);
        if ((size_t)(end_ptr - text) < exp_bytes ||
            memcmp(end_ptr - exp_bytes, expected, exp_bytes) != 0)
            return FALSE;
        int del_chars = (int)g_utf8_strlen(expected, -1);
        ibus_engine_delete_surrounding_text(im, -del_chars, del_chars);
        commit(im, replacement);
    } else {
        if (!select_trailing_text(&s->focus, expected)) {
            s->undo.active = FALSE;
            return FALSE;
        }
        commit(im, replacement);
    }
    if (s->undo.orig_group[0])
        schedule_layout(s, s->undo.orig_group);
    record_undo_rejection(s->undo.orig);
    s->undo.active = FALSE;
    return TRUE;
}
static gboolean process_key(IBusEngine *im, guint key, guint code, guint mods) {
    Switcher *s = (Switcher *)im;
    if (!s->trusted || (mods & IBUS_RELEASE_MASK) || !plain(im))
        return FALSE;
    if (key == IBUS_KEY_Shift_L || key == IBUS_KEY_Shift_R)
        return FALSE;
    if (!scope(s))
        return FALSE;
    if (mods & (IBUS_CONTROL_MASK | IBUS_MOD1_MASK | IBUS_SUPER_MASK | IBUS_MOD4_MASK)) {
        s->undo.active = FALSE;
        flush_word(s);
        clear_recent(s);
        s->token_fragment = FALSE;
        return FALSE;
    }
    if (key == IBUS_KEY_Escape) {
        if (s->word->len == 0 && undo_valid(s, 5 * G_USEC_PER_SEC) && perform_undo(s, TRUE)) {
            clear_recent(s);
            return TRUE;
        }
        s->undo.active = FALSE;
        flush_word(s);
        clear_recent(s);
        s->token_fragment = FALSE;
        return FALSE;
    }
    gboolean compose = is_compose_client(im, s);
    if (key == IBUS_KEY_BackSpace) {
        if (compose && s->word->len) {
            s->undo.active = FALSE;
            g_string_truncate(s->word,
                              g_utf8_prev_char(s->word->str + s->word->len) - s->word->str);
            preedit(s);
            return TRUE;
        }
        clear_recent(s);
        if (s->word->len == 0 && undo_valid(s, 3500000)) {
            if (!s->undo.delim_erased && s->undo.delim == ' ') {
                s->undo.delim_erased = TRUE;
                return FALSE;
            }
            if (perform_undo(s, FALSE))
                return TRUE;
        }
        s->undo.active = FALSE;
        return FALSE;
    }
    s->undo.active = FALSE;
    gunichar c = ibus_keyval_to_unicode(key);
    gboolean is_space = (key == IBUS_KEY_space);
    gboolean is_enter_or_tab =
        (key == IBUS_KEY_Return || key == IBUS_KEY_KP_Enter || key == IBUS_KEY_Tab);
    gboolean boundary = is_space || is_enter_or_tab;
    if (compose && !s->token_fragment && !boundary && c &&
        (g_unichar_isalpha(c) || (c < 128 && strchr("[]{}'\"<>,.;:-!?\x60~", (int)c)))) {
        if (s->word->len >= 192) {
            flush_word(s);
            s->token_fragment = TRUE;
            return FALSE;
        }
        if (!s->word->len) {
            Settings opts = settings();
            if (!opts.enabled || !(opts.typos || opts.layout) || !same_focus(&s->focus, FALSE))
                return FALSE;
        }
        g_string_append_unichar(s->word, c);
        preedit(s);
        return TRUE;
    }
    if (!boundary || s->token_fragment) {
        flush_word(s);
        clear_recent(s);
        if (boundary)
            s->token_fragment = FALSE;
        else if (c && !g_unichar_isspace(c) &&
                 (g_unichar_isdigit(c) || (c < 128 && strchr("/@_#=$\\", (int)c))))
            s->token_fragment = TRUE;
        else if (!c || g_unichar_isspace(c))
            s->token_fragment = FALSE;
        return FALSE;
    }
    gboolean selected = FALSE;
    g_autofree char *phrase = NULL;
    gboolean used_recent = FALSE;
    if (compose) {
        if (s->word->len && s->recent_short->len &&
            (g_get_monotonic_time() - s->recent_short_us) <= 10 * G_USEC_PER_SEC) {
            phrase = g_strdup_printf("%s%s", s->recent_short->str, s->word->str);
            used_recent = TRUE;
        } else {
            clear_recent(s);
            phrase = g_strdup(s->word->str);
        }
    } else {
        phrase = context_phrase(im, &selected);
    }
    char out[512];
    size_t replace_bytes = 0;
    unsigned kind = 0;
    Settings opts = settings();
    if (!phrase || !*phrase ||
        !corrected_phrase(phrase, opts, &replace_bytes, &kind, out, sizeof out)) {
        if (compose && is_space && s->word->len > 0) {
            glong wchars = g_utf8_strlen(s->word->str, -1);
            if (wchars >= 1 && wchars <= 3 && s->recent_short->len + s->word->len + 2 < 64) {
                if (s->recent_short_count >= 3)
                    clear_recent(s);
                g_string_append(s->recent_short, s->word->str);
                g_string_append_c(s->recent_short, ' ');
                s->recent_short_count++;
                s->recent_short_us = g_get_monotonic_time();
            } else {
                clear_recent(s);
            }
        } else {
            clear_recent(s);
        }
        flush_word(s);
        return FALSE;
    }
    if (!same_focus(&s->focus, FALSE)) {
        clear_recent(s);
        flush_word(s);
        return FALSE;
    }
    size_t phrase_len = strlen(phrase);
    const char *orig_slice = phrase + phrase_len - replace_bytes;
    if (compose) {
        if (used_recent && replace_bytes > s->word->len) {
            size_t prev_bytes = replace_bytes - s->word->len;
            g_autofree char *prev_expected = g_strndup(orig_slice, prev_bytes);
            clear_word(s);
            preedit(s);
            if (select_trailing_text(&s->focus, prev_expected)) {
                g_autofree char *insert =
                    is_space ? g_strdup_printf("%s ", out) : g_strdup(out);
                commit(im, insert);
            } else {
                /* Fallback cleanly to single-word correction if AT-SPI isn't available. */
                const char *single = phrase + s->recent_short->len;
                replace_bytes = 0;
                kind = 0;
                if (corrected_phrase(single, opts, &replace_bytes, &kind, out, sizeof out)) {
                    orig_slice = single + strlen(single) - replace_bytes;
                    g_autofree char *insert =
                        is_space ? g_strdup_printf("%s ", out) : g_strdup(out);
                    commit(im, insert);
                } else {
                    clear_recent(s);
                    commit(im, single);
                    return FALSE;
                }
            }
        } else {
            size_t prefix_len = s->word->len - replace_bytes;
            const char *word_start = phrase + (used_recent ? s->recent_short->len : 0);
            orig_slice = word_start + prefix_len;
            clear_word(s);
            preedit(s);
            g_autofree char *insert = is_space
                ? g_strdup_printf("%.*s%s ", (int)prefix_len, word_start, out)
                : g_strdup_printf("%.*s%s", (int)prefix_len, word_start, out);
            commit(im, insert);
        }
        clear_recent(s);
    } else {
        int del_chars = (int)g_utf8_strlen(orig_slice, (gssize)replace_bytes);
        ibus_engine_delete_surrounding_text(im, -del_chars, del_chars);
        if (is_space) {
            g_autofree char *insert = g_strdup_printf("%s ", out);
            commit(im, insert);
        } else {
            commit(im, out);
        }
    }
    const char *target_group = text_group(out);
    const char *source_group = text_group(orig_slice);
    if (!source_group && (kind & 1u) && target_group)
        source_group = !strcmp(target_group, "ru") ? "us" : "ru";
    gboolean switched =
        opts.layout && (kind & 1u) && target_group && g_strcmp0(target_group, source_group);
    if (switched)
        schedule_layout(s, target_group);
    s->undo.active = TRUE;
    g_strlcpy(s->undo.orig, orig_slice, sizeof s->undo.orig);
    g_strlcpy(s->undo.repl, out, sizeof s->undo.repl);
    g_strlcpy(s->undo.orig_group, (switched && source_group) ? source_group : "",
              sizeof s->undo.orig_group);
    s->undo.delim = is_space ? ' ' : 0;
    s->undo.when_us = g_get_monotonic_time();
    g_strlcpy(s->undo.focus_addr, s->focus.address, sizeof s->undo.focus_addr);
    s->undo.delim_erased = FALSE;
    return is_space ? TRUE : FALSE;
}

static gboolean manual(gpointer unused) {
    Switcher *s = focused;
    Settings opts = settings();
    if (!s || !s->trusted || !opts.enabled || !opts.twice || !plain(IBUS_ENGINE(s)) || !scope(s) ||
        !same_focus(&s->focus, FALSE))
        return G_SOURCE_CONTINUE;
    if (s->word->len == 0 && undo_valid(s, 5 * G_USEC_PER_SEC) && perform_undo(s, TRUE))
        return G_SOURCE_CONTINUE;
    s->undo.active = FALSE;
    gboolean selected = FALSE;
    int chars = 0;
    g_autofree char *word = context_word(IBUS_ENGINE(s), TRUE, &chars, &selected);
    if (!selected && !s->word->len) {
        char *sel = field_selection(s->focus.pid);
        if (sel && *sel) {
            g_free(word);
            word = sel;
            selected = TRUE;
            if (!same_focus(&s->focus, FALSE))
                return G_SOURCE_CONTINUE;
        } else
            g_free(sel);
    }
    gboolean composing = !selected && s->word->len;
    const char *input = composing ? s->word->str : word;
    char out[8192];
    if (!input) {
        if (!select_previous_word(&s->focus, out, sizeof out))
            return G_SOURCE_CONTINUE;
        selected = TRUE;
    } else if (!cs_convert(input, !text_group(input) && previous_russian(), out, sizeof out)) {
        return G_SOURCE_CONTINUE;
    }
    if (s->word->len) {
        clear_word(s);
        preedit(s);
    }
    if (!composing && !selected)
        ibus_engine_delete_surrounding_text(IBUS_ENGINE(s), -chars, chars);
    commit(IBUS_ENGINE(s), out);
    const char *group = text_group(out);
    if (group)
        keyboard_group(group);
    return G_SOURCE_CONTINUE;
}
static gboolean fifo_event(gint fd, GIOCondition condition, gpointer data) {
    char events[64];
    ssize_t count = read(fd, events, sizeof events);
    for (ssize_t i = 0; i < count; i++)
        if (events[i] == 'd')
            manual(NULL);
    return G_SOURCE_CONTINUE;
}
static void finalize(GObject *obj) {
    Switcher *s = (Switcher *)obj;
    if (focused == s)
        focused = NULL;
    g_string_free(s->word, TRUE);
    g_string_free(s->recent_short, TRUE);
    G_OBJECT_CLASS(switcher_parent_class)->finalize(obj);
}
static void switcher_init(Switcher *s) {
    s->word = g_string_sized_new(64);
    s->recent_short = g_string_sized_new(64);
}
static void switcher_class_init(SwitcherClass *klass) {
    klass->enable = enable;
    klass->process_key_event = process_key;
    klass->focus_in_id = focus_in;
    klass->focus_out_id = focus_out;
    klass->set_content_type = content_type;
    klass->reset = reset;
    G_OBJECT_CLASS(klass)->finalize = finalize;
}
static IBusEngine *create(IBusFactory *factory, const char *name, IBusBus *bus) {
    static guint serial;
    if (strcmp(name, ENGINE_NAME))
        return NULL;
    g_autofree char *path = g_strdup_printf("/org/cajlatland/Input/%u", ++serial);
    return g_object_new(switcher_get_type(), "engine-name", name, "object-path", path, "connection",
                        ibus_bus_get_connection(bus), "has-focus-id", TRUE,
                        "active-surrounding-text", TRUE, NULL);
}
int main(int argc, char **argv) {

    cs_warmup();
    ibus_init();
    IBusBus *bus = ibus_bus_new();
    if (!ibus_bus_is_connected(bus)) {
        const char *args[] = {"ibus-daemon",      "--daemonize",
                              "--panel=disable",  "--emoji-extension=disable",
                              "--config=disable", NULL};
        int status;
        if (!g_spawn_sync(NULL, (char **)args, NULL, G_SPAWN_SEARCH_PATH, NULL, NULL, NULL, NULL,
                          &status, NULL) ||
            status)
            return 1;
        for (int i = 0; i < 60 && !ibus_bus_is_connected(bus); i++) {
            g_usleep(50000);
            while (g_main_context_iteration(NULL, FALSE)) {
            }
        }
        if (!ibus_bus_is_connected(bus))
            return 1;
    }
    IBusComponent *component =
        ibus_component_new("org.cajlatland.Switcher.Input", "Cajlatland Switcher", "0.1", "MIT",
                           "cajlat1kk", "", "", "");
    ibus_component_add_engine(component,
                              ibus_engine_desc_new(ENGINE_NAME, "Cajlatland Switcher",
                                                   "Local layout correction", "en", "MIT",
                                                   "cajlat1kk", ENGINE_NAME, "default"));
    IBusFactory *factory = ibus_factory_new(ibus_bus_get_connection(bus));
    g_signal_connect(factory, "create-engine", G_CALLBACK(create), bus);
    IBusEngineDesc *prev = ibus_bus_get_global_engine(bus);
    if (!ibus_bus_register_component(bus, component))
        return 1;
    if (!prev || g_str_has_prefix(ibus_engine_desc_get_name(prev), "xkb:") ||
        !strcmp(ibus_engine_desc_get_name(prev), ENGINE_NAME))
        ibus_bus_set_global_engine_async(bus, ENGINE_NAME, 5000, NULL, NULL, NULL);
    if (prev)
        g_object_unref(prev);
    int fd = gesture_fifo("cajlatland-switcher.ibus-shift");
    if (fd < 0)
        return 1;
    g_unix_fd_add(fd, G_IO_IN, fifo_event, NULL);
    g_unix_signal_add(SIGUSR1, manual, NULL);
    g_signal_connect(bus, "disconnected", G_CALLBACK(ibus_quit), NULL);
    g_idle_add(selection_init, NULL);
    ibus_main();
    close(fd);
    return 1;
}
