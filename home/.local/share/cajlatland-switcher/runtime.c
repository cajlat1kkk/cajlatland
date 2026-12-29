#include "runtime.h"
#include <json-c/json.h>
#include <sqlite3.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
#include <sys/time.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>

static char *config_path(const char *file) {
    return g_build_filename(g_get_user_config_dir(), "cajlatland-switcher", file, NULL);
}
char *pause_path(void) {
    return g_build_filename(g_get_user_runtime_dir(), "cajlatland-switcher.paused", NULL);
}
static gboolean option_default(GKeyFile *key, const char *name, gboolean fallback) {
    return g_key_file_has_key(key, "Switcher", name, NULL)
               ? g_key_file_get_boolean(key, "Switcher", name, NULL)
               : fallback;
}
static gboolean option(GKeyFile *key, const char *name) {
    return option_default(key, name, TRUE);
}
static const char *normalize_layout_code(const char *raw, const char *fallback) {
    if (!raw || !*raw)
        return fallback;
    g_autofree char *s = g_strstrip(g_ascii_strdown(raw, -1));
    if (!strcmp(s, "us") || !strcmp(s, "en"))
        return "us";
    if (!strcmp(s, "ru"))
        return "ru";
    if (!strcmp(s, "fr"))
        return "fr";
    if (!strcmp(s, "de"))
        return "de";
    if (!strcmp(s, "es"))
        return "es";
    return fallback;
}
static void default_pair(Settings *s) {
    g_strlcpy(s->primary, "us", sizeof s->primary);
    g_strlcpy(s->secondary, "ru", sizeof s->secondary);
}
Settings settings(void) {
    static gboolean have_cache = FALSE;
    static Settings cached = {0};
    static time_t cached_sec = 0;
    static long cached_nsec = 0;
    static off_t cached_size = -1;

    g_autofree char *path = config_path("switcher.ini");
    struct stat st;
    if (stat(path, &st) != 0) {
        have_cache = FALSE;
        cached_size = -1;
        Settings def = {0};
        default_pair(&def);
        cs_set_pair(def.primary, def.secondary);
        return def;
    }
    if (!have_cache || st.st_mtim.tv_sec != cached_sec || st.st_mtim.tv_nsec != cached_nsec ||
        st.st_size != cached_size) {
        g_autoptr(GKeyFile) key = g_key_file_new();
        if (!g_key_file_load_from_file(key, path, G_KEY_FILE_NONE, NULL)) {
            have_cache = FALSE;
            Settings def = {0};
            default_pair(&def);
            cs_set_pair(def.primary, def.secondary);
            return def;
        }
        g_autofree char *raw_eng = g_key_file_get_string(key, "Switcher", "engine", NULL);
        gboolean lm_mode = TRUE;
        if (raw_eng && *raw_eng) {
            g_autofree char *eng = g_strstrip(g_ascii_strdown(raw_eng, -1));
            lm_mode = !strcmp(eng, "lm") || !strcmp(eng, "context") || !strcmp(eng, "context-lm");
        }
        cached = (Settings){option(key, "enabled"),
                            option(key, "layout"),
                            option(key, "typos"),
                            option(key, "single"),
                            option(key, "double"),
                            option(key, "chord"),
                            option(key, "ai"),
                            option(key, "ai_learning"),
                            lm_mode,
                            option_default(key, "mixed_caps", TRUE),
                            option_default(key, "spacing", TRUE),
                            option_default(key, "grammar", TRUE),
                            option_default(key, "commas", TRUE),
                            "",
                            ""};
        g_autofree char *raw_p = g_key_file_get_string(key, "Switcher", "primary", NULL);
        if (!raw_p)
            raw_p = g_key_file_get_string(key, "Switcher", "latin", NULL);
        g_autofree char *raw_s = g_key_file_get_string(key, "Switcher", "secondary", NULL);
        const char *p = normalize_layout_code(raw_p, "us");
        const char *sec = normalize_layout_code(raw_s, "ru");
        if (!strcmp(p, sec))
            sec = !strcmp(p, "ru") ? "us" : "ru";
        g_strlcpy(cached.primary, p, sizeof cached.primary);
        g_strlcpy(cached.secondary, sec, sizeof cached.secondary);
        cs_set_pair(cached.primary, cached.secondary);
        cached_sec = st.st_mtim.tv_sec;
        cached_nsec = st.st_mtim.tv_nsec;
        cached_size = st.st_size;
        have_cache = TRUE;
    }
    Settings res = cached;
    g_autofree char *pause = pause_path();
    if (res.layout && g_file_test(pause, G_FILE_TEST_EXISTS))
        res.layout = FALSE;
    return res;
}

/* Hyprland's IPC closes the stream after one response. Bound both wait time
 * and response size so a stalled compositor cannot indefinitely block input. */
static char *request(const char *command) {
    const char *instance = g_getenv("HYPRLAND_INSTANCE_SIGNATURE");
    if (!instance)
        return NULL;
    g_autofree char *path =
        g_build_filename(g_get_user_runtime_dir(), "hypr", instance, ".socket.sock", NULL);
    struct sockaddr_un addr = {.sun_family = AF_UNIX};
    if (g_strlcpy(addr.sun_path, path, sizeof addr.sun_path) >= sizeof addr.sun_path)
        return NULL;
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return NULL;
    struct timeval limit = {.tv_usec = 12000};
    setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &limit, sizeof limit);
    setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &limit, sizeof limit);
    GString *data = NULL;
    if (connect(fd, (struct sockaddr *)&addr, sizeof addr) == 0 &&
        send(fd, command, strlen(command), MSG_NOSIGNAL) == (ssize_t)strlen(command)) {
        data = g_string_new(NULL);
        char buf[8192];
        ssize_t n;
        while ((n = recv(fd, buf, sizeof buf, 0)) > 0 && data->len < 256 * 1024)
            g_string_append_len(data, buf, n);
        if (n != 0) {
            g_string_free(data, TRUE);
            data = NULL;
        }
    }
    close(fd);
    return data ? g_string_free(data, FALSE) : NULL;
}
static json_object *query(const char *command) {
    g_autofree char *data = request(command);
    return data ? json_tokener_parse(data) : NULL;
}
static const char *field(json_object *obj, const char *name) {
    const char *value = json_object_get_string(json_object_object_get(obj, name));
    return value ? value : "";
}
static gboolean listed(const char *id, json_object *items) {
    for (size_t i = 0; i < json_object_array_length(items); i++) {
        const char *rule = json_object_get_string(json_object_array_get_idx(items, i));
        if (rule && (!g_ascii_strcasecmp(id, rule) || (!g_ascii_strcasecmp(rule, "jetbrains-*") &&
                                                       g_str_has_prefix(id, "jetbrains-"))))
            return TRUE;
    }
    return FALSE;
}
static gboolean blocked(const char *id, const char *initial) {
    static json_object *cached_root = NULL;
    static gboolean cached_exists = FALSE;
    static gboolean cached_defaults = TRUE;
    static time_t cached_sec = 0;
    static long cached_nsec = 0;
    static off_t cached_size = -1;

    g_autofree char *path = config_path("excluded-apps.json");
    struct stat st;
    gboolean exists = (stat(path, &st) == 0);
    if (!exists) {
        if (cached_root) {
            json_object_put(cached_root);
            cached_root = NULL;
        }
        cached_exists = FALSE;
        cached_defaults = TRUE;
        cached_size = -1;
    } else if (!cached_exists || st.st_mtim.tv_sec != cached_sec ||
               st.st_mtim.tv_nsec != cached_nsec || st.st_size != cached_size) {
        if (cached_root) {
            json_object_put(cached_root);
            cached_root = NULL;
        }
        cached_root = json_object_from_file(path);
        cached_defaults = json_object_is_type(cached_root, json_type_array);
        cached_exists = TRUE;
        cached_sec = st.st_mtim.tv_sec;
        cached_nsec = st.st_mtim.tv_nsec;
        cached_size = st.st_size;
    }

    gboolean result = FALSE;
    if (cached_exists) {
        json_object *rules =
            cached_defaults ? cached_root : json_object_object_get(cached_root, "applications");
        result = !json_object_is_type(rules, json_type_array) || listed(id, rules) ||
                 listed(initial, rules);
    }
    if (cached_defaults) {
        const char *ids[] = {id, initial, NULL};
        for (int i = 0; ids[i]; i++)
            if (!strcmp(ids[i], "code") || !strcmp(ids[i], "code-insiders") ||
                !strcmp(ids[i], "codium") || g_str_has_prefix(ids[i], "jetbrains-"))
                return TRUE;
    }
    return result;
}
static gboolean protected(const char *id) {
    const char *names[] = {"term",     "kitty",   "foot",      "alacritty", "wezterm",
                           "password", "keepass", "bitwarden", "pinentry",  NULL};
    for (int i = 0; names[i]; i++)
        if (strstr(id, names[i]))
            return TRUE;
    return FALSE;
}
gboolean current_focus(Focus *out, gboolean native_only, gboolean allow_terminal) {
    json_object *win = query("j/activewindow");
    if (!win)
        return FALSE;
    g_autofree char *id = g_ascii_strdown(field(win, "class"), -1);
    g_autofree char *initial = g_ascii_strdown(field(win, "initialClass"), -1);
    const char *address = field(win, "address");
    gboolean ok =
        *id && *address && !blocked(id, initial) &&
        (allow_terminal || (!protected(id) && !protected(initial))) &&
        !(native_only && json_object_get_boolean(json_object_object_get(win, "xwayland")));
    if (ok) {
        g_strlcpy(out->address, address, sizeof out->address);
        g_strlcpy(out->app_class, id, sizeof out->app_class);
        out->pid = json_object_get_int(json_object_object_get(win, "pid"));
        out->browser = g_str_has_prefix(id, "yandex-browser") ||
                       g_str_has_prefix(id, "ru.yandex.desktop.browser") || !strcmp(id, "code") ||
                       !strcmp(id, "code-oss") || !strcmp(id, "code-insiders") ||
                       !strcmp(id, "codium") || !strcmp(id, "vscodium") ||
                       g_str_has_prefix(id, "chromium") || g_str_has_prefix(id, "google-chrome") ||
                       g_str_has_prefix(id, "brave") || g_str_has_prefix(id, "vivaldi") ||
                       g_str_has_prefix(id, "opera") || g_str_has_prefix(id, "electron");
    }
    json_object_put(win);
    return ok;
}
gboolean same_focus(const Focus *expected, gboolean native_only) {
    Focus now = {0};
    return current_focus(&now, native_only, FALSE) && !strcmp(now.address, expected->address);
}
static gboolean is_physical_keyboard(const char *name) {
    if (!name || !*name)
        return FALSE;
    if (g_str_has_prefix(name, "hl-virtual-keyboard") || g_str_has_prefix(name, "video-bus") ||
        g_str_has_prefix(name, "power-button") || g_str_has_prefix(name, "sleep-button"))
        return FALSE;
    return TRUE;
}
static gboolean is_real_keyboard(const char *name, gboolean is_main) {
    (void)is_main;
    return is_physical_keyboard(name);
}
static json_object *pick_primary_keyboard(json_object *items) {
    size_t count = json_object_array_length(items);
    json_object *phys_fallback = NULL;
    json_object *main_fallback = NULL;
    for (size_t i = 0; i < count; i++) {
        json_object *kb = json_object_array_get_idx(items, i);
        const char *name = field(kb, "name");
        gboolean is_main = json_object_get_boolean(json_object_object_get(kb, "main"));
        if (is_physical_keyboard(name)) {
            if (is_main)
                return kb;
            if (!phys_fallback)
                phys_fallback = kb;
        } else if (is_main && !main_fallback) {
            main_fallback = kb;
        }
    }
    return phys_fallback ? phys_fallback : main_fallback;
}
static int layout_code_to_slot(const char *code, const Settings *opts) {
    if (!code || !*code)
        return -1;
    if (!strcmp(code, opts->secondary))
        return 1;
    if (!strcmp(code, opts->primary))
        return 0;
    return !strcmp(code, "ru") ? 1 : 0;
}
static gboolean change_group(const char *requested, gboolean previous, gboolean force,
                             int *new_group_out) {
    if (new_group_out)
        *new_group_out = -1;
    Settings opts = settings();
    json_object *devices = query("j/devices");
    json_object *items = json_object_object_get(devices, "keyboards");
    gboolean was_ru = FALSE;
    g_auto(GStrv) groups = NULL;
    if (!json_object_is_type(items, json_type_array))
        goto done;
    size_t count = json_object_array_length(items);
    json_object *main = pick_primary_keyboard(items);
    if (!main)
        goto done;
    groups = g_strsplit(field(main, "layout"), ",", -1);
    guint n = g_strv_length(groups);
    if (n < 2)
        goto done;
    guint index = (guint)json_object_get_int(json_object_object_get(main, "active_layout_index"));
    was_ru = !strcmp(groups[(index + n - 1) % n], opts.secondary);
    if (previous)
        goto done;
    const char *target = requested ? requested : groups[(index + 1) % n];
    if (new_group_out)
        *new_group_out = layout_code_to_slot(target, &opts);
    for (size_t i = 0; i < count; i++) {
        json_object *kb = json_object_array_get_idx(items, i);
        const char *name = field(kb, "name");
        gboolean is_main = json_object_get_boolean(json_object_object_get(kb, "main"));
        if (!is_real_keyboard(name, is_main))
            continue;
        g_auto(GStrv) local = g_strsplit(field(kb, "layout"), ",", -1);
        guint n_local = g_strv_length(local);
        guint cur_idx =
            (guint)json_object_get_int(json_object_object_get(kb, "active_layout_index"));
        for (guint j = 0; j < n_local; j++) {
            if (!strcmp(local[j], target)) {
                if (cur_idx != j) {
                    g_autofree char *cmd = g_strdup_printf("/switchxkblayout %s %u", name, j);
                    g_free(request(cmd));
                } else if (force && n_local >= 2) {
                    guint other = (j + 1) % n_local;
                    g_autofree char *cmd1 = g_strdup_printf("/switchxkblayout %s %u", name, other);
                    g_autofree char *cmd2 = g_strdup_printf("/switchxkblayout %s %u", name, j);
                    g_free(request(cmd1));
                    g_free(request(cmd2));
                }
                break;
            }
        }
    }
done:
    json_object_put(devices);
    return was_ru;
}
int keyboard_group_sync(const char *target) {
    int grp = -1;
    change_group(target, FALSE, FALSE, &grp);
    return grp;
}
int keyboard_group_force(const char *target) {
    int grp = -1;
    change_group(target, FALSE, TRUE, &grp);
    return grp;
}
void keyboard_group(const char *target) { (void)keyboard_group_sync(target); }
gboolean previous_russian(void) { return change_group(NULL, TRUE, FALSE, NULL); }
gboolean query_xkb_rules(XkbRules *out, int *layout_idx, gboolean *caps_lock) {
    Settings opts = settings();
    json_object *devices = query("j/devices");
    if (!devices)
        return FALSE;
    json_object *items = json_object_object_get(devices, "keyboards");
    gboolean ok = FALSE;
    if (json_object_is_type(items, json_type_array)) {
        json_object *main = pick_primary_keyboard(items);
        if (main) {
            if (out) {
                g_strlcpy(out->rules, field(main, "rules"), sizeof out->rules);
                g_strlcpy(out->model, field(main, "model"), sizeof out->model);
                g_strlcpy(out->layout, field(main, "layout"), sizeof out->layout);
                g_strlcpy(out->variant, field(main, "variant"), sizeof out->variant);
                g_strlcpy(out->options, field(main, "options"), sizeof out->options);
            }
            g_auto(GStrv) groups = g_strsplit(field(main, "layout"), ",", -1);
            guint n = g_strv_length(groups);
            guint idx =
                (guint)json_object_get_int(json_object_object_get(main, "active_layout_index"));
            if (layout_idx) {
                if (idx < n && !strcmp(groups[idx], opts.secondary))
                    *layout_idx = 1;
                else if (idx < n && !strcmp(groups[idx], opts.primary))
                    *layout_idx = 0;
                else
                    *layout_idx = (idx == 0) ? 0 : 1;
            }
            if (caps_lock)
                *caps_lock = json_object_get_boolean(json_object_object_get(main, "capsLock"));
            ok = TRUE;
        }
    }
    json_object_put(devices);
    return ok;
}
gboolean query_keyboard_state(int *layout_idx, gboolean *caps_lock) {
    return query_xkb_rules(NULL, layout_idx, caps_lock);
}
int connect_hypr_events(void) {
    const char *instance = g_getenv("HYPRLAND_INSTANCE_SIGNATURE");
    if (!instance)
        return -1;
    g_autofree char *path =
        g_build_filename(g_get_user_runtime_dir(), "hypr", instance, ".socket2.sock", NULL);
    struct sockaddr_un addr = {.sun_family = AF_UNIX};
    if (g_strlcpy(addr.sun_path, path, sizeof addr.sun_path) >= sizeof addr.sun_path)
        return -1;
    int fd = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return -1;
    if (connect(fd, (struct sockaddr *)&addr, sizeof addr) < 0 && errno != EINPROGRESS) {
        close(fd);
        return -1;
    }
    return fd;
}
int dgram_socket(const char *name) {
    g_autofree char *path = g_build_filename(g_get_user_runtime_dir(), name, NULL);
    unlink(path);
    int fd = socket(AF_UNIX, SOCK_DGRAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (fd < 0)
        return -1;
    struct sockaddr_un addr = {.sun_family = AF_UNIX};
    if (g_strlcpy(addr.sun_path, path, sizeof addr.sun_path) >= sizeof addr.sun_path) {
        close(fd);
        return -1;
    }
    if (bind(fd, (struct sockaddr *)&addr, sizeof addr) < 0) {
        close(fd);
        return -1;
    }
    chmod(path, 0600);
    return fd;
}
const char *text_group(const char *text) {
    for (; *text; text = g_utf8_next_char(text)) {
        GUnicodeScript script = g_unichar_get_script(g_utf8_get_char(text));
        if (script == G_UNICODE_SCRIPT_LATIN)
            return "us";
        if (script == G_UNICODE_SCRIPT_CYRILLIC)
            return "ru";
    }
    return NULL;
}
static gboolean contains_ci(const char *hay, const char *needle) {
    size_t nlen = strlen(needle);
    if (nlen == 0)
        return TRUE;
    for (const char *p = hay; *p; p++) {
        size_t i = 0;
        while (i < nlen && p[i] && g_ascii_tolower(p[i]) == g_ascii_tolower(needle[i]))
            i++;
        if (i == nlen)
            return TRUE;
    }
    return FALSE;
}
static gboolean has_code_prefix(const char *s, const char *code) {
    return !g_ascii_strncasecmp(s, code, 2) && (s[2] == '\0' || !g_ascii_isalpha(s[2]));
}
const char *keymap_name_to_code(const char *keymap) {
    if (!keymap || !*keymap)
        return NULL;
    if (contains_ci(keymap, "russian") || has_code_prefix(keymap, "ru"))
        return "ru";
    if (contains_ci(keymap, "french") || has_code_prefix(keymap, "fr"))
        return "fr";
    if (contains_ci(keymap, "german") || has_code_prefix(keymap, "de"))
        return "de";
    if (contains_ci(keymap, "spanish") || has_code_prefix(keymap, "es"))
        return "es";
    if (contains_ci(keymap, "english") || has_code_prefix(keymap, "us") ||
        has_code_prefix(keymap, "en"))
        return "us";
    return NULL;
}
static sqlite3 *learn_db;
static guint8 learn_salt[32];
static GHashTable *session_ignored;

/* Returns 1 if DB is ready, -1 if DB does not exist yet (when !create), 0 on error. */
static int ensure_learn_db(gboolean create) {
    if (learn_db)
        return 1;
    g_autofree char *dir = g_build_filename(g_get_user_state_dir(), "cajlatland-switcher", NULL);
    g_autofree char *path = g_build_filename(dir, "exceptions.sqlite3", NULL);
    if (!create && !g_file_test(path, G_FILE_TEST_EXISTS))
        return -1;
    if (g_mkdir_with_parents(dir, 0700) < 0)
        return 0;
    if (sqlite3_open(path, &learn_db) != SQLITE_OK)
        goto fail;
    sqlite3_busy_timeout(learn_db, 50);
    if (sqlite3_exec(learn_db,
                     "CREATE TABLE IF NOT EXISTS secret(id INTEGER PRIMARY KEY,salt BLOB);"
                     "CREATE TABLE IF NOT EXISTS ignored(digest BLOB PRIMARY KEY);"
                     "CREATE TABLE IF NOT EXISTS rejections("
                     "digest BLOB PRIMARY KEY,count INTEGER NOT NULL DEFAULT 1);"
                     "INSERT OR IGNORE INTO secret VALUES(1,randomblob(32));",
                     NULL, NULL, NULL) != SQLITE_OK)
        goto fail;
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(learn_db, "SELECT salt FROM secret WHERE id=1", -1, &stmt, NULL) !=
        SQLITE_OK)
        goto fail;
    gboolean ok = sqlite3_step(stmt) == SQLITE_ROW &&
                  sqlite3_column_bytes(stmt, 0) == (int)sizeof learn_salt;
    if (ok)
        memcpy(learn_salt, sqlite3_column_blob(stmt, 0), sizeof learn_salt);
    sqlite3_finalize(stmt);
    if (!ok)
        goto fail;
    return 1;
fail:
    if (learn_db) {
        sqlite3_close(learn_db);
        learn_db = NULL;
    }
    return 0;
}

static void compute_digest(const char *lower, guint8 digest[32], gsize *out_len) {
    g_autoptr(GHmac) mac = g_hmac_new(G_CHECKSUM_SHA256, learn_salt, sizeof learn_salt);
    g_hmac_update(mac, (const guchar *)lower, strlen(lower));
    *out_len = 32;
    g_hmac_get_digest(mac, digest, out_len);
}

static const char *last_token_ptr(const char *s) {
    if (!s || !*s)
        return s;
    const char *p = s + strlen(s);
    while (p > s && (p[-1] == ' ' || p[-1] == '\t' || p[-1] == '\n' || p[-1] == '\r'))
        p--;
    const char *tok = p;
    while (tok > s) {
        const char *prev = g_utf8_prev_char(tok);
        if (g_unichar_isspace(g_utf8_get_char(prev)))
            break;
        tok = prev;
    }
    return tok;
}

gboolean is_word_ignored(const char *word) {
    if (!word || !*word)
        return FALSE;
    g_autofree char *lower = g_utf8_casefold(word, -1);
    if (session_ignored && g_hash_table_contains(session_ignored, lower))
        return TRUE;
    int state = ensure_learn_db(FALSE);
    if (state < 0)
        return FALSE;
    if (state == 0)
        return TRUE;
    guint8 digest[32];
    gsize len = 0;
    compute_digest(lower, digest, &len);
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(learn_db, "SELECT 1 FROM ignored WHERE digest=?", -1, &stmt, NULL) !=
        SQLITE_OK)
        return TRUE;
    sqlite3_bind_blob(stmt, 1, digest, (int)len, SQLITE_STATIC);
    int status = sqlite3_step(stmt);
    sqlite3_finalize(stmt);
    return status != SQLITE_DONE;
}

void record_rejection(const char *word) {
    if (!word || !*word)
        return;
    g_autofree char *lower = g_utf8_casefold(word, -1);
    if (!session_ignored)
        session_ignored = g_hash_table_new_full(g_str_hash, g_str_equal, g_free, NULL);
    g_hash_table_add(session_ignored, g_strdup(lower));
    if (ensure_learn_db(TRUE) != 1)
        return;
    guint8 digest[32];
    gsize len = 0;
    compute_digest(lower, digest, &len);
    sqlite3_stmt *stmt = NULL;
    if (sqlite3_prepare_v2(learn_db,
                           "INSERT INTO rejections(digest,count) VALUES(?,1) "
                           "ON CONFLICT(digest) DO UPDATE SET count=count+1",
                           -1, &stmt, NULL) == SQLITE_OK) {
        sqlite3_bind_blob(stmt, 1, digest, (int)len, SQLITE_STATIC);
        sqlite3_step(stmt);
        sqlite3_finalize(stmt);
    }
    int count = 0;
    if (sqlite3_prepare_v2(learn_db, "SELECT count FROM rejections WHERE digest=?", -1, &stmt,
                           NULL) == SQLITE_OK) {
        sqlite3_bind_blob(stmt, 1, digest, (int)len, SQLITE_STATIC);
        if (sqlite3_step(stmt) == SQLITE_ROW)
            count = sqlite3_column_int(stmt, 0);
        sqlite3_finalize(stmt);
    }
    if (count >= 2 &&
        sqlite3_prepare_v2(learn_db, "INSERT OR IGNORE INTO ignored VALUES(?)", -1, &stmt, NULL) ==
            SQLITE_OK) {
        sqlite3_bind_blob(stmt, 1, digest, (int)len, SQLITE_STATIC);
        sqlite3_step(stmt);
        sqlite3_finalize(stmt);
    }
}

void record_undo_rejection(const char *orig) {
    if (!orig || !*orig)
        return;
    record_rejection(orig);
    const char *tail = last_token_ptr(orig);
    if (tail && *tail && tail != orig)
        record_rejection(tail);
}

gboolean ignored_word(const char *word, gboolean reject) {
    if (reject) {
        record_rejection(word);
        return TRUE;
    }
    return is_word_ignored(word);
}

gboolean corrected(const char *word, Settings options, char *out, size_t cap) {
    return options.enabled && cs_correct(word, options.layout | (options.typos << 1), out, cap) &&
           !is_word_ignored(word);
}

gboolean corrected_phrase(const char *phrase, Settings options, size_t *replace_bytes,
                          unsigned *kind, char *out, size_t cap) {
    if (!options.enabled || !(options.layout || options.typos) || !phrase || !*phrase ||
        !replace_bytes)
        return FALSE;
    unsigned flags = (options.layout ? 1u : 0u) | (options.typos ? 2u : 0u);
    size_t rb = 0;
    unsigned k = 0;
    if (!cs_correct_phrase(phrase, flags, &rb, &k, out, cap))
        return FALSE;
    size_t len = strlen(phrase);
    if (rb == 0 || rb > len)
        return FALSE;
    const char *slice = phrase + len - rb;
    if (is_word_ignored(slice))
        return FALSE;
    const char *last = last_token_ptr(phrase);
    if (last && *last && strcmp(last, slice) != 0 && is_word_ignored(last))
        return FALSE;
    *replace_bytes = rb;
    if (kind)
        *kind = k;
    return TRUE;
}
gboolean corrected_phrase_ai(const char *phrase, Settings options, unsigned active_slot,
                             const char *app_class, size_t *replace_bytes, unsigned *kind,
                             char *target_layout, size_t target_cap, char *out, size_t cap) {
    if (!options.enabled || !(options.layout || options.typos) || !phrase || !*phrase ||
        !replace_bytes)
        return FALSE;
    unsigned flags = (options.layout ? 1u : 0u) | (options.typos ? 2u : 0u) |
                     (options.ai ? 4u : 0u) | (options.ai_learning ? 8u : 0u) |
                     (options.lm_mode ? 16u : 0u) | (options.mixed_caps ? 32u : 0u) |
                     (options.spacing ? 64u : 0u) | (options.grammar ? 128u : 0u) |
                     (options.commas ? 256u : 0u);
    size_t rb = 0;
    unsigned k = 0;
    if (target_layout && target_cap > 0)
        target_layout[0] = '\0';
    if (!cs_correct_phrase_ai(phrase, flags, active_slot, app_class, &rb, &k, target_layout,
                              target_cap, out, cap))
        return FALSE;
    size_t len = strlen(phrase);
    if (rb == 0 || rb > len)
        return FALSE;
    const char *slice = phrase + len - rb;
    if (is_word_ignored(slice))
        return FALSE;
    const char *last = last_token_ptr(phrase);
    if (last && *last && strcmp(last, slice) != 0 && is_word_ignored(last))
        return FALSE;
    *replace_bytes = rb;
    if (kind)
        *kind = k;
    return TRUE;
}
gboolean corrected_phrase_ex(const char *phrase, Settings options, unsigned active_slot,
                             size_t *replace_bytes, unsigned *kind, char *target_layout,
                             size_t target_cap, char *out, size_t cap) {
    return corrected_phrase_ai(phrase, options, active_slot, NULL, replace_bytes, kind,
                               target_layout, target_cap, out, cap);
}
int gesture_fifo(const char *name) {
    g_autofree char *path = g_build_filename(g_get_user_runtime_dir(), name, NULL);
    if (mkfifo(path, 0600) < 0 && errno != EEXIST)
        return -1;
    int fd = open(path, O_NOFOLLOW | O_NONBLOCK | O_RDWR | O_CLOEXEC);
    struct stat st;
    if (fd >= 0 && (!fstat(fd, &st) && S_ISFIFO(st.st_mode) && st.st_uid == getuid()))
        return fd;
    if (fd >= 0)
        close(fd);
    return -1;
}
