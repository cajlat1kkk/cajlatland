/* A toolkit may omit the selection anchor from its IBus context. Keep only
 * accessibility object references. Read text on an explicit double Shift. */
#include <atspi/atspi.h>
#include <string.h>
#include "runtime.h"

static AtspiAccessible *active, *last_selection;
static void event(AtspiEvent *ev, void *unused) {
    if (!strcmp(ev->type, "object:state-changed:focused")) {
        if (ev->detail1) {
            g_set_object(&active, ev->source);
            g_clear_object(&last_selection);
        } else if (active == ev->source) {
            g_clear_object(&active);
            g_clear_object(&last_selection);
        }
    } else if (active) {
        g_set_object(&last_selection, ev->source);
    }
    g_boxed_free(ATSPI_TYPE_EVENT, ev);
}
gboolean selection_init(gpointer data) {
    if (atspi_init())
        return G_SOURCE_REMOVE;
    atspi_set_timeout(8, 50);
    AtspiEventListener *listener = atspi_event_listener_new(event, NULL, NULL);
    atspi_event_listener_register(listener, "object:state-changed:focused", NULL);
    atspi_event_listener_register(listener, "object:text-selection-changed", NULL);
    g_object_unref(listener);
    return G_SOURCE_REMOVE;
}
static gboolean has_state(AtspiAccessible *node, AtspiStateType state) {
    AtspiStateSet *states = atspi_accessible_get_state_set(node);
    gboolean yes = states && atspi_state_set_contains(states, state);
    g_clear_object(&states);
    return yes;
}
static AtspiAccessible *editable_ancestor(AtspiAccessible *node) {
    AtspiAccessible *p = g_object_ref(node);
    for (int depth = 0; p && depth < 6; depth++) {
        AtspiRole role = atspi_accessible_get_role(p, NULL);
        if (role == ATSPI_ROLE_PASSWORD_TEXT || role == ATSPI_ROLE_DOCUMENT_WEB)
            break;
        if (has_state(p, ATSPI_STATE_EDITABLE))
            return p;
        AtspiAccessible *parent = atspi_accessible_get_parent(p, NULL);
        g_object_unref(p);
        p = parent;
    }
    g_clear_object(&p);
    return NULL;
}
static char *range(AtspiAccessible *node) {
    AtspiText *iface = atspi_accessible_get_text_iface(node);
    if (!iface)
        return NULL;
    char *result = NULL;
    if (atspi_text_get_n_selections(iface, NULL) == 1) {
        AtspiRange *sel = atspi_text_get_selection(iface, 0, NULL);
        if (sel) {
            int start = MIN(sel->start_offset, sel->end_offset),
                end = MAX(sel->start_offset, sel->end_offset);
            if (start >= 0 && end > start && end - start <= 2000)
                result = atspi_text_get_text(iface, start, end, NULL);
            g_boxed_free(ATSPI_TYPE_RANGE, sel);
        }
    }
    g_object_unref(iface);
    return result;
}
static AtspiAccessible *focused_field(int pid) {
    if (!active || pid <= 0 || atspi_accessible_get_process_id(active, NULL) != (guint)pid ||
        !has_state(active, ATSPI_STATE_FOCUSED))
        return NULL;
    return editable_ancestor(active);
}
static gboolean belongs_to_field(AtspiAccessible *node, AtspiAccessible *field) {
    g_autoptr(GObject) current = g_object_ref(G_OBJECT(node));
    for (unsigned depth = 0; current && depth < 8; depth++) {
        AtspiAccessible *accessible = ATSPI_ACCESSIBLE(current);
        if (accessible == field)
            return TRUE;
        AtspiRole role = atspi_accessible_get_role(accessible, NULL);
        if (role == ATSPI_ROLE_PASSWORD_TEXT || role == ATSPI_ROLE_DOCUMENT_WEB)
            return FALSE;
        AtspiAccessible *parent = atspi_accessible_get_parent(accessible, NULL);
        g_clear_object(&current);
        current = parent ? G_OBJECT(parent) : NULL;
    }
    return FALSE;
}

char *field_selection(int pid) {
    AtspiAccessible *field = focused_field(pid);
    if (!field)
        return NULL;
    char *text = range(field);
    // Chromium can put the selection on an editable paragraph or static
    // text child. Its offsets belong to that child, not the editor root.
    if ((!text || !*text || strstr(text, "\xef\xbf\xbc")) && last_selection &&
        last_selection != field && belongs_to_field(last_selection, field)) {
        g_free(text);
        text = range(last_selection);
    }
    if (text && (!*text || strstr(text, "\xef\xbf\xbc")))
        g_clear_pointer(&text, g_free);
    g_object_unref(field);
    return text;
}

// Chromium can supply neither surrounding text nor a deletion operation. For
// an explicit gesture only, select the verified previous word in the editor.
// The subsequent IBus commit then replaces that selection through the toolkit.
gboolean select_previous_word(const Focus *expected, char *out, size_t capacity) {
    AtspiAccessible *field = focused_field(expected->pid);
    if (!field)
        return FALSE;
    AtspiText *iface = atspi_accessible_get_text_iface(field);
    g_object_unref(field);
    if (!iface)
        return FALSE;
    gboolean ok = FALSE;
    int end = atspi_text_get_caret_offset(iface, NULL);
    int base = MAX(0, end - 256);
    g_autofree char *context = NULL;
    if (end <= 0 || atspi_text_get_n_selections(iface, NULL) != 0)
        goto done;
    context = atspi_text_get_text(iface, base, end, NULL);
    if (!context || !g_utf8_validate(context, -1, NULL) || g_utf8_strlen(context, -1) != end - base)
        goto done;
    const char *p = context + strlen(context);
    while (p > context && (p[-1] == ' ' || p[-1] == '\t'))
        p--;
    const char *word_end = p;
    while (p > context) {
        const char *prev = g_utf8_prev_char(p);
        if (g_unichar_isspace(g_utf8_get_char(prev)))
            break;
        p = prev;
    }
    if (p == word_end || (p == context && base))
        goto done;
    int start = base + g_utf8_pointer_to_offset(context, p);
    if (!cs_convert(p, !text_group(p) && previous_russian(), out, capacity))
        goto done;
    if (!same_focus(expected, FALSE) || atspi_text_get_caret_offset(iface, NULL) != end ||
        atspi_text_get_n_selections(iface, NULL) != 0)
        goto done;
    ok = atspi_text_add_selection(iface, start, end, NULL);
done:
    g_object_unref(iface);
    return ok;
}

// Verify that the text immediately before the caret matches expected_utf8
// byte-for-byte, then select that exact range so an IBus commit replaces it.
gboolean select_trailing_text(const Focus *expected, const char *expected_utf8) {
    if (!expected || !expected_utf8 || !*expected_utf8 ||
        !g_utf8_validate(expected_utf8, -1, NULL))
        return FALSE;
    AtspiAccessible *field = focused_field(expected->pid);
    if (!field)
        return FALSE;
    AtspiText *iface = atspi_accessible_get_text_iface(field);
    g_object_unref(field);
    if (!iface)
        return FALSE;
    gboolean ok = FALSE;
    int end = atspi_text_get_caret_offset(iface, NULL);
    glong chars = g_utf8_strlen(expected_utf8, -1);
    g_autofree char *actual = NULL;
    if (chars <= 0 || end < chars || atspi_text_get_n_selections(iface, NULL) != 0)
        goto done;
    int start = end - (int)chars;
    actual = atspi_text_get_text(iface, start, end, NULL);
    if (!actual || strcmp(actual, expected_utf8) != 0)
        goto done;
    if (!same_focus(expected, FALSE) || atspi_text_get_caret_offset(iface, NULL) != end ||
        atspi_text_get_n_selections(iface, NULL) != 0)
        goto done;
    ok = atspi_text_add_selection(iface, start, end, NULL);
done:
    g_object_unref(iface);
    return ok;
}
