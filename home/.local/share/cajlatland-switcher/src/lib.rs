mod language;
mod layout;
mod lexicon;
mod native;
mod spelling;

use std::collections::HashSet;

const TRAILING_PUNCT: [char; 7] = ['!', '?', ':', ';', ',', '.', '…'];

const COMMAND_PREFIXES: &[&str] = &[
    "sudo",
    "systemctl",
    "git",
    "cargo",
    "curl",
    "bash",
    "ssh",
    "SELECT",
    "fn",
    "let",
    "def",
    "import",
];

const KNOWN_TLDS_AND_EXTS: &[&str] = &[
    "com", "org", "net", "ru", "io", "dev", "app", "ai", "gg", "me", "co", "uk", "de", "fr", "jp",
    "cn", "rs", "py", "js", "ts", "tsx", "jsx", "c", "h", "cpp", "hpp", "go", "rb", "sh", "lua",
    "md", "txt", "json", "yaml", "yml", "toml", "ini", "xml", "html", "css", "scss", "sql", "csv",
    "tsv", "log", "cfg", "conf", "env", "lock", "bak", "tmp", "so", "dll", "exe", "bin", "deb",
    "rpm", "tar", "gz", "xz", "zip", "7z", "png", "jpg", "jpeg", "gif", "svg", "webp", "mp3",
    "mp4", "mkv", "wav", "pdf", "doc", "docx", "xls", "xlsx", "service", "desktop", "socket",
];

#[derive(Clone, Copy)]
pub struct Options {
    pub layout: bool,
    pub typos: bool,
    pub threshold: f32,
    pub min_length: usize,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            layout: true,
            typos: true,
            threshold: 0.90,
            min_length: 3,
        }
    }
}

struct Correction {
    text: String,
    kind: u32,
    to_russian: Option<bool>,
}

pub struct Engine {
    ru_words: HashSet<String>,
    en_words: HashSet<String>,
    exceptions: HashSet<String>,
    user_exceptions: HashSet<String>,
    options: Options,
}

fn vocabulary(raw: &str, add_yo_alt: bool) -> HashSet<String> {
    let mut set = HashSet::new();
    for w in raw.split_whitespace() {
        let lower = w.to_lowercase();
        if add_yo_alt && lower.contains('ё') {
            set.insert(lower.replace('ё', "е"));
        }
        set.insert(lower);
    }
    set
}

fn case_like(original: &str, lower: &str) -> Option<String> {
    if original.chars().all(char::is_lowercase) {
        Some(lower.into())
    } else if original.chars().next()?.is_uppercase()
        && original.chars().skip(1).all(char::is_lowercase)
    {
        let mut chars = lower.chars();
        Some(chars.next()?.to_uppercase().chain(chars).collect())
    } else {
        None
    }
}

fn is_known_tld_or_ext(ext: &str) -> bool {
    KNOWN_TLDS_AND_EXTS.contains(&ext)
}

fn is_domain_or_filename(token: &str) -> bool {
    let trimmed = token.trim_end_matches(['!', '?', ',', ';', ':', '…']);
    let candidates = [trimmed, trimmed.strip_suffix('.').unwrap_or("")];
    for cand in candidates {
        if cand.is_empty() {
            continue;
        }
        let Some((stem, ext)) = cand.rsplit_once('.') else {
            continue;
        };
        if stem.is_empty() || ext.is_empty() {
            continue;
        }
        if !stem
            .chars()
            .all(|c| c.is_ascii_alphanumeric() || c == '-' || c == '.')
        {
            continue;
        }
        if ext.chars().all(|c| c.is_ascii_alphanumeric())
            && is_known_tld_or_ext(&ext.to_ascii_lowercase())
        {
            return true;
        }
        // Multi-dot ASCII identifier/path like a.b.c
        if stem.contains('.')
            && !stem.starts_with('.')
            && !stem.ends_with('.')
            && !stem.contains("..")
            && ext.chars().all(|c| c.is_ascii_alphanumeric() || c == '-')
        {
            return true;
        }
    }
    false
}

fn is_protected_token(token: &str) -> bool {
    if token.is_empty() || token.chars().count() > 128 {
        return true;
    }
    let lower_ascii_www = token
        .as_bytes()
        .get(..4)
        .is_some_and(|b| b.eq_ignore_ascii_case(b"www."));
    if token.contains("://")
        || lower_ascii_www
        || token.contains([
            '@', '/', '\\', '_', '=', '*', '(', ')', '#', '$', '%', '+', '|', '^', '&',
        ])
        || token.chars().any(|c| c.is_ascii_digit())
    {
        return true;
    }
    // Protect inline markdown backtick tokens (`foo`) or multi-backtick tokens,
    // while allowing a single ` as Russian ё (e.g. `krf -> ёлка, `;br -> ёжик).
    let backticks = token.bytes().filter(|&b| b == b'`').count();
    if backticks > 1 || (token.starts_with('`') && token.ends_with('`')) {
        return true;
    }

    let mut has_latin = false;
    let mut has_cyrillic = false;
    let mut alpha_count = 0usize;
    let mut upper_count = 0usize;
    let mut internal_upper = false;
    let mut first_is_shifted_punct = false;

    for (idx, c) in token.chars().enumerate() {
        if idx == 0 && layout::is_us_shifted_punct_letter(c) {
            first_is_shifted_punct = true;
        }
        if c.is_ascii_alphabetic() {
            has_latin = true;
        } else if layout::is_cyrillic_letter(c) {
            has_cyrillic = true;
        }
        if c.is_alphabetic() {
            alpha_count += 1;
            if c.is_uppercase() {
                upper_count += 1;
                if idx > 0 {
                    internal_upper = true;
                }
            }
        }
    }

    // Mixed Latin + Cyrillic letters inside the same token.
    if has_latin && has_cyrillic {
        return true;
    }
    // ALL-CAPS acronyms (2+ letters) or internal uppercase (camelCase, PascalCase, GitHub, iPhone).
    if (alpha_count > 1 && upper_count == alpha_count) || internal_upper {
        return true;
    }
    if first_is_shifted_punct && upper_count > 0 {
        return true;
    }

    false
}

fn is_command_line(line: &str) -> bool {
    let first = line.split_whitespace().next().unwrap_or("");
    COMMAND_PREFIXES.contains(&first)
}

/// Returns byte ranges of tokens/spans enclosed in paired backticks on a line.
/// A single leading backtick like `` `krf `` without a matching closing backtick
/// is NOT treated as inline code so Russian `ё` works naturally.
fn inline_code_spans(line: &str) -> Vec<(usize, usize)> {
    let bytes = line.as_bytes();
    let mut spans = Vec::new();
    let mut open: Option<usize> = None;
    let mut i = 0;
    while i < bytes.len() {
        if bytes[i] == b'`' {
            let at_token_start = i == 0 || bytes[i - 1].is_ascii_whitespace();
            let at_token_end = i + 1 == bytes.len()
                || bytes[i + 1].is_ascii_whitespace()
                || matches!(bytes[i + 1], b',' | b'.' | b'!' | b'?' | b';' | b':');
            match open {
                None => {
                    if at_token_start && !at_token_end {
                        open = Some(i);
                    }
                }
                Some(start) => {
                    if at_token_end {
                        spans.push((start, i + 1));
                        open = None;
                    } else if at_token_start {
                        // Previous lone leading backtick wasn't closed; restart from here.
                        open = Some(i);
                    }
                }
            }
        }
        i += 1;
    }
    spans
}

fn in_spans(pos: usize, spans: &[(usize, usize)]) -> bool {
    spans.iter().any(|&(s, e)| pos >= s && pos < e)
}

fn infer_direction(token: &str) -> Option<bool> {
    let mut has_latin = false;
    let mut has_cyrillic = false;
    let mut has_us_punct = false;
    for c in token.chars() {
        if c.is_ascii_alphabetic() {
            has_latin = true;
        } else if layout::is_cyrillic_letter(c) {
            has_cyrillic = true;
        } else if layout::is_us_punct_letter(c) {
            has_us_punct = true;
        }
    }
    if has_cyrillic && !has_latin {
        Some(false)
    } else if (has_latin || has_us_punct) && !has_cyrillic {
        Some(true)
    } else {
        None
    }
}

fn matches_target_script(word: &str, to_russian: bool) -> bool {
    let mut has_alpha = false;
    for c in word.chars() {
        if c == '-' {
            continue;
        }
        if to_russian {
            if ('а'..='я').contains(&c) || c == 'ё' {
                has_alpha = true;
            } else {
                return false;
            }
        } else if c.is_ascii_lowercase() {
            has_alpha = true;
        } else if c == '\'' {
            // Allow internal apostrophe for English contractions like don't / it's
            continue;
        } else {
            return false;
        }
    }
    has_alpha
}

impl Engine {
    pub fn new(options: Options) -> Self {
        Self {
            ru_words: vocabulary(include_str!("../dictionaries/ru.txt"), true),
            en_words: vocabulary(include_str!("../dictionaries/en.txt"), false),
            exceptions: vocabulary(include_str!("../dictionaries/exceptions.txt"), false),
            user_exceptions: HashSet::new(),
            options,
        }
    }

    pub fn exclude(&mut self, word: &str) {
        self.user_exceptions.insert(word.to_lowercase());
    }

    fn is_core_word(&self, lower: &str, russian: bool) -> bool {
        if russian {
            self.ru_words.contains(lower)
        } else {
            self.en_words.contains(lower)
        }
    }

    fn is_lexicon_word(&self, lower: &str) -> bool {
        if self.ru_words.contains(lower)
            || self.en_words.contains(lower)
            || lexicon::contains(lower)
        {
            return true;
        }
        if lower.contains('ё') && lexicon::contains(&lower.replace('ё', "е")) {
            return true;
        }
        if lower.contains('-') && !lower.starts_with('-') && !lower.ends_with('-') {
            let mut parts = 0usize;
            for part in lower.split('-') {
                if part.is_empty() {
                    return false;
                }
                if !(self.ru_words.contains(part)
                    || self.en_words.contains(part)
                    || lexicon::contains(part))
                {
                    return false;
                }
                parts += 1;
            }
            return parts >= 2;
        }
        false
    }

    fn is_target_known(&self, converted: &str, to_russian: bool) -> bool {
        if !matches_target_script(converted, to_russian) {
            return false;
        }
        if self.is_core_word(converted, to_russian) || lexicon::contains(converted) {
            return true;
        }
        if to_russian && converted.contains('ё') && lexicon::contains(&converted.replace('ё', "е"))
        {
            return true;
        }
        if converted.contains('-') && !converted.starts_with('-') && !converted.ends_with('-') {
            let mut parts = 0usize;
            for part in converted.split('-') {
                if part.is_empty() || !matches_target_script(part, to_russian) {
                    return false;
                }
                if !(self.is_core_word(part, to_russian) || lexicon::contains(part)) {
                    return false;
                }
                parts += 1;
            }
            return parts >= 2;
        }
        false
    }

    fn is_protected_domain_or_filename(&self, token: &str) -> bool {
        if !is_domain_or_filename(token) {
            return false;
        }
        // Distinguish real filenames/domains (main.c, runtime.h, app.rb, example.com)
        // from Russian words containing 'ю' ('.' on US keys) such as gk.c -> плюс,
        // vfybr.h -> маникюр, rh.rb -> крюки, nh.rb -> трюки, dtk.h -> велюр.
        let trimmed = token.trim_end_matches(['!', '?', ',', ';', ':', '…']);
        let cand = trimmed.strip_suffix('.').unwrap_or(trimmed);
        if let Some((stem, ext)) = cand.rsplit_once('.') {
            if !stem.contains('.')
                && !stem.contains('-')
                && ext.len() <= 2
                && !stem.chars().any(|c| c.is_ascii_digit())
            {
                let stem_lower = stem.to_ascii_lowercase();
                let stem_known_en = self.en_words.contains(&stem_lower)
                    || self.exceptions.contains(&stem_lower)
                    || lexicon::contains(&stem_lower);
                if !stem_known_en {
                    if let Some(conv) = layout::convert(cand, true) {
                        if layout::is_valid_case_shape(&conv)
                            && self.is_target_known(&conv.to_lowercase(), true)
                        {
                            return false;
                        }
                    }
                }
            }
        }
        true
    }

    fn try_layout_exact(&self, stem: &str, options: Options) -> Option<(String, bool)> {
        if options.threshold >= 1.0 {
            return None;
        }
        let lower = stem.to_lowercase();
        if self.user_exceptions.contains(&lower)
            || self.exceptions.contains(&lower)
            || self.is_lexicon_word(&lower)
        {
            return None;
        }
        let to_russian = infer_direction(stem)?;
        let other = layout::convert(stem, to_russian)?;
        if !layout::is_valid_case_shape(&other) {
            return None;
        }
        let converted = other.to_lowercase();
        if !self.is_target_known(&converted, to_russian) {
            return None;
        }
        let char_len = converted.chars().count();
        let has_punct_letter = to_russian && layout::has_us_punct_letter(stem);

        if char_len == 2 {
            // Standalone 2-letter conversion only when glued with a US punctuation-letter
            // (e.g. ;t -> же, ,s -> бы, e; -> уж) and target is a core Russian word.
            if has_punct_letter
                && self.is_core_word(&converted, to_russian)
                && options.threshold <= 0.94
            {
                return Some((other, to_russian));
            }
            return None;
        }

        if char_len < options.min_length.max(3) {
            return None;
        }

        let tgt = language::score(&converted, to_russian);
        let src = language::score(&lower, !to_russian);

        if char_len == 3 {
            let in_core = self.is_core_word(&converted, to_russian);
            if !in_core && !has_punct_letter {
                // Caramba precision guard: 3-letter words without punctuation-letters
                // must match a core everyday word (prevents dev abbreviations like
                // buf/cfg/req from converting into obscure 3-letter inflections).
                return None;
            }
            let base = if in_core || has_punct_letter {
                0.95
            } else {
                0.92
            };
            let delta = ((tgt.combined - src.combined) * 0.008).clamp(-0.04, 0.04);
            let confidence = (base + delta).clamp(0.0, 0.99);
            return (options.threshold <= confidence).then_some((other, to_russian));
        }

        // char_len >= 4 exact dictionary match.
        let delta = ((tgt.combined - src.combined) * 0.006).clamp(-0.02, 0.03);
        let confidence = (0.96 + delta).clamp(0.0, 0.99);
        (options.threshold <= confidence).then_some((other, to_russian))
    }

    fn try_layout_typo(&self, stem: &str, options: Options) -> Option<(String, bool)> {
        if !options.typos || options.threshold > 0.95 {
            return None;
        }
        let lower = stem.to_lowercase();
        if self.user_exceptions.contains(&lower)
            || self.exceptions.contains(&lower)
            || self.is_lexicon_word(&lower)
        {
            return None;
        }
        let to_russian = infer_direction(stem)?;
        let other = layout::convert(stem, to_russian)?;
        if !layout::is_valid_case_shape(&other) {
            return None;
        }
        let converted = other.to_lowercase();
        if converted.chars().count() < 4.max(options.min_length) {
            return None;
        }
        let right = spelling::known(&converted)?;
        let fixed = case_like(&other, right)?;
        Some((fixed, to_russian))
    }

    fn try_layout_oov(&self, stem: &str, options: Options) -> Option<(String, bool)> {
        if options.threshold >= 1.0 {
            return None;
        }
        let lower = stem.to_lowercase();
        if self.user_exceptions.contains(&lower)
            || self.exceptions.contains(&lower)
            || self.is_lexicon_word(&lower)
        {
            return None;
        }
        let to_russian = infer_direction(stem)?;
        let other = layout::convert(stem, to_russian)?;
        if !layout::is_valid_case_shape(&other) {
            return None;
        }
        let converted = other.to_lowercase();
        let char_len = converted.chars().count();
        if char_len < 4.max(options.min_length) {
            return None;
        }
        if !matches_target_script(&converted, to_russian)
            || converted.contains('\'')
            || !language::has_vowel(&converted, to_russian)
            || language::has_impossible_pattern(&converted, to_russian)
        {
            return None;
        }

        let tgt = language::score(&converted, to_russian);
        if !tgt.valid_chars || tgt.unseen_bg > 0 {
            return None;
        }
        let max_unseen_tg = if char_len >= 8 { 1 } else { 0 };
        if tgt.unseen_tg > max_unseen_tg {
            return None;
        }
        if tgt.avg_bg < -4.6 || tgt.avg_tg < -5.5 {
            return None;
        }

        let has_punct_letter = to_russian && layout::has_us_punct_letter(stem);
        let src = language::score(&lower, !to_russian);

        let confidence = if has_punct_letter {
            // Internal US punctuation-letter that maps to a natural Russian word.
            // Guard against trailing sentence punctuation masquerading as a letter.
            if tgt.combined > -4.8 {
                0.93 + ((tgt.combined + 4.8) * 0.02).clamp(0.0, 0.05)
            } else {
                return None;
            }
        } else {
            // Pure alphabetic OOV: require unmistakable wrong-layout evidence.
            let src_looks_impossible = src.unseen_bg >= 1 || src.unseen_tg >= 2;
            let margin = tgt.combined - src.combined;
            if !src_looks_impossible || src.combined > -6.2 || margin < 3.0 {
                return None;
            }
            (0.90 + ((margin - 3.0) * 0.025).clamp(0.0, 0.08)).clamp(0.0, 0.98)
        };

        (options.threshold <= confidence).then_some((other, to_russian))
    }

    fn evaluate_token(&self, token: &str, options: Options) -> Option<Correction> {
        if is_protected_token(token) || self.is_protected_domain_or_filename(token) {
            return None;
        }
        let lower = token.to_lowercase();
        if self.user_exceptions.contains(&lower)
            || self.exceptions.contains(&lower)
            || self.is_lexicon_word(&lower)
        {
            return None;
        }

        let fully_trimmed = token.trim_end_matches(TRAILING_PUNCT);
        if !fully_trimmed.is_empty() && fully_trimmed.len() < token.len() {
            let trimmed_lower = fully_trimmed.to_lowercase();
            if self.user_exceptions.contains(&trimmed_lower)
                || self.exceptions.contains(&trimmed_lower)
                || self.is_lexicon_word(&trimmed_lower)
            {
                return None;
            }
        }

        // Phase 1: Exact dictionary layout match (full token first, then peel trailing punct 1 char at a time).
        if options.layout {
            let mut stem = token;
            for _ in 0..=6 {
                if stem.is_empty() {
                    break;
                }
                if let Some((mut converted, to_russian)) = self.try_layout_exact(stem, options) {
                    converted.push_str(&token[stem.len()..]);
                    return Some(Correction {
                        text: converted,
                        kind: 1,
                        to_russian: Some(to_russian),
                    });
                }
                let Some(last) = stem.chars().next_back() else {
                    break;
                };
                if !TRAILING_PUNCT.contains(&last) {
                    break;
                }
                stem = &stem[..stem.len() - last.len_utf8()];
            }

            // Phase 2: Layout + known typo (e.g. ghbdnt -> привет).
            if options.typos {
                let mut stem = token;
                for _ in 0..=6 {
                    if stem.is_empty() {
                        break;
                    }
                    if let Some((mut fixed, to_russian)) = self.try_layout_typo(stem, options) {
                        fixed.push_str(&token[stem.len()..]);
                        return Some(Correction {
                            text: fixed,
                            kind: 3,
                            to_russian: Some(to_russian),
                        });
                    }
                    let Some(last) = stem.chars().next_back() else {
                        break;
                    };
                    if !TRAILING_PUNCT.contains(&last) {
                        break;
                    }
                    stem = &stem[..stem.len() - last.len_utf8()];
                }
            }

            // Phase 3: OOV / neologism / slang via compiled n-gram model.
            let mut stem = token;
            for _ in 0..=6 {
                if stem.is_empty() {
                    break;
                }
                if let Some((mut converted, to_russian)) = self.try_layout_oov(stem, options) {
                    converted.push_str(&token[stem.len()..]);
                    return Some(Correction {
                        text: converted,
                        kind: 1,
                        to_russian: Some(to_russian),
                    });
                }
                let Some(last) = stem.chars().next_back() else {
                    break;
                };
                if !TRAILING_PUNCT.contains(&last) {
                    break;
                }
                stem = &stem[..stem.len() - last.len_utf8()];
            }
        }

        // Phase 4: Safe same-script typo correction.
        if !options.typos || options.threshold >= 1.0 {
            return None;
        }
        let word = fully_trimmed;
        let word_len = word.chars().count();
        if word_len < 3
            || !word.chars().all(char::is_alphabetic)
            || !layout::is_valid_case_shape(word)
        {
            return None;
        }
        let word_lower = word.to_lowercase();
        if self.user_exceptions.contains(&word_lower)
            || self.exceptions.contains(&word_lower)
            || self.is_lexicon_word(&word_lower)
        {
            return None;
        }

        if let Some(right) = spelling::known(&word_lower) {
            if options.threshold <= 0.98 {
                let mut fixed = case_like(word, right)?;
                fixed.push_str(&token[word.len()..]);
                return Some(Correction {
                    text: fixed,
                    kind: 2,
                    to_russian: None,
                });
            }
        }

        if word_len < 5 || options.threshold > 0.90 {
            return None;
        }
        let is_ru = word.chars().all(layout::is_cyrillic_letter);
        if !is_ru && !word.is_ascii() {
            return None;
        }
        let seeds = if is_ru {
            &self.ru_words
        } else {
            &self.en_words
        };
        let proposed = spelling::predict(&word_lower, seeds, |w| language::evidence(w, is_ru))?;
        let mut fixed = case_like(word, &proposed)?;
        fixed.push_str(&token[word.len()..]);
        Some(Correction {
            text: fixed,
            kind: 2,
            to_russian: None,
        })
    }

    fn try_absorb_short_word(&self, prev: &str, target_ru: bool) -> Option<String> {
        let len = prev.chars().count();
        if !(1..=3).contains(&len) || is_protected_token(prev) {
            return None;
        }
        let prev_lower = prev.to_lowercase();
        if self.user_exceptions.contains(&prev_lower) {
            return None;
        }
        // Protect 3+ letter built-in exceptions (e.g. ssh, git, api, lol);
        // 1-2 letter lookback words (like yt -> не) are validated against core target words below.
        if len >= 3 && self.exceptions.contains(&prev_lower) {
            return None;
        }
        // Do not overwrite words that are already core words in the source language.
        if self.is_core_word(&prev_lower, !target_ru) {
            return None;
        }
        if len >= 3 && self.is_lexicon_word(&prev_lower) {
            return None;
        }
        // Check conversion direction matches target_ru.
        if infer_direction(prev) != Some(target_ru) {
            return None;
        }
        let converted = layout::convert(prev, target_ru)?;
        if !layout::is_valid_case_shape(&converted) {
            return None;
        }
        let conv_lower = converted.to_lowercase();
        if self.is_core_word(&conv_lower, target_ru) {
            Some(converted)
        } else {
            None
        }
    }

    pub(crate) fn correct_word(&self, word: &str, options: Options) -> Option<String> {
        self.evaluate_token(word, options).map(|c| c.text)
    }

    /// Evaluates the trailing token of `phrase` and, when a layout switch fires,
    /// looks back up to 3 preceding short words on the same line that convert in
    /// the same direction to core words in the target language.
    ///
    /// Returns `(replace_bytes, replacement, kind)` where `kind` bit 0 = layout,
    /// bit 1 = typo.
    pub fn correct_phrase(&self, phrase: &str, options: Options) -> Option<(usize, String, u32)> {
        if phrase.is_empty() || phrase.ends_with(char::is_whitespace) {
            return None;
        }
        let line_start = phrase.rfind('\n').map_or(0, |i| i + 1);
        let line = &phrase[line_start..];
        if is_command_line(line) {
            return None;
        }

        let code_spans = inline_code_spans(line);
        let last_start_in_line = line
            .rfind(char::is_whitespace)
            .map_or(0, |i| i + line[i..].chars().next().unwrap().len_utf8());
        if in_spans(last_start_in_line, &code_spans) {
            return None;
        }

        let last_tok = &line[last_start_in_line..];
        let corr = self.evaluate_token(last_tok, options)?;

        let mut span_start_in_line = last_start_in_line;
        let mut parts: Vec<(&str, String)> = Vec::new();

        if let Some(target_ru) = corr.to_russian {
            if corr.kind & 1 != 0 {
                let mut cursor = span_start_in_line;
                for _ in 0..3 {
                    // Require ASCII space(s) separating lookback tokens.
                    let before = &line[..cursor];
                    let trimmed_spaces = before.trim_end_matches(' ');
                    if trimmed_spaces.len() == before.len() || trimmed_spaces.is_empty() {
                        break;
                    }
                    let spaces = &before[trimmed_spaces.len()..];
                    let prev_start = trimmed_spaces.rfind(char::is_whitespace).map_or(0, |i| {
                        i + trimmed_spaces[i..].chars().next().unwrap().len_utf8()
                    });
                    if in_spans(prev_start, &code_spans) {
                        break;
                    }
                    let prev_tok = &trimmed_spaces[prev_start..];
                    let Some(prev_conv) = self.try_absorb_short_word(prev_tok, target_ru) else {
                        break;
                    };
                    parts.push((spaces, prev_conv));
                    span_start_in_line = prev_start;
                    cursor = prev_start;
                }
            }
        }

        let replace_bytes = line.len() - span_start_in_line;
        if parts.is_empty() {
            return Some((replace_bytes, corr.text, corr.kind));
        }

        let mut combined = String::with_capacity(replace_bytes + 16);
        for (spaces, word) in parts.into_iter().rev() {
            combined.push_str(&word);
            combined.push_str(spaces);
        }
        combined.push_str(&corr.text);
        Some((replace_bytes, combined, corr.kind))
    }

    pub fn correct(&self, text: &str) -> String {
        let mut result = String::with_capacity(text.len());
        for line in text.split_inclusive('\n') {
            if is_command_line(line) {
                result.push_str(line);
                continue;
            }
            let code_spans = inline_code_spans(line);
            let mut out_line = String::with_capacity(line.len());
            let mut pos = 0usize;
            for chunk in line.split_inclusive(char::is_whitespace) {
                let word = chunk.trim_end_matches(char::is_whitespace);
                let ws = &chunk[word.len()..];
                let token_start = pos;
                pos += chunk.len();

                if word.is_empty() {
                    out_line.push_str(ws);
                    continue;
                }
                if in_spans(token_start, &code_spans) {
                    out_line.push_str(word);
                    out_line.push_str(ws);
                    continue;
                }

                out_line.push_str(word);
                if let Some((replace_bytes, replacement, _kind)) =
                    self.correct_phrase(&out_line, self.options)
                {
                    let keep = out_line.len() - replace_bytes;
                    out_line.truncate(keep);
                    out_line.push_str(&replacement);
                }
                out_line.push_str(ws);
            }
            result.push_str(&out_line);
        }
        result
    }
}
