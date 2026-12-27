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
#include <locale.h>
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
#include <xkbcommon/xkbcommon-compose.h>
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
    uint32_t mods;
    uint32_t group;
    uint32_t dead_evdev;
    uint32_t dead_mods;
    uint32_t dead_group;
} CharKey;

typedef struct {
    uint32_t evdev;
    uint32_t mods;
    uint32_t group;
    gboolean found;
} DeadKey;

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
    struct xkb_compose_table *compose_table;
    struct xkb_compose_state *compose_state;
    uint32_t shift_bit, lock_bit;
    uint32_t slot_group[2];
    char slot_code[2][8];
    GHashTable *char_map;

    int cur_group; /* logical: 0 = primary, 1 = secondary */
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
    return s->slot_group[logical_group == 1 ? 1 : 0];
}

static uint32_t layout_to_logical(const State *s, const char *code, uint32_t fallback) {
    if (!code || !*code)
        return fallback;
    if (!strcmp(code, s->slot_code[1]))
        return 1u;
    if (!strcmp(code, s->slot_code[0]))
        return 0u;
    return fallback;
}

static void commit_pending_accept(State *s) {
    if (s->undo.active && !s->undo.feedback_sent) {
        Settings opts = settings();
        if (opts.ai_learning && s->undo.orig[0] && s->undo.repl[0])
            cs_ai_feedback(1u, s->undo.orig, s->undo.repl, s->undo.kind, s->undo.app_class);
        s->undo.feedback_sent = TRUE;
    }
}

static void clear_typing(State *s, gboolean clear_undo) {
    g_string_truncate(s->buf, 0);
    s->last_word[0] = '\0';
    s->last_word_us = 0;
    if (s->compose_state)
        xkb_compose_state_reset(s->compose_state);
    if (clear_undo) {
        if (s->undo.active && !s->undo.feedback_sent &&
            (g_get_monotonic_time() - s->undo.when_us) > 5 * G_USEC_PER_SEC)
            commit_pending_accept(s);
        s->undo.active = FALSE;
    }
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

static void teardown_xkb(State *s) {
    if (s->keymap_fd >= 0) {
        close(s->keymap_fd);
        s->keymap_fd = -1;
    }
    s->keymap_len = 0;
    if (s->char_map) {
        g_hash_table_destroy(s->char_map);
        s->char_map = NULL;
    }
    if (s->compose_state) {
        xkb_compose_state_unref(s->compose_state);
        s->compose_state = NULL;
    }
    if (s->compose_table) {
        xkb_compose_table_unref(s->compose_table);
        s->compose_table = NULL;
    }
    if (s->xkb_state) {
        xkb_state_unref(s->xkb_state);
        s->xkb_state = NULL;
    }
    if (s->xkb_km) {
        xkb_keymap_unref(s->xkb_km);
        s->xkb_km = NULL;
    }
    if (s->xkb_ctx) {
        xkb_context_unref(s->xkb_ctx);
        s->xkb_ctx = NULL;
    }
}

typedef struct {
    uint32_t dead_idx; /* 0=acute, 1=grave, 2=circumflex, 3=diaeresis */
    uint32_t base;
    uint32_t composed;
} DeadCombo;

static const DeadCombo DEAD_COMBOS[] = {
    {0, 'a', 0x00E1}, {0, 'e', 0x00E9}, {0, 'i', 0x00ED}, {0, 'o', 0x00F3}, {0, 'u', 0x00FA},
    {0, 'A', 0x00C1}, {0, 'E', 0x00C9}, {0, 'I', 0x00CD}, {0, 'O', 0x00D3}, {0, 'U', 0x00DA},
    {1, 'a', 0x00E0}, {1, 'e', 0x00E8}, {1, 'i', 0x00EC}, {1, 'o', 0x00F2}, {1, 'u', 0x00F9},
    {1, 'A', 0x00C0}, {1, 'E', 0x00C8}, {1, 'I', 0x00CC}, {1, 'O', 0x00D2}, {1, 'U', 0x00D9},
    {2, 'a', 0x00E2}, {2, 'e', 0x00EA}, {2, 'i', 0x00EE}, {2, 'o', 0x00F4}, {2, 'u', 0x00FB},
    {2, 'A', 0x00C2}, {2, 'E', 0x00CA}, {2, 'I', 0x00CE}, {2, 'O', 0x00D4}, {2, 'U', 0x00DB},
    {3, 'a', 0x00E4}, {3, 'e', 0x00EB}, {3, 'i', 0x00EF}, {3, 'o', 0x00F6}, {3, 'u', 0x00FC},
    {3, 'y', 0x00FF}, {3, 'A', 0x00C4}, {3, 'E', 0x00CB}, {3, 'I', 0x00CF}, {3, 'O', 0x00D6},
    {3, 'U', 0x00DC},
};

static int dead_keysym_index(xkb_keysym_t sym) {
    switch (sym) {
    case XKB_KEY_dead_acute:
        return 0;
    case XKB_KEY_dead_grave:
        return 1;
    case XKB_KEY_dead_circumflex:
        return 2;
    case XKB_KEY_dead_diaeresis:
        return 3;
    default:
        return -1;
    }
}

static gboolean setup_xkb_and_vk(State *s) {
    teardown_xkb(s);
    Settings opts = settings();
    g_strlcpy(s->slot_code[0], opts.primary[0] ? opts.primary : "us", sizeof s->slot_code[0]);
    g_strlcpy(s->slot_code[1], opts.secondary[0] ? opts.secondary : "ru", sizeof s->slot_code[1]);

    s->xkb_ctx = xkb_context_new(XKB_CONTEXT_NO_FLAGS);
    if (!s->xkb_ctx)
        return FALSE;

    char fallback_layout[24];
    snprintf(fallback_layout, sizeof fallback_layout, "%s,%s", s->slot_code[0], s->slot_code[1]);

    XkbRules kr = {0};
    s->slot_group[0] = 0;
    s->slot_group[1] = 1;
    struct xkb_rule_names names = {.layout = fallback_layout};
    if (query_xkb_rules(&kr, &s->cur_group, &s->caps_lock) && kr.layout[0]) {
        g_auto(GStrv) groups = g_strsplit(kr.layout, ",", -1);
        int found0 = -1, found1 = -1;
        for (int i = 0; groups && groups[i]; i++) {
            if (found0 < 0 && !strcmp(groups[i], s->slot_code[0]))
                found0 = i;
            if (found1 < 0 && !strcmp(groups[i], s->slot_code[1]))
                found1 = i;
        }
        if (found0 >= 0 && found1 >= 0) {
            s->slot_group[0] = (uint32_t)found0;
            s->slot_group[1] = (uint32_t)found1;
            names.rules = kr.rules[0] ? kr.rules : NULL;
            names.model = kr.model[0] ? kr.model : NULL;
            names.layout = kr.layout;
            names.variant = kr.variant[0] ? kr.variant : NULL;
            names.options = kr.options[0] ? kr.options : NULL;
        }
    }

    s->xkb_km = xkb_keymap_new_from_names(s->xkb_ctx, &names, XKB_KEYMAP_COMPILE_NO_FLAGS);
    if (!s->xkb_km) {
        struct xkb_rule_names fallback = {.layout = fallback_layout};
        s->slot_group[0] = 0;
        s->slot_group[1] = 1;
        s->xkb_km = xkb_keymap_new_from_names(s->xkb_ctx, &fallback, XKB_KEYMAP_COMPILE_NO_FLAGS);
    }
    if (!s->xkb_km)
        return FALSE;
    s->xkb_state = xkb_state_new(s->xkb_km);
    if (!s->xkb_state)
        return FALSE;

    const char *locales[] = {setlocale(LC_CTYPE, NULL), "en_US.UTF-8", "C.UTF-8", NULL};
    for (int i = 0; locales[i] && !s->compose_table; i++) {
        if (!locales[i][0] || !strcmp(locales[i], "C") || !strcmp(locales[i], "POSIX"))
            continue;
        s->compose_table = xkb_compose_table_new_from_locale(s->xkb_ctx, locales[i],
                                                             XKB_COMPOSE_COMPILE_NO_FLAGS);
    }
    if (s->compose_table)
        s->compose_state = xkb_compose_state_new(s->compose_table, XKB_COMPOSE_STATE_NO_FLAGS);

    xkb_mod_index_t shift_i = xkb_keymap_mod_get_index(s->xkb_km, XKB_MOD_NAME_SHIFT);
    xkb_mod_index_t lock_i = xkb_keymap_mod_get_index(s->xkb_km, XKB_MOD_NAME_CAPS);
    s->shift_bit = shift_i != XKB_MOD_INVALID ? (1u << shift_i) : 1u;
    s->lock_bit = lock_i != XKB_MOD_INVALID ? (1u << lock_i) : 2u;

    /* Build reverse table (gunichar, logical_group 0/1) -> key sequence (direct or dead+base). */
    s->char_map = g_hash_table_new_full(g_direct_hash, g_direct_equal, NULL, g_free);
    xkb_keycode_t min_kc = xkb_keymap_min_keycode(s->xkb_km);
    xkb_keycode_t max_kc = xkb_keymap_max_keycode(s->xkb_km);
    DeadKey dead[2][4];
    memset(dead, 0, sizeof dead);
    for (uint32_t logical = 0; logical < 2; logical++) {
        uint32_t xkb_grp = s->slot_group[logical];
        for (xkb_level_index_t lvl = 0; lvl < 2; lvl++) {
            uint32_t mods = (lvl == 1) ? s->shift_bit : 0u;
            for (xkb_keycode_t kc = min_kc; kc <= max_kc; kc++) {
                if (kc < 9 || (kc >= 79 && kc <= 91))
                    continue; /* Skip non-evdev and numpad duplicates. */
                const xkb_keysym_t *syms = NULL;
                int n = xkb_keymap_key_get_syms_by_level(s->xkb_km, kc, xkb_grp, lvl, &syms);
                if (n != 1)
                    continue;
                int di = dead_keysym_index(syms[0]);
                if (di >= 0 && !dead[logical][di].found) {
                    dead[logical][di] = (DeadKey){(uint32_t)(kc - 8), mods, xkb_grp, TRUE};
                    continue;
                }
                uint32_t ch = xkb_keysym_to_utf32(syms[0]);
                if (ch == 0 || ch < 0x20 || ch > 0xFFFF)
                    continue;
                gpointer key = GUINT_TO_POINTER((ch << 1) | logical);
                if (!g_hash_table_contains(s->char_map, key)) {
                    CharKey *ck = g_new0(CharKey, 1);
                    ck->evdev = (uint32_t)(kc - 8);
                    ck->mods = mods;
                    ck->group = xkb_grp;
                    g_hash_table_insert(s->char_map, key, ck);
                }
            }
        }
    }

    /* Populate dead-key composed characters (e.g. á/é/í/ó/ú on es, â/ê/î/ô/û/ë/ï/ü on fr). */
    for (uint32_t logical = 0; logical < 2; logical++) {
        for (size_t i = 0; i < G_N_ELEMENTS(DEAD_COMBOS); i++) {
            const DeadCombo *dc = &DEAD_COMBOS[i];
            gpointer key = GUINT_TO_POINTER((dc->composed << 1) | logical);
            if (g_hash_table_contains(s->char_map, key))
                continue;
            const DeadKey *dk = dead[logical][dc->dead_idx].found
                                    ? &dead[logical][dc->dead_idx]
                                    : (dead[1u - logical][dc->dead_idx].found
                                           ? &dead[1u - logical][dc->dead_idx]
                                           : NULL);
            if (!dk)
                continue;
            const CharKey *base =
                g_hash_table_lookup(s->char_map, GUINT_TO_POINTER((dc->base << 1) | logical));
            if (!base)
                base = g_hash_table_lookup(s->char_map,
                                           GUINT_TO_POINTER((dc->base << 1) | (1u - logical)));
            if (!base || base->dead_evdev != 0)
                continue;
            CharKey *ck = g_new0(CharKey, 1);
            ck->evdev = base->evdev;
            ck->mods = base->mods;
            ck->group = base->group;
            ck->dead_evdev = dk->evdev;
            ck->dead_mods = dk->mods;
            ck->dead_group = dk->group;
            g_hash_table_insert(s->char_map, key, ck);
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

static void ensure_keymap_pair(State *s, const Settings *opts) {
    const char *p = opts->primary[0] ? opts->primary : "us";
    const char *sec = opts->secondary[0] ? opts->secondary : "ru";
    if (strcmp(s->slot_code[0], p) != 0 || strcmp(s->slot_code[1], sec) != 0)
        setup_xkb_and_vk(s);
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
    zwp_virtual_keyboard_v1_modifiers(vk, 0, 0, 0, s->slot_group[0]);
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
        if (ck->dead_evdev != 0)
            vk_tap(s, vk, ck->dead_evdev, ck->dead_mods, ck->dead_group);
        vk_tap(s, vk, ck->evdev, ck->mods, ck->group);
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
    if (grp >= 0)
        s->cur_group = grp;
    else
        s->cur_group = (int)layout_to_logical(s, group_name, (uint32_t)s->cur_group);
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
    const char *restore_grp =
        s->undo.orig_group[0] ? s->undo.orig_group : s->slot_code[s->cur_group == 1 ? 1 : 0];
    uint32_t orig_grp = layout_to_logical(s, restore_grp, (uint32_t)s->cur_group);
    vk_replace(s, total_del, insert, orig_grp);
    set_layout_group(s, restore_grp, TRUE);
    record_undo_rejection(s->undo.orig);
    if (!s->undo.feedback_sent) {
        Settings opts = settings();
        if (opts.ai_learning)
            cs_ai_feedback(0u, s->undo.orig, s->undo.repl, s->undo.kind, s->undo.app_class);
        s->undo.feedback_sent = TRUE;
    }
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
        if (xkb_code == 36 || xkb_code == 104 || xkb_code == 23)
            commit_pending_accept(s);
        clear_typing(s, TRUE);
        return;
    }

    /* Space: word-completion trigger! */
    if (xkb_code == 65) {
        if (s->compose_state)
            xkb_compose_state_reset(s->compose_state);
        commit_pending_accept(s);
        s->undo.active = FALSE;
        if (s->buf->len == 0 || s->buf->str[s->buf->len - 1] == ' ') {
            clear_typing(s, FALSE);
            return;
        }
        Settings opts = settings();
        ensure_keymap_pair(s, &opts);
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
        char target_layout[8] = {0};
        size_t replace_bytes = 0;
        unsigned kind = 0;
        if (corrected_phrase_ai(s->buf->str, opts, (unsigned)s->cur_group, s->focus.app_class,
                                &replace_bytes, &kind, target_layout, sizeof target_layout, out,
                                sizeof out) &&
            can_type_utf8(s, out)) {
            const char *orig_slice = s->buf->str + s->buf->len - replace_bytes;
            int orig_chars = (int)g_utf8_strlen(orig_slice, (gssize)replace_bytes);
            uint32_t pref_logical =
                layout_to_logical(s, target_layout, (uint32_t)s->cur_group);
            gboolean switched = opts.layout && (kind & 1u) && target_layout[0] != '\0';
            const char *source_group = switched ? s->slot_code[1u - pref_logical] : NULL;

            g_autofree char *insert = g_strdup_printf("%s ", out);
            vk_replace(s, orig_chars + 1, insert, pref_logical);
            if (switched)
                set_layout_group(s, target_layout, TRUE);
            else if (s->cur_group == 1)
                set_layout_group(s, s->slot_code[1], TRUE);

            s->undo.active = TRUE;
            g_strlcpy(s->undo.orig, orig_slice, sizeof s->undo.orig);
            g_strlcpy(s->undo.repl, out, sizeof s->undo.repl);
            g_strlcpy(s->undo.orig_group, (switched && source_group) ? source_group : "",
                      sizeof s->undo.orig_group);
            g_strlcpy(s->undo.app_class, s->focus.app_class, sizeof s->undo.app_class);
            s->undo.kind = kind;
            s->undo.delim = ' ';
            s->undo.when_us = g_get_monotonic_time();
            g_strlcpy(s->undo.focus_addr, s->focus.address, sizeof s->undo.focus_addr);
            s->undo.delim_erased = FALSE;
            s->undo.feedback_sent = FALSE;
            clear_typing(s, FALSE);
            return;
        }

        /* No correction yet: keep recent short words for phrase lookback (e.g. "z yt pyf."). */
        update_last_word(s, TRUE);
        g_string_append_c(s->buf, ' ');
        trim_buf_tokens(s);
        return;
    }

    /* Regular printable key: translate via xkbcommon (+ compose for dead keys). */
    s->undo.active = FALSE;
    uint32_t depressed = (mods & MOD_SHIFT) ? s->shift_bit : 0u;
    uint32_t locked = s->caps_lock ? s->lock_bit : 0u;
    xkb_state_update_mask(s->xkb_state, depressed, 0, locked, 0, 0,
                          xkb_group_for(s, s->cur_group));
    char utf8[16];
    int n = 0;
    if (s->compose_state) {
        xkb_keysym_t sym = xkb_state_key_get_one_sym(s->xkb_state, xkb_code);
        xkb_compose_state_feed(s->compose_state, sym);
        enum xkb_compose_status st = xkb_compose_state_get_status(s->compose_state);
        if (st == XKB_COMPOSE_COMPOSING)
            return;
        if (st == XKB_COMPOSE_COMPOSED) {
            n = xkb_compose_state_get_utf8(s->compose_state, utf8, sizeof utf8);
            xkb_compose_state_reset(s->compose_state);
        } else if (st == XKB_COMPOSE_CANCELLED) {
            xkb_compose_state_reset(s->compose_state);
            return;
        } else {
            n = xkb_state_key_get_utf8(s->xkb_state, xkb_code, utf8, sizeof utf8);
        }
    } else {
        n = xkb_state_key_get_utf8(s->xkb_state, xkb_code, utf8, sizeof utf8);
    }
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
    ensure_keymap_pair(s, &opts);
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
        char target_layout[8] = {0};
        if (cs_convert_ex(s->im_selection, (unsigned)s->cur_group, target_layout,
                          sizeof target_layout, out, sizeof out) &&
            strlen(out) <= 4000) {
            if (opts.ai_learning)
                cs_ai_feedback(2u, s->im_selection, out, 1u, s->focus.app_class);
            zwp_input_method_v2_commit_string(s->im, out);
            zwp_input_method_v2_commit(s->im, s->im_serial);
            vk_flush(s);
            if (target_layout[0])
                set_layout_group(s, target_layout, FALSE);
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
        char target_layout[8] = {0};
        if (cs_convert_ex(s->last_word, (unsigned)s->last_word_group, target_layout,
                          sizeof target_layout, out, sizeof out) &&
            can_type_utf8(s, out)) {
            if (opts.ai_learning)
                cs_ai_feedback(2u, s->last_word, out, 1u, s->focus.app_class);
            int del_chars = (int)g_utf8_strlen(s->last_word, -1);
            uint32_t pref_logical =
                layout_to_logical(s, target_layout, (uint32_t)s->cur_group);
            vk_replace(s, del_chars, out, pref_logical);
            const char *final_grp =
                target_layout[0] ? target_layout : s->slot_code[s->cur_group == 1 ? 1 : 0];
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
        const char *code = keymap_name_to_code(keymap);
        if (code) {
            if (!strcmp(code, s->slot_code[1]))
                s->cur_group = 1;
            else if (!strcmp(code, s->slot_code[0]))
                s->cur_group = 0;
        }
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
    setlocale(LC_CTYPE, "");
    cs_warmup();
    (void)settings();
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
    if (s.lock_notif)
        hyprland_lock_notification_v1_destroy(s.lock_notif);
    if (s.im)
        zwp_input_method_v2_destroy(s.im);
    wl_display_disconnect(s.display);
    teardown_xkb(&s);
    g_string_free(s.buf, TRUE);
    g_string_free(s.hypr_buf, TRUE);
    g_free(s.pause_file);
    g_free(s.sock_path);
    return 0;
}
