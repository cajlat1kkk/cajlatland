pub mod context_lm;
pub mod keyboard_geo;
mod language;
mod layout;
mod lexicon;
mod native;
pub mod neural;
pub mod phrase_rules;
mod spelling;
pub mod user_dict;

pub use layout::Lang;

use std::collections::{HashMap, HashSet};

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
    "com", "org", "net", "ru", "io", "dev", "app", "ai", "gg", "me", "co", "uk", "de", "fr", "es",
    "jp", "cn", "rs", "py", "js", "ts", "tsx", "jsx", "c", "h", "cpp", "hpp", "go", "rb", "sh",
    "lua", "md", "txt", "json", "yaml", "yml", "toml", "ini", "xml", "html", "css", "scss", "sql",
    "csv", "tsv", "log", "cfg", "conf", "env", "lock", "bak", "tmp", "so", "dll", "exe", "bin",
    "deb", "rpm", "tar", "gz", "xz", "zip", "7z", "png", "jpg", "jpeg", "gif", "svg", "webp",
    "mp3", "mp4", "mkv", "wav", "pdf", "doc", "docx", "xls", "xlsx", "service", "desktop",
    "socket",
];

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum EngineMode {
    Lite,
    Lm,
}

impl EngineMode {
    pub fn parse(raw: &str) -> Option<Self> {
        match raw.trim().to_ascii_lowercase().as_str() {
            "lite" | "fast" | "light" => Some(Self::Lite),
            "lm" | "context" | "context-lm" => Some(Self::Lm),
            _ => None,
        }
    }

    pub fn as_str(self) -> &'static str {
        match self {
            Self::Lite => "lite",
            Self::Lm => "lm",
        }
    }
}

#[derive(Clone, Copy)]
pub struct Options {
    pub layout: bool,
    pub typos: bool,
    pub threshold: f32,
    pub min_length: usize,
    pub primary: Lang,
    pub secondary: Lang,
    pub ai: bool,
    pub use_online: bool,
    pub use_user_dict: bool,
    pub engine_mode: EngineMode,
    pub mixed_caps: bool,
    pub spacing: bool,
    pub grammar: bool,
    pub commas: bool,
}

impl Default for Options {
    fn default() -> Self {
        Self {
            layout: true,
            typos: true,
            threshold: 0.90,
            min_length: 3,
            primary: Lang::Us,
            secondary: Lang::Ru,
            ai: true,
            use_online: false,
            use_user_dict: false,
            engine_mode: EngineMode::Lite,
            mixed_caps: true,
            spacing: true,
            grammar: true,
            commas: false,
        }
    }
}

struct Correction {
    text: String,
    kind: u32,
    target_lang: Option<Lang>,
}

pub struct Engine {
    core_words: [HashSet<String>; 5],
    exceptions: HashSet<String>,
    user_exceptions: HashSet<String>,
    user_replacements: HashMap<String, String>,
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

fn is_fr_letter_digit_token(token: &str) -> bool {
    let mut alpha = 0usize;
    let mut has_digit = false;
    for c in token.chars() {
        if c.is_ascii_digit() {
            if !matches!(c, '2' | '7' | '9' | '0') {
                return false;
            }
            has_digit = true;
        } else if c.is_alphabetic() {
            alpha += 1;
        }
    }
    has_digit && alpha >= 2
}

fn is_protected_token(token: &str, primary: Lang, secondary: Lang) -> bool {
    if token.is_empty() || token.chars().count() > 128 {
        return true;
    }
    if keyboard_geo::looks_like_secret(token) {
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
    {
        return true;
    }
    if token.chars().any(|c| c.is_ascii_digit()) {
        let fr_active = primary == Lang::Fr || secondary == Lang::Fr;
        if !(fr_active && is_fr_letter_digit_token(token)) {
            return true;
        }
    }
    let backticks = token.bytes().filter(|&b| b == b'`').count();
    let ru_active = primary == Lang::Ru || secondary == Lang::Ru;
    if backticks > 1
        || (token.starts_with('`') && token.ends_with('`'))
        || (backticks > 0 && !ru_active)
    {
        return true;
    }

    let mut has_latin = false;
    let mut has_cyrillic = false;
    let mut alpha_count = 0usize;
    let mut upper_count = 0usize;
    let mut internal_upper = false;
    let mut first_is_shifted_punct = false;

    for (idx, c) in token.chars().enumerate() {
        if idx == 0
            && (layout::is_shifted_punct_letter(c, primary, secondary)
                || layout::is_shifted_punct_letter(c, secondary, primary))
        {
            first_is_shifted_punct = true;
        }
        if layout::is_cyrillic_letter(c) {
            has_cyrillic = true;
        } else if layout::is_latin_letter(c) {
            has_latin = true;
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

    if has_latin && has_cyrillic {
        return true;
    }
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

fn candidate_directions(
    token: &str,
    primary: Lang,
    secondary: Lang,
    active_slot: Option<usize>,
) -> Vec<(Lang, Lang)> {
    if primary == secondary {
        return Vec::new();
    }
    if primary.is_cyrillic() != secondary.is_cyrillic() {
        let ru = Lang::Ru;
        let other = if primary == Lang::Ru {
            secondary
        } else {
            primary
        };
        let mut has_cyrillic = false;
        let mut has_latin = false;
        let mut has_punct_to_ru = false;
        for c in token.chars() {
            if layout::is_cyrillic_letter(c) {
                has_cyrillic = true;
            } else if layout::is_latin_letter(c) {
                has_latin = true;
            } else if layout::is_punct_letter(c, other, ru) {
                has_punct_to_ru = true;
            }
        }
        if has_cyrillic && !has_latin {
            return vec![(ru, other)];
        }
        if (has_latin || has_punct_to_ru) && !has_cyrillic {
            return vec![(other, ru)];
        }
        return Vec::new();
    }

    // Both active layouts are Latin: try active layout's direction first, then the reverse.
    if active_slot == Some(1) {
        vec![(secondary, primary), (primary, secondary)]
    } else {
        vec![(primary, secondary), (secondary, primary)]
    }
}

fn matches_target_script(word: &str, lang: Lang) -> bool {
    let mut has_alpha = false;
    for c in word.chars() {
        if c == '-' {
            continue;
        }
        if c == '\'' && lang.allows_apostrophe() {
            continue;
        }
        if lang.is_lower_letter(c) {
            has_alpha = true;
        } else {
            return false;
        }
    }
    has_alpha
}

impl Engine {
    pub fn new(options: Options) -> Self {
        Self {
            core_words: [
                vocabulary(include_str!("../dictionaries/en.txt"), false),
                vocabulary(include_str!("../dictionaries/ru.txt"), true),
                vocabulary(include_str!("../dictionaries/fr.txt"), false),
                vocabulary(include_str!("../dictionaries/de.txt"), false),
                vocabulary(include_str!("../dictionaries/es.txt"), false),
            ],
            exceptions: vocabulary(include_str!("../dictionaries/exceptions.txt"), false),
            user_exceptions: HashSet::new(),
            user_replacements: HashMap::new(),
            options,
        }
    }

    pub fn exclude(&mut self, word: &str) {
        self.user_exceptions.insert(word.to_lowercase());
    }

    pub fn add_replacement(&mut self, from: &str, to: &str) {
        let key = from.trim().to_lowercase();
        let val = to.trim();
        if !key.is_empty() && !val.is_empty() {
            self.user_replacements.insert(key, val.to_string());
        }
    }

    fn lookup_user_rule(&self, lower: &str, use_user_dict: bool) -> Option<user_dict::UserRule> {
        if let Some(repl) = self.user_replacements.get(lower) {
            return Some(user_dict::UserRule::Replace(repl.clone()));
        }
        if self.user_exceptions.contains(lower) {
            return Some(user_dict::UserRule::Keep);
        }
        if use_user_dict {
            return user_dict::lookup(lower);
        }
        None
    }

    fn is_core_word(&self, lower: &str, lang: Lang) -> bool {
        self.core_words[lang.idx()].contains(lower)
    }

    fn is_known_in_lang(&self, lower: &str, lang: Lang) -> bool {
        if self.is_core_word(lower, lang) || lexicon::contains(lang, lower) {
            return true;
        }
        if lang == Lang::Ru
            && lower.contains('ё')
            && lexicon::contains(lang, &lower.replace('ё', "е"))
        {
            return true;
        }
        if lower.contains('-') && !lower.starts_with('-') && !lower.ends_with('-') {
            let mut parts = 0usize;
            for part in lower.split('-') {
                let ok = if part.chars().count() <= 2 {
                    self.is_core_word(part, lang)
                } else {
                    self.is_core_word(part, lang) || lexicon::contains(lang, part)
                };
                if part.is_empty() || !ok {
                    return false;
                }
                parts += 1;
            }
            return parts >= 2;
        }
        false
    }

    fn is_lexicon_word_pair(&self, lower: &str, primary: Lang, secondary: Lang) -> bool {
        self.is_known_in_lang(lower, primary) || self.is_known_in_lang(lower, secondary)
    }

    fn is_target_known(&self, converted: &str, to: Lang) -> bool {
        if !matches_target_script(converted, to) {
            return false;
        }
        self.is_known_in_lang(converted, to)
    }

    fn is_protected_domain_or_filename(&self, token: &str, primary: Lang, secondary: Lang) -> bool {
        if !is_domain_or_filename(token) {
            return false;
        }
        // Allow Russian words containing 'ю' ('.' on Latin keys) such as gk.c -> плюс,
        // vfybr.h -> маникюр, rh.rb -> крюки when Russian is in the active pair.
        let other = if primary == Lang::Ru {
            Some(secondary)
        } else if secondary == Lang::Ru {
            Some(primary)
        } else {
            None
        };
        if let Some(other_lang) = other {
            let trimmed = token.trim_end_matches(['!', '?', ',', ';', ':', '…']);
            let cand = trimmed.strip_suffix('.').unwrap_or(trimmed);
            if let Some((stem, ext)) = cand.rsplit_once('.') {
                if !stem.contains('.')
                    && !stem.contains('-')
                    && ext.len() <= 2
                    && !stem.chars().any(|c| c.is_ascii_digit())
                {
                    let stem_lower = stem.to_ascii_lowercase();
                    let stem_known_other = self.is_known_in_lang(&stem_lower, other_lang)
                        || self.exceptions.contains(&stem_lower);
                    if !stem_known_other {
                        if let Some(conv) = layout::convert_word(cand, other_lang, Lang::Ru) {
                            if layout::is_valid_case_shape(&conv)
                                && self.is_target_known(&conv.to_lowercase(), Lang::Ru)
                            {
                                return false;
                            }
                        }
                    }
                }
            }
        }
        true
    }

    pub(crate) fn build_decision_features(
        orig: &str,
        repl: &str,
        from: Lang,
        to: Lang,
        in_lexicon: bool,
        is_typo: bool,
    ) -> neural::DecisionFeatures {
        let lower_orig = orig.to_lowercase();
        let lower_repl = repl.to_lowercase();
        let p_src = neural::morph_probs(&lower_orig);
        let p_tgt = neural::morph_probs(&lower_repl);
        let s_src = language::score(&lower_orig, from);
        let s_tgt = language::score(&lower_repl, to);
        neural::DecisionFeatures {
            p_tgt_morph: p_tgt[to.idx()],
            p_src_morph: p_src[from.idx()],
            p_gib_src: p_src[5],
            p_gib_tgt: p_tgt[5],
            ngram_margin: ((s_tgt.combined - s_src.combined) / 6.0).clamp(-1.0, 1.0),
            has_punct_letter: layout::has_punct_letter(orig, from, to),
            in_lexicon,
            is_typo,
            len_norm: (lower_repl.chars().count().min(16) as f32) / 16.0,
        }
    }

    fn eval_exact_direction(
        &self,
        stem: &str,
        lower: &str,
        from: Lang,
        to: Lang,
        options: Options,
        app_class: &str,
    ) -> Option<(String, Lang, bool)> {
        let other = layout::convert_word(stem, from, to)?;
        if other == stem || !layout::is_valid_case_shape(&other) {
            return None;
        }
        let converted = other.to_lowercase();
        if !self.is_target_known(&converted, to) {
            return None;
        }
        let char_len = converted.chars().count();
        let has_punct_letter = layout::has_punct_letter(stem, from, to);

        if char_len == 2 {
            if has_punct_letter && self.is_core_word(&converted, to) && options.threshold <= 0.94 {
                let mut confidence = 0.94f32;
                if options.use_online {
                    let feats = Self::build_decision_features(stem, &other, from, to, true, false);
                    let ctx = neural::FeedbackCtx {
                        orig: stem,
                        repl: &other,
                        primary: options.primary,
                        secondary: options.secondary,
                        app_class,
                    };
                    confidence = neural::online_adjust(confidence, ctx, feats);
                }
                return (options.threshold <= confidence).then_some((other, to, has_punct_letter));
            }
            return None;
        }

        if char_len < options.min_length.max(3) {
            return None;
        }

        let tgt = language::score(&converted, to);
        let src = language::score(lower, from);

        let mut confidence = if char_len == 3 {
            let in_core = self.is_core_word(&converted, to);
            if !in_core && !has_punct_letter {
                return None;
            }
            let base = if in_core || has_punct_letter {
                0.95
            } else {
                0.92
            };
            let delta = ((tgt.combined - src.combined) * 0.008).clamp(-0.04, 0.04);
            (base + delta).clamp(0.0, 0.99)
        } else {
            let delta = ((tgt.combined - src.combined) * 0.006).clamp(-0.02, 0.03);
            (0.96 + delta).clamp(0.0, 0.99)
        };

        if options.use_online {
            let feats = Self::build_decision_features(stem, &other, from, to, true, false);
            let ctx = neural::FeedbackCtx {
                orig: stem,
                repl: &other,
                primary: options.primary,
                secondary: options.secondary,
                app_class,
            };
            confidence = neural::online_adjust(confidence, ctx, feats);
        }
        (options.threshold <= confidence).then_some((other, to, has_punct_letter))
    }

    fn try_layout_exact(
        &self,
        stem: &str,
        options: Options,
        active_slot: Option<usize>,
        app_class: &str,
    ) -> Option<(String, Lang)> {
        if options.threshold >= 1.0 {
            return None;
        }
        let lower = stem.to_lowercase();
        if self.user_exceptions.contains(&lower)
            || self.exceptions.contains(&lower)
            || self.is_lexicon_word_pair(&lower, options.primary, options.secondary)
        {
            return None;
        }
        let dirs = candidate_directions(stem, options.primary, options.secondary, active_slot);
        let mut hits: Vec<(String, Lang, bool)> = Vec::new();
        for (from, to) in dirs {
            if let Some(hit) = self.eval_exact_direction(stem, &lower, from, to, options, app_class)
            {
                hits.push(hit);
            }
        }
        match hits.len() {
            0 => None,
            1 => {
                let (text, lang, _) = hits.pop().unwrap();
                Some((text, lang))
            }
            _ => {
                // Both Latin directions matched a valid word. Disambiguate only if
                // exactly one direction relied on a non-alphabetic punct-letter.
                let punct_hits: Vec<_> = hits.into_iter().filter(|h| h.2).collect();
                if punct_hits.len() == 1 {
                    let (text, lang, _) = punct_hits.into_iter().next().unwrap();
                    Some((text, lang))
                } else {
                    None
                }
            }
        }
    }

    fn try_layout_typo(
        &self,
        stem: &str,
        options: Options,
        active_slot: Option<usize>,
        prev_word: Option<&str>,
    ) -> Option<(String, Lang)> {
        if !options.typos || options.threshold > 0.95 {
            return None;
        }
        let lower = stem.to_lowercase();
        if self.user_exceptions.contains(&lower)
            || self.exceptions.contains(&lower)
            || self.is_lexicon_word_pair(&lower, options.primary, options.secondary)
        {
            return None;
        }
        let same_script = options.primary.is_cyrillic() == options.secondary.is_cyrillic();
        for (from, to) in
            candidate_directions(stem, options.primary, options.secondary, active_slot)
        {
            let Some(other) = layout::convert_word(stem, from, to) else {
                continue;
            };
            if other == stem || !layout::is_valid_case_shape(&other) {
                continue;
            }
            let converted = other.to_lowercase();
            let char_len = converted.chars().count();
            if char_len < 4.max(options.min_length) {
                continue;
            }
            if let Some(right) = spelling::known(&converted) {
                if self.is_target_known(right, to) {
                    if let Some(fixed) = case_like(&other, right) {
                        return Some((fixed, to));
                    }
                }
            }
            if let Some(right) = phrase_rules::fix_common_stem(&converted, to) {
                if let Some(fixed) = case_like(&other, &right) {
                    return Some((fixed, to));
                }
            }
            // Combined wrong-layout + weighted keyboard/phonetic typo recovery
            // (e.g. "ghtdtn" -> "привет", "ghbdn" -> "привет", "рудщ" -> "hello").
            let has_punct = layout::has_punct_letter(stem, from, to);
            if same_script && !has_punct {
                continue;
            }
            if !matches_target_script(&converted, to)
                || converted.contains('-')
                || converted.contains('\'')
            {
                continue;
            }
            let src = language::score(&lower, from);
            if !has_punct && char_len <= 4 && src.unseen_bg == 0 && src.combined > -5.5 {
                continue;
            }
            let seeds = &self.core_words[to.idx()];
            let pred_opts = spelling::PredictOpts {
                lang: to,
                use_ai: options.ai,
                lm_mode: options.engine_mode == EngineMode::Lm,
                use_online: options.use_online,
                prev_word,
                allow_short: true,
            };
            if let Some(proposed) =
                spelling::predict(&converted, seeds, pred_opts, |w| language::evidence(w, to))
            {
                if let Some(fixed) = case_like(&other, &proposed) {
                    return Some((fixed, to));
                }
            }
        }
        None
    }

    fn try_layout_oov(
        &self,
        stem: &str,
        options: Options,
        active_slot: Option<usize>,
        app_class: &str,
    ) -> Option<(String, Lang)> {
        if options.threshold >= 1.0 || stem.chars().any(|c| c.is_ascii_digit()) {
            return None;
        }
        let lower = stem.to_lowercase();
        if self.user_exceptions.contains(&lower)
            || self.exceptions.contains(&lower)
            || self.is_lexicon_word_pair(&lower, options.primary, options.secondary)
        {
            return None;
        }
        let same_script = options.primary.is_cyrillic() == options.secondary.is_cyrillic();
        let p_src = if options.ai {
            Some(neural::morph_probs(&lower))
        } else {
            None
        };
        let mut hits: Vec<(String, Lang)> = Vec::new();
        for (from, to) in
            candidate_directions(stem, options.primary, options.secondary, active_slot)
        {
            let has_punct_letter = layout::has_punct_letter(stem, from, to);
            if same_script && !has_punct_letter {
                // Between two Latin layouts, never OOV-guess pure ASCII/Latin words
                // (avoids mangling names, slang, or unlisted words).
                continue;
            }
            let Some(other) = layout::convert_word(stem, from, to) else {
                continue;
            };
            if other == stem || !layout::is_valid_case_shape(&other) {
                continue;
            }
            let converted = other.to_lowercase();
            let char_len = converted.chars().count();
            if char_len < 4.max(options.min_length) {
                continue;
            }
            if !matches_target_script(&converted, to)
                || converted.contains('\'')
                || !language::has_vowel(&converted, to)
                || language::has_impossible_pattern(&converted, to)
            {
                continue;
            }

            let tgt = language::score(&converted, to);
            if !tgt.valid_chars {
                continue;
            }
            let src = language::score(&lower, from);
            let p_tgt = if options.ai {
                Some(neural::morph_probs(&converted))
            } else {
                None
            };

            // If MorphMLP is confident the original word is already a valid neologism/ending
            // in the source language, do not OOV-mangle it.
            if let Some(ps) = p_src {
                if !has_punct_letter && ps[from.idx()] >= 0.78 && ps[5] <= 0.14 {
                    continue;
                }
            }

            let max_unseen_tg = if char_len >= 8 { 1 } else { 0 };
            let ngram_strict_ok = tgt.unseen_bg == 0
                && tgt.unseen_tg <= max_unseen_tg
                && tgt.avg_bg >= -4.6
                && tgt.avg_tg >= -5.5;

            let mut confidence = if ngram_strict_ok {
                if has_punct_letter {
                    if tgt.combined > -4.8 {
                        0.93 + ((tgt.combined + 4.8) * 0.02).clamp(0.0, 0.05)
                    } else {
                        0.0
                    }
                } else {
                    let src_looks_impossible = src.unseen_bg >= 1 || src.unseen_tg >= 2;
                    let margin = tgt.combined - src.combined;
                    if src_looks_impossible && src.combined <= -6.2 && margin >= 3.0 {
                        (0.90 + ((margin - 3.0) * 0.025).clamp(0.0, 0.08)).clamp(0.0, 0.98)
                    } else {
                        0.0
                    }
                }
            } else {
                0.0
            };

            // MorphMLP morphological neologism / inflected ending path:
            // catches borrowed-stem + productive ending words in wrong layout
            // (e.g. "pfdtgkjbkb" -> "задеплоили", "crhbyijnbnm" -> "скриншотить").
            if confidence == 0.0 && options.ai && char_len >= 5 {
                if let (Some(ps), Some(pt)) = (p_src, p_tgt) {
                    let morph_strong = pt[to.idx()] >= 0.80
                        && pt[5] <= 0.12
                        && ps[5] >= 0.62
                        && ps[from.idx()] <= 0.18
                        && tgt.unseen_bg <= 1
                        && tgt.avg_bg >= -5.5
                        && (has_punct_letter || src.unseen_bg >= 1 || src.unseen_tg >= 2);
                    if morph_strong {
                        confidence = (0.90
                            + ((pt[to.idx()] - 0.80) * 0.25 + (ps[5] - 0.62) * 0.10))
                            .clamp(0.90, 0.97);
                    }
                }
            }

            if confidence == 0.0 {
                continue;
            }

            if options.use_online {
                let feats = Self::build_decision_features(stem, &other, from, to, false, false);
                let ctx = neural::FeedbackCtx {
                    orig: stem,
                    repl: &other,
                    primary: options.primary,
                    secondary: options.secondary,
                    app_class,
                };
                confidence = neural::online_adjust(confidence, ctx, feats);
            }

            if options.threshold <= confidence {
                hits.push((other, to));
            }
        }
        if hits.len() == 1 {
            hits.pop()
        } else {
            None
        }
    }

    fn evaluate_token(
        &self,
        token: &str,
        options: Options,
        active_slot: Option<usize>,
        app_class: &str,
        prev_word: Option<&str>,
    ) -> Option<Correction> {
        let lower = token.to_lowercase();
        let fully_trimmed = token.trim_end_matches(TRAILING_PUNCT);
        // Check explicit user dictionary rules first so user overrides always win.
        let user_match = self
            .lookup_user_rule(&lower, options.use_user_dict)
            .map(|r| (token, r))
            .or_else(|| {
                (!fully_trimmed.is_empty() && fully_trimmed.len() < token.len()).then(|| {
                    let tl = fully_trimmed.to_lowercase();
                    self.lookup_user_rule(&tl, options.use_user_dict)
                        .map(|r| (fully_trimmed, r))
                })?
            });
        if let Some((matched, rule)) = user_match {
            return match rule {
                user_dict::UserRule::Keep => None,
                user_dict::UserRule::Replace(target) => {
                    let mut text = if target.chars().all(|c| !c.is_uppercase()) {
                        case_like(matched, &target).unwrap_or(target)
                    } else {
                        target
                    };
                    let src_cyr = matched.chars().any(layout::is_cyrillic_letter);
                    let dst_cyr = text.chars().any(layout::is_cyrillic_letter);
                    let dst_lat = text.chars().any(layout::is_latin_letter);
                    let target_lang = if dst_cyr && !src_cyr {
                        (options.primary == Lang::Ru || options.secondary == Lang::Ru)
                            .then_some(Lang::Ru)
                    } else if dst_lat && src_cyr {
                        if !options.primary.is_cyrillic() {
                            Some(options.primary)
                        } else if !options.secondary.is_cyrillic() {
                            Some(options.secondary)
                        } else {
                            None
                        }
                    } else {
                        None
                    };
                    let kind = if target_lang.is_some() { 1 } else { 2 };
                    text.push_str(&token[matched.len()..]);
                    Some(Correction {
                        text,
                        kind,
                        target_lang,
                    })
                }
            };
        }

        if keyboard_geo::looks_like_secret(token) {
            return None;
        }

        // Pre-guard: Caps/Shift slips ("ПРивет", "пРИВЕТ") and mixed-layout words
        // ("поlтвердите", "Cовместимость", "приvtn") must run before is_protected_token
        // rejects mixed scripts or internal uppercase letters.
        if options.mixed_caps
            && options.threshold < 1.0
            && !fully_trimmed.is_empty()
            && !token.contains("://")
            && !token.contains([
                '@', '/', '\\', '_', '=', '*', '#', '$', '%', '+', '|', '^', '&',
            ])
            && !fully_trimmed.chars().any(|c| c.is_ascii_digit())
        {
            let tl = fully_trimmed.to_lowercase();
            if !self.user_exceptions.contains(&tl) && !self.exceptions.contains(&tl) {
                if options.typos {
                    if let Some(mut fixed) = phrase_rules::fix_caps_slip(fully_trimmed, |w| {
                        self.is_lexicon_word_pair(w, options.primary, options.secondary)
                    }) {
                        fixed.push_str(&token[fully_trimmed.len()..]);
                        return Some(Correction {
                            text: fixed,
                            kind: 2,
                            target_lang: None,
                        });
                    }
                }
                if options.layout {
                    if let Some((mut fixed, target_lang)) = phrase_rules::fix_mixed_layout(
                        fully_trimmed,
                        options.primary,
                        options.secondary,
                        |w, lang| self.is_known_in_lang(w, lang),
                    ) {
                        fixed.push_str(&token[fully_trimmed.len()..]);
                        let kind = if target_lang.is_some() { 1 } else { 2 };
                        return Some(Correction {
                            text: fixed,
                            kind,
                            target_lang,
                        });
                    }
                }
            }
        }

        if is_protected_token(token, options.primary, options.secondary)
            || self.is_protected_domain_or_filename(token, options.primary, options.secondary)
        {
            return None;
        }

        // Careful single-word Russian grammar fixes ("хочем" -> "хотим", "ложить" -> "класть")
        // run before lexicon early-exit because colloquial forms can appear in large lexicons.
        if options.grammar
            && options.typos
            && options.threshold <= 0.95
            && (options.primary == Lang::Ru || options.secondary == Lang::Ru)
            && !fully_trimmed.is_empty()
            && fully_trimmed.chars().all(layout::is_cyrillic_letter)
            && layout::is_valid_case_shape(fully_trimmed)
        {
            let tl = fully_trimmed.to_lowercase();
            if !self.user_exceptions.contains(&tl) && !self.exceptions.contains(&tl) {
                if let Some(repl) = phrase_rules::fix_single_grammar(&tl, Lang::Ru) {
                    let mut fixed = phrase_rules::match_case(fully_trimmed, repl);
                    fixed.push_str(&token[fully_trimmed.len()..]);
                    return Some(Correction {
                        text: fixed,
                        kind: 2,
                        target_lang: None,
                    });
                }
            }
        }

        if self.exceptions.contains(&lower)
            || self.is_lexicon_word_pair(&lower, options.primary, options.secondary)
        {
            return None;
        }

        if !fully_trimmed.is_empty() && fully_trimmed.len() < token.len() {
            let trimmed_lower = fully_trimmed.to_lowercase();
            if self.exceptions.contains(&trimmed_lower)
                || self.is_lexicon_word_pair(&trimmed_lower, options.primary, options.secondary)
            {
                return None;
            }
        }

        if options.layout {
            // Phase 1: Exact dictionary layout match.
            let mut stem = token;
            for _ in 0..=6 {
                if stem.is_empty() {
                    break;
                }
                if let Some((mut converted, target_lang)) =
                    self.try_layout_exact(stem, options, active_slot, app_class)
                {
                    converted.push_str(&token[stem.len()..]);
                    return Some(Correction {
                        text: converted,
                        kind: 1,
                        target_lang: Some(target_lang),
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

            // Phase 2: Layout + known typo.
            if options.typos {
                let mut stem = token;
                for _ in 0..=6 {
                    if stem.is_empty() {
                        break;
                    }
                    if let Some((mut fixed, target_lang)) =
                        self.try_layout_typo(stem, options, active_slot, prev_word)
                    {
                        fixed.push_str(&token[stem.len()..]);
                        return Some(Correction {
                            text: fixed,
                            kind: 3,
                            target_lang: Some(target_lang),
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
                if let Some((mut converted, target_lang)) =
                    self.try_layout_oov(stem, options, active_slot, app_class)
                {
                    converted.push_str(&token[stem.len()..]);
                    return Some(Correction {
                        text: converted,
                        kind: 1,
                        target_lang: Some(target_lang),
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
            || self.is_lexicon_word_pair(&word_lower, options.primary, options.secondary)
        {
            return None;
        }

        if let Some(right) = spelling::known(&word_lower) {
            if options.threshold <= 0.98
                && (self.is_target_known(right, options.primary)
                    || self.is_target_known(right, options.secondary))
            {
                let mut fixed = case_like(word, right)?;
                fixed.push_str(&token[word.len()..]);
                return Some(Correction {
                    text: fixed,
                    kind: 2,
                    target_lang: None,
                });
            }
        }

        if word_len < 5 || options.threshold > 0.90 {
            return None;
        }
        let typo_langs: [Option<Lang>; 2] = if word.chars().all(layout::is_cyrillic_letter) {
            [
                (options.primary == Lang::Ru || options.secondary == Lang::Ru).then_some(Lang::Ru),
                None,
            ]
        } else if active_slot == Some(1) && !options.secondary.is_cyrillic() {
            [Some(options.secondary), None]
        } else if active_slot == Some(0) && !options.primary.is_cyrillic() {
            [Some(options.primary), None]
        } else {
            let first = (!options.primary.is_cyrillic()).then_some(options.primary);
            let second = (!options.secondary.is_cyrillic()).then_some(options.secondary);
            if first.is_some() {
                [first, second]
            } else {
                [second, None]
            }
        };
        for typo_lang in typo_langs.into_iter().flatten() {
            if !word_lower.chars().all(|c| typo_lang.is_lower_letter(c)) {
                continue;
            }
            if let Some(stem_fix) = phrase_rules::fix_common_stem(&word_lower, typo_lang) {
                let mut fixed = case_like(word, &stem_fix)?;
                fixed.push_str(&token[word.len()..]);
                return Some(Correction {
                    text: fixed,
                    kind: 2,
                    target_lang: None,
                });
            }
            let seeds = &self.core_words[typo_lang.idx()];
            let pred_opts = spelling::PredictOpts {
                lang: typo_lang,
                use_ai: options.ai,
                lm_mode: options.engine_mode == EngineMode::Lm,
                use_online: options.use_online,
                prev_word,
                allow_short: false,
            };
            if let Some(proposed) = spelling::predict(&word_lower, seeds, pred_opts, |w| {
                language::evidence(w, typo_lang)
            }) {
                if options.use_online {
                    let feats = Self::build_decision_features(
                        word, &proposed, typo_lang, typo_lang, true, true,
                    );
                    let ctx = neural::FeedbackCtx {
                        orig: word,
                        repl: &proposed,
                        primary: options.primary,
                        secondary: options.secondary,
                        app_class,
                    };
                    let conf = neural::online_adjust(0.93, ctx, feats);
                    if conf < options.threshold {
                        continue;
                    }
                }
                let mut fixed = case_like(word, &proposed)?;
                fixed.push_str(&token[word.len()..]);
                return Some(Correction {
                    text: fixed,
                    kind: 2,
                    target_lang: None,
                });
            }
            if options.spacing {
                if let Some(mut split) = phrase_rules::try_split_glued_word(
                    word,
                    typo_lang,
                    |w, l| self.is_core_word(w, l),
                    |w, l| self.is_known_in_lang(w, l),
                ) {
                    split.push_str(&token[word.len()..]);
                    return Some(Correction {
                        text: split,
                        kind: 2,
                        target_lang: None,
                    });
                }
            }
        }
        None
    }

    fn try_absorb_short_word(&self, prev: &str, from: Lang, to: Lang) -> Option<String> {
        let len = prev.chars().count();
        if !(1..=3).contains(&len) || is_protected_token(prev, from, to) {
            return None;
        }
        let prev_lower = prev.to_lowercase();
        if self.user_exceptions.contains(&prev_lower) {
            return None;
        }
        if len >= 3 && self.exceptions.contains(&prev_lower) {
            return None;
        }
        if self.is_core_word(&prev_lower, from) {
            return None;
        }
        if len >= 3 && self.is_lexicon_word_pair(&prev_lower, from, to) {
            return None;
        }
        let converted = layout::convert_word(prev, from, to)?;
        if converted == prev || !layout::is_valid_case_shape(&converted) {
            return None;
        }
        let conv_lower = converted.to_lowercase();
        if self.is_core_word(&conv_lower, to) {
            Some(converted)
        } else {
            None
        }
    }

    pub(crate) fn correct_word(&self, word: &str, options: Options) -> Option<String> {
        self.evaluate_token(word, options, None, "", None)
            .map(|c| c.text)
    }

    fn try_join_split_word(
        &self,
        prev_tok: &str,
        curr_clean: &str,
        options: Options,
    ) -> Option<String> {
        if curr_clean.chars().next().is_some_and(char::is_uppercase) {
            return None;
        }
        let p_len = prev_tok.chars().count();
        let c_len = curr_clean.chars().count();
        if p_len == 0 || c_len < 2 || p_len + c_len < 4 || p_len + c_len > 24 {
            return None;
        }
        let langs = [options.primary, options.secondary];
        for lang in langs {
            if !prev_tok.chars().all(|c| lang.is_letter(c))
                || !curr_clean.chars().all(|c| lang.is_letter(c))
            {
                continue;
            }
            let p_low = prev_tok.to_lowercase();
            let c_low = curr_clean.to_lowercase();
            let p_known = self.is_known_in_lang(&p_low, lang);
            let c_known = self.is_known_in_lang(&c_low, lang);
            if p_known && c_known {
                continue;
            }
            let joined = format!("{p_low}{c_low}");
            let joined_valid = self.is_core_word(&joined, lang)
                || (p_len + c_len >= 6 && self.is_known_in_lang(&joined, lang));
            if joined_valid {
                return Some(phrase_rules::match_case(prev_tok, &joined));
            }
        }
        None
    }

    pub fn correct_phrase(&self, phrase: &str, options: Options) -> Option<(usize, String, u32)> {
        self.correct_phrase_ai(phrase, options, None, "")
            .map(|(rb, text, kind, _)| (rb, text, kind))
    }

    pub fn correct_phrase_ex(
        &self,
        phrase: &str,
        options: Options,
        active_slot: Option<usize>,
    ) -> Option<(usize, String, u32, Option<Lang>)> {
        self.correct_phrase_ai(phrase, options, active_slot, "")
    }

    pub fn correct_phrase_ai(
        &self,
        phrase: &str,
        options: Options,
        active_slot: Option<usize>,
        app_class: &str,
    ) -> Option<(usize, String, u32, Option<Lang>)> {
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

        // Extract previous 1..2 tokens separated by a single space for context & phrase rules.
        let prev_info: Option<(usize, &str)> = (last_start_in_line > 0)
            .then(|| {
                let before = &line[..last_start_in_line];
                let trimmed = before.strip_suffix(' ')?;
                if trimmed.is_empty() || trimmed.ends_with(char::is_whitespace) {
                    return None;
                }
                let ps = trimmed
                    .rfind(char::is_whitespace)
                    .map_or(0, |i| i + trimmed[i..].chars().next().unwrap().len_utf8());
                (!in_spans(ps, &code_spans)).then_some((ps, &trimmed[ps..]))
            })
            .flatten();

        let prev2_info: Option<(usize, &str)> = prev_info.and_then(|(ps, _)| {
            (ps > 0).then(|| {
                let before = &line[..ps];
                let trimmed = before.strip_suffix(' ')?;
                if trimmed.is_empty() || trimmed.ends_with(char::is_whitespace) {
                    return None;
                }
                let p2s = trimmed
                    .rfind(char::is_whitespace)
                    .map_or(0, |i| i + trimmed[i..].chars().next().unwrap().len_utf8());
                (!in_spans(p2s, &code_spans)).then_some((p2s, &trimmed[p2s..]))
            })?
        });

        let prev_clean = prev_info.map(|(_, t)| t.trim_end_matches(TRAILING_PUNCT));
        let last_tok = &line[last_start_in_line..];

        if let Some(corr) =
            self.evaluate_token(last_tok, options, active_slot, app_class, prev_clean)
        {
            let mut span_start_in_line = last_start_in_line;
            let mut parts: Vec<(&str, String)> = Vec::new();

            if let Some(target_lang) = corr.target_lang {
                let source_lang = if target_lang == options.primary {
                    options.secondary
                } else {
                    options.primary
                };
                if corr.kind & 1 != 0 {
                    let mut cursor = span_start_in_line;
                    for _ in 0..3 {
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
                        let Some(prev_conv) =
                            self.try_absorb_short_word(prev_tok, source_lang, target_lang)
                        else {
                            break;
                        };
                        parts.push((spaces, prev_conv));
                        span_start_in_line = prev_start;
                        cursor = prev_start;
                    }
                }
            }

            if options.use_online {
                if let Some(pw) = prev_clean {
                    let cw = corr.text.trim_end_matches(TRAILING_PUNCT);
                    if !pw.is_empty()
                        && !cw.is_empty()
                        && !keyboard_geo::looks_like_secret(pw)
                        && !keyboard_geo::looks_like_secret(cw)
                    {
                        neural::observe_personal_pair(pw, cw);
                    }
                }
            }

            let replace_bytes = line.len() - span_start_in_line;
            if parts.is_empty() {
                return Some((replace_bytes, corr.text, corr.kind, corr.target_lang));
            }

            let mut combined = String::with_capacity(replace_bytes + 16);
            for (spaces, word) in parts.into_iter().rev() {
                combined.push_str(&word);
                combined.push_str(spaces);
            }
            combined.push_str(&corr.text);
            return Some((replace_bytes, combined, corr.kind, corr.target_lang));
        }

        // Multi-word phrase rules (spacing, hyphens, duplicates, careful grammar, Context-LM).
        let (prev_start, prev_tok) = prev_info?;
        let curr_clean = last_tok.trim_end_matches(TRAILING_PUNCT);
        let curr_suffix = &last_tok[curr_clean.len()..];
        if curr_clean.is_empty()
            || keyboard_geo::looks_like_secret(prev_tok)
            || keyboard_geo::looks_like_secret(last_tok)
        {
            return None;
        }
        let ru_active = options.primary == Lang::Ru || options.secondary == Lang::Ru;
        let prev_has_punct = prev_tok
            .chars()
            .next_back()
            .is_some_and(|c| TRAILING_PUNCT.contains(&c));

        if options.typos && options.threshold <= 0.95 && !prev_has_punct {
            if options.spacing {
                // 1. Accidental duplicate function word ("он он" -> "он").
                if phrase_rules::is_accidental_duplicate(prev_tok, curr_clean) {
                    let replace_bytes = line.len() - prev_start;
                    return Some((replace_bytes, format!("{prev_tok}{curr_suffix}"), 2, None));
                }
                // 2. Hyphenated particles/compounds ("кто то" -> "кто-то", "всё таки" -> "всё-таки").
                if let Some(hyph) = phrase_rules::fix_hyphen_pair(prev_tok, curr_clean) {
                    let replace_bytes = line.len() - prev_start;
                    return Some((replace_bytes, format!("{hyph}{curr_suffix}"), 2, None));
                }
                // 3. Accidental split inside one word ("пр ивет" -> "привет").
                if let Some(joined) = self.try_join_split_word(prev_tok, curr_clean, options) {
                    let replace_bytes = line.len() - prev_start;
                    return Some((replace_bytes, format!("{joined}{curr_suffix}"), 2, None));
                }
            }

            // 4. Careful two-word Russian grammar ("одеть куртку" -> "надеть куртку", "не разу" -> "ни разу").
            if options.grammar && ru_active {
                if let Some(fixed) = phrase_rules::fix_pair_grammar(prev_tok, curr_clean) {
                    let replace_bytes = line.len() - prev_start;
                    return Some((replace_bytes, format!("{fixed}{curr_suffix}"), 2, None));
                }
            }

            // 5. Contextual Word-LM mode: second-look retrospective repair + optional high-precision commas.
            if options.engine_mode == EngineMode::Lm && ru_active {
                let prev2_tok = prev2_info.map(|(_, t)| t);
                if let Some(fixed) = context_lm::second_look_repair(
                    prev2_tok,
                    prev_tok,
                    curr_clean,
                    Lang::Ru,
                    options.use_online,
                ) {
                    let replace_bytes = line.len() - prev_start;
                    return Some((replace_bytes, format!("{fixed}{curr_suffix}"), 2, None));
                }

                if options.commas {
                    let sentence_initial_prev = prev2_tok.is_none_or(|p2| {
                        p2.chars()
                            .next_back()
                            .is_some_and(|c| matches!(c, '.' | '!' | '?' | '…'))
                    });
                    if let Some((toks, fixed)) = context_lm::fix_context_comma(
                        prev2_tok,
                        prev_tok,
                        last_tok,
                        sentence_initial_prev,
                    ) {
                        let start = if toks == 3 {
                            prev2_info.map_or(prev_start, |(p2s, _)| p2s)
                        } else {
                            prev_start
                        };
                        let replace_bytes = line.len() - start;
                        return Some((replace_bytes, fixed, 2, None));
                    }
                }
            }
        }

        // Silently observe clean word pairs for private salted personal bigram habits.
        if options.use_online
            && !prev_has_punct
            && self.is_lexicon_word_pair(
                &prev_tok.to_lowercase(),
                options.primary,
                options.secondary,
            )
            && self.is_lexicon_word_pair(
                &curr_clean.to_lowercase(),
                options.primary,
                options.secondary,
            )
        {
            neural::observe_personal_pair(prev_tok, curr_clean);
        }

        None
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
                if let Some((replace_bytes, replacement, _kind, _target)) =
                    self.correct_phrase_ex(&out_line, self.options, None)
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
