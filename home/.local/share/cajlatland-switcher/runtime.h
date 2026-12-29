#pragma once
#include <glib.h>
#include <stdbool.h>
#include <stddef.h>

/* Shared Rust library, UTF-8 input/output. */
void cs_warmup(void);
void cs_set_pair(const char *primary, const char *secondary);
bool cs_correct(const char *word, unsigned flags, char *out, size_t cap);
bool cs_convert(const char *text, bool source_ru, char *out, size_t cap);
bool cs_convert_ex(const char *text, unsigned active_slot, char *target_layout, size_t target_cap,
                   char *out, size_t cap);
bool cs_correct_phrase(const char *phrase, unsigned flags, size_t *replace_bytes,
                       unsigned *kind, char *out, size_t cap);
bool cs_correct_phrase_ex(const char *phrase, unsigned flags, unsigned active_slot,
                          size_t *replace_bytes, unsigned *kind, char *target_layout,
                          size_t target_cap, char *out, size_t cap);
bool cs_correct_phrase_ai(const char *phrase, unsigned flags, unsigned active_slot,
                          const char *app_class, size_t *replace_bytes, unsigned *kind,
                          char *target_layout, size_t target_cap, char *out, size_t cap);
void cs_ai_feedback(unsigned signal, const char *orig, const char *repl, unsigned kind,
                    const char *app_class);
void cs_ai_reset(void);

typedef struct {
    char address[40];
    char app_class[64];
    int pid;
    gboolean browser;
} Focus;
typedef struct {
    gboolean enabled, layout, typos, single, twice, chord, ai, ai_learning;
    gboolean lm_mode, mixed_caps, spacing, grammar, commas;
    char primary[8];
    char secondary[8];
} Settings;
typedef struct {
    char rules[64];
    char model[64];
    char layout[128];
    char variant[128];
    char options[128];
} XkbRules;
typedef struct {
    gboolean active;
    char orig[256];
    char repl[512];
    char orig_group[8];
    char app_class[64];
    unsigned kind;
    char delim;
    gint64 when_us;
    char focus_addr[40];
    gboolean delim_erased;
    gboolean feedback_sent;
} UndoState;

Settings settings(void);
gboolean current_focus(Focus *out, gboolean native_only, gboolean allow_terminal);
gboolean same_focus(const Focus *expected, gboolean native_only);
void keyboard_group(const char *target);
int keyboard_group_sync(const char *target);
int keyboard_group_force(const char *target);
gboolean previous_russian(void);
gboolean query_keyboard_state(int *layout_idx, gboolean *caps_lock);
gboolean query_xkb_rules(XkbRules *out, int *layout_idx, gboolean *caps_lock);
int connect_hypr_events(void);
int dgram_socket(const char *name);
const char *text_group(const char *text);
const char *keymap_name_to_code(const char *keymap);
gboolean corrected(const char *word, Settings options, char *out, size_t cap);
gboolean corrected_phrase(const char *phrase, Settings options, size_t *replace_bytes,
                          unsigned *kind, char *out, size_t cap);
gboolean corrected_phrase_ex(const char *phrase, Settings options, unsigned active_slot,
                             size_t *replace_bytes, unsigned *kind, char *target_layout,
                             size_t target_cap, char *out, size_t cap);
gboolean corrected_phrase_ai(const char *phrase, Settings options, unsigned active_slot,
                             const char *app_class, size_t *replace_bytes, unsigned *kind,
                             char *target_layout, size_t target_cap, char *out, size_t cap);
gboolean is_word_ignored(const char *word);
void record_rejection(const char *word);
void record_undo_rejection(const char *orig);
gboolean ignored_word(const char *word, gboolean reject);
char *pause_path(void);
int gesture_fifo(const char *name);
