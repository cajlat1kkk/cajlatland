#pragma once
#include <glib.h>
#include <stdbool.h>

/* Shared Rust library, UTF-8 input/output. */
void cs_warmup(void);
bool cs_correct(const char *word, unsigned flags, char *out, size_t cap);
bool cs_convert(const char *text, bool source_ru, char *out, size_t cap);

typedef struct {
    char address[40];
    int pid;
    gboolean browser;
} Focus;
typedef struct {
    gboolean enabled, layout, typos, single, twice, chord;
} Settings;
Settings settings(void);
gboolean current_focus(Focus *out, gboolean native_only, gboolean allow_terminal);
gboolean same_focus(const Focus *expected, gboolean native_only);
void keyboard_group(const char *target);
gboolean previous_russian(void);
const char *text_group(const char *text);
gboolean corrected(const char *word, Settings options, char *out, size_t cap);
gboolean ignored_word(const char *word, gboolean reject);
char *pause_path(void);
int gesture_fifo(const char *name);
