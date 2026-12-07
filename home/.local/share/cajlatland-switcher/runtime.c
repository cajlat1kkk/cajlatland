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
static gboolean option(GKeyFile *key, const char *name) {
    return !g_key_file_has_key(key, "Switcher", name, NULL) ||
           g_key_file_get_boolean(key, "Switcher", name, NULL);
}
Settings settings(void) {
    g_autofree char *path = config_path("switcher.ini");
    g_autoptr(GKeyFile) key = g_key_file_new();
    if (!g_key_file_load_from_file(key, path, G_KEY_FILE_NONE, NULL))
        return (Settings){0};
    g_autofree char *pause = pause_path();
    return (Settings){
        option(key, "enabled"), option(key, "layout") && !g_file_test(pause, G_FILE_TEST_EXISTS),
        option(key, "typos"),   option(key, "single"),
        option(key, "double"),  option(key, "chord")};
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
    g_autofree char *path = config_path("excluded-apps.json");
    gboolean defaults = TRUE, result = FALSE;
    if (g_file_test(path, G_FILE_TEST_EXISTS)) {
        json_object *root = json_object_from_file(path);
        defaults = json_object_is_type(root, json_type_array);
        json_object *rules = defaults ? root : json_object_object_get(root, "applications");
        result = !json_object_is_type(rules, json_type_array) || listed(id, rules) ||
                 listed(initial, rules);
        json_object_put(root);
    }
    if (defaults) {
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
        out->pid = json_object_get_int(json_object_object_get(win, "pid"));
        out->browser = g_str_has_prefix(id, "yandex-browser") ||
                       g_str_has_prefix(id, "ru.yandex.desktop.browser") || !strcmp(id, "code") ||
                       !strcmp(id, "code-oss") || !strcmp(id, "code-insiders") ||
                       !strcmp(id, "codium") || !strcmp(id, "vscodium") ||
                       g_str_has_prefix(id, "chromium") || g_str_has_prefix(id, "google-chrome");
    }
    json_object_put(win);
    return ok;
}
gboolean same_focus(const Focus *expected, gboolean native_only) {
    Focus now = {0};
    return current_focus(&now, native_only, FALSE) && !strcmp(now.address, expected->address);
}
static gboolean change_group(const char *requested, gboolean previous) {
    json_object *devices = query("j/devices");
    json_object *items = json_object_object_get(devices, "keyboards");
    gboolean was_ru = FALSE;
    g_auto(GStrv) groups = NULL;
    if (!json_object_is_type(items, json_type_array))
        goto done;
    size_t count = json_object_array_length(items);
    json_object *main = NULL;
    for (size_t i = 0; i < count; i++) {
        json_object *kb = json_object_array_get_idx(items, i);
        if (json_object_get_boolean(json_object_object_get(kb, "main"))) {
            main = kb;
            break;
        }
    }
    if (!main)
        goto done;
    groups = g_strsplit(field(main, "layout"), ",", -1);
    guint n = g_strv_length(groups);
    if (n < 2)
        goto done;
    guint index = json_object_get_int(json_object_object_get(main, "active_layout_index"));
    was_ru = !strcmp(groups[(index + n - 1) % n], "ru");
    if (previous)
        goto done;
    const char *target = requested ? requested : groups[(index + 1) % n];
    gboolean same = TRUE, needs = FALSE;
    guint target_idx = 0;
    for (size_t i = 0; i < count; i++) {
        json_object *kb = json_object_array_get_idx(items, i);
        if (strcmp(field(kb, "layout"), field(main, "layout")))
            same = FALSE;
        g_auto(GStrv) local = g_strsplit(field(kb, "layout"), ",", -1);
        guint pos;
        if (!g_strv_contains((const gchar *const *)local, target))
            continue;
        for (pos = 0; strcmp(local[pos], target); pos++) {
        }
        target_idx = pos;
        if ((guint)json_object_get_int(json_object_object_get(kb, "active_layout_index")) != pos)
            needs = TRUE;
    }
    if (same && needs) {
        g_autofree char *cmd = g_strdup_printf("/switchxkblayout all %u", target_idx);
        g_free(request(cmd));
    } else if (needs) {
        for (size_t i = 0; i < count; i++) {
            json_object *kb = json_object_array_get_idx(items, i);
            g_auto(GStrv) local = g_strsplit(field(kb, "layout"), ",", -1);
            for (guint j = 0; local[j]; j++)
                if (!strcmp(local[j], target) && (guint)json_object_get_int(json_object_object_get(
                                                     kb, "active_layout_index")) != j) {
                    g_autofree char *cmd =
                        g_strdup_printf("/switchxkblayout %s %u", field(kb, "name"), j);
                    g_free(request(cmd));
                }
        }
    }
done:
    json_object_put(devices);
    return was_ru;
}
void keyboard_group(const char *target) { change_group(target, FALSE); }
gboolean previous_russian(void) { return change_group(NULL, TRUE); }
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
gboolean ignored_word(const char *word, gboolean reject) {
    static sqlite3 *db;
    static guint8 salt[32];
    g_autofree char *lower = NULL;
    g_autoptr(GHmac) mac = NULL;
    if (!db) {
        g_autofree char *dir =
            g_build_filename(g_get_user_state_dir(), "cajlatland-switcher", NULL);
        g_autofree char *path = g_build_filename(dir, "exceptions.sqlite3", NULL);
        if (!reject && !g_file_test(path, G_FILE_TEST_EXISTS))
            return FALSE;
        if (g_mkdir_with_parents(dir, 0700) < 0)
            return TRUE;
        if (sqlite3_open(path, &db) != SQLITE_OK)
            goto fail;
        if (sqlite3_exec(db,
                         "CREATE TABLE IF NOT EXISTS secret(id INTEGER PRIMARY KEY,salt BLOB);"
                         "CREATE TABLE IF NOT EXISTS ignored(digest BLOB PRIMARY KEY);"
                         "INSERT OR IGNORE INTO secret VALUES(1,randomblob(32));",
                         NULL, NULL, NULL) != SQLITE_OK)
            goto fail;
        sqlite3_stmt *stmt = NULL;
        if (sqlite3_prepare_v2(db, "SELECT salt FROM secret WHERE id=1", -1, &stmt, NULL) !=
            SQLITE_OK)
            goto fail;
        gboolean ok =
            sqlite3_step(stmt) == SQLITE_ROW && sqlite3_column_bytes(stmt, 0) == sizeof salt;
        if (ok)
            memcpy(salt, sqlite3_column_blob(stmt, 0), sizeof salt);
        sqlite3_finalize(stmt);
        if (!ok)
            goto fail;
    }
    lower = g_utf8_casefold(word, -1);
    mac = g_hmac_new(G_CHECKSUM_SHA256, salt, sizeof salt);
    g_hmac_update(mac, (guchar *)lower, strlen(lower));
    guint8 digest[32];
    gsize len = sizeof digest;
    g_hmac_get_digest(mac, digest, &len);
    sqlite3_stmt *query = NULL;
    const char *sql =
        reject ? "INSERT OR IGNORE INTO ignored VALUES(?)" : "SELECT 1 FROM ignored WHERE digest=?";
    if (sqlite3_prepare_v2(db, sql, -1, &query, NULL) != SQLITE_OK)
        return TRUE;
    sqlite3_bind_blob(query, 1, digest, len, SQLITE_STATIC);
    int status = sqlite3_step(query);
    sqlite3_finalize(query);
    return reject || status != SQLITE_DONE;
fail:
    sqlite3_close(db);
    db = NULL;
    return TRUE;
}
gboolean corrected(const char *word, Settings options, char *out, size_t cap) {
    return options.enabled && cs_correct(word, options.layout | (options.typos << 1), out, cap) &&
           !ignored_word(word, FALSE);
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
