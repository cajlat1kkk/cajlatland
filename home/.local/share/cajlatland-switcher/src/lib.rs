mod language;
pub mod layout;
mod lexicon;
use std::collections::{HashMap, HashSet};
use std::path::PathBuf;

#[derive(Clone, Copy)]
pub struct Options {
    pub layout: bool,
    pub typos: bool,
    pub threshold: f32,
    pub min_length: usize,
    pub latin: layout::LatinLayout,
}
impl Default for Options {
    fn default() -> Self {
        Self {
            layout: true,
            typos: true,
            threshold: 0.90,
            min_length: 3,
            latin: layout::LatinLayout::Us,
        }
    }
}
pub struct Engine {
    words: HashSet<String>,
    exceptions: HashSet<String>,
    snippets: HashMap<String, String>,
    profiles: [language::Profile; 2],
    options: Options,
}
fn vocabulary(raw: &str) -> HashSet<String> {
    raw.split_whitespace().map(str::to_lowercase).collect()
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
impl Engine {
    pub fn new(options: Options) -> Self {
        let mut words = vocabulary(include_str!("../dictionaries/ru.txt"));
        words.extend(vocabulary(include_str!("../dictionaries/en.txt")));
        Self {
            profiles: [
                language::Profile::train(include_str!("../dictionaries/en.txt")),
                language::Profile::train(include_str!("../dictionaries/ru.txt")),
            ],
            words,
            exceptions: vocabulary(include_str!("../dictionaries/exceptions.txt")),
            snippets: HashMap::new(),
            options,
        }
    }
    pub fn exclude(&mut self, word: &str) {
        let clean = word.trim().to_lowercase();
        if !clean.is_empty() {
            self.exceptions.insert(clean);
        }
    }
    pub fn add_snippet(&mut self, trigger: &str, expansion: &str) {
        let key = trigger.trim();
        if !key.is_empty() && !expansion.is_empty() {
            self.snippets.insert(key.to_string(), expansion.to_string());
        }
    }
    pub fn set_latin_layout(&mut self, latin: layout::LatinLayout) {
        self.options.latin = latin;
    }
    pub fn load_user_files(&mut self) {
        let base = std::env::var_os("XDG_CONFIG_HOME")
            .map(PathBuf::from)
            .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
            .map(|p| p.join("cajlatland-switcher"));
        let Some(dir) = base else { return };
        if let Ok(raw) = std::fs::read_to_string(dir.join("dictionary.txt")) {
            for word in raw.split_whitespace() {
                self.exclude(word);
            }
        }
        if let Ok(raw) = std::fs::read_to_string(dir.join("snippets.json")) {
            for (k, v) in parse_flat_json_map(&raw) {
                self.add_snippet(&k, &v);
            }
        }
    }
    fn candidate(&self, token: &str, contextual: bool, options: Options) -> Option<String> {
        let lower = token.to_lowercase();
        if self.words.contains(&lower) || self.exceptions.contains(&lower) {
            return None;
        }
        let n = token.chars().count();
        if n < options.min_length && !(contextual && n == 1) {
            return None;
        }
        if token.chars().filter(|c| c.is_alphabetic()).count() > 1
            && token
                .chars()
                .filter(|c| c.is_alphabetic())
                .all(char::is_uppercase)
        {
            return None;
        }
        if options.layout {
            let ru = token.chars().any(|c| c.is_ascii_alphabetic() || "²³^$ù¨£%ü+öä°´ñª".contains(c));
            if let Some(other) = layout::convert_with(token, ru, options.latin) {
                let converted = other.to_lowercase();
                let confidence = 0.93 + 0.05 * self.profiles[ru as usize].evidence(&converted)
                    - 0.02 * self.profiles[!ru as usize].evidence(&lower);
                if (self.words.contains(&converted)
                    || (n >= 4 && !lexicon::contains(&lower) && lexicon::contains(&converted)))
                    && options.threshold <= confidence
                {
                    return Some(other);
                }
                if options.typos
                    && n >= 4
                    && options.threshold <= confidence
                    && !lexicon::contains(&lower)
                {
                    if let Some(right) = spelling::known(&converted) {
                        return case_like(&other, right);
                    }
                }
            }
        }
        if !options.typos || n < 3 || !token.chars().all(char::is_alphabetic) {
            return None;
        }
        // Explicitly reviewed frequent errors are stronger evidence than an arbitrary nearby word.
        if let Some(right) = spelling::known(&lower) {
            if options.threshold <= 0.98 {
                return case_like(token, right);
            }
        }
        if lexicon::contains(&lower) || options.threshold > 0.90 {
            return None;
        }
        let profile = &self.profiles[(!token.is_ascii()) as usize];
        let proposed = spelling::predict(&lower, &self.words, |w| profile.evidence(w))?;
        case_like(token, &proposed)
    }
    fn change(&self, token: &str, contextual: bool, options: Options) -> Option<String> {
        let word = token.trim_end_matches(['!', '?', ':', ';', ',', '.', '…']);
        if let Some(expanded) = self.snippets.get(token) {
            return Some(expanded.clone());
        }
        if word.len() < token.len() {
            if let Some(expanded) = self.snippets.get(word) {
                return Some(format!("{expanded}{}", &token[word.len()..]));
            }
        }
        if token.contains("://")
            || token.contains(['@', '/', '\\', '_', '=', '*', '(', ')', '#', '$'])
            || token.chars().any(|c| c.is_ascii_digit())
        {
            return None;
        }
        // Prefer a complete known conversion (period and comma are letters on Russian keys).
        self.candidate(token, contextual, options).or_else(|| {
            if word.len() == token.len() {
                return None;
            }
            let mut out = self.candidate(word, contextual, options)?;
            out.push_str(&token[word.len()..]);
            Some(out)
        })
    }
    pub fn correct(&self, text: &str) -> String {
        let mut result = String::with_capacity(text.len());
        for line in text.split_inclusive('\n') {
            let first = line.split_whitespace().next().unwrap_or("");
            if matches!(
                first,
                "sudo"
                    | "systemctl"
                    | "git"
                    | "cargo"
                    | "curl"
                    | "bash"
                    | "ssh"
                    | "SELECT"
                    | "fn"
                    | "let"
                    | "def"
                    | "import"
            ) || line.contains('`')
            {
                result.push_str(line);
                continue;
            }
            let mut tokens = line.split_inclusive(char::is_whitespace).peekable();
            while let Some(chunk) = tokens.next() {
                let word = chunk.trim_end_matches(char::is_whitespace);
                // A single Z is Я only with corroboration from the following converted word.
                let context = matches!(word, "Z" | "z")
                    && tokens.peek().and_then(|next| {
                        let next = next.trim_end();
                        let value = layout::convert_with(next, true, self.options.latin)?;
                        Some(self.options.layout && self.words.contains(&value.to_lowercase()))
                    }) == Some(true);
                result.push_str(
                    self.change(word, context, self.options)
                        .as_deref()
                        .unwrap_or(word),
                );
                result.push_str(&chunk[word.len()..]);
            }
        }
        result
    }
}

fn parse_flat_json_map(raw: &str) -> Vec<(String, String)> {
    let mut out = Vec::new();
    let bytes = raw.as_bytes();
    let mut i = 0;
    let read_str = |idx: &mut usize| -> Option<String> {
        while *idx < bytes.len() && bytes[*idx].is_ascii_whitespace() {
            *idx += 1;
        }
        if *idx >= bytes.len() || bytes[*idx] != b'"' {
            return None;
        }
        *idx += 1;
        let mut buf = String::new();
        while *idx < bytes.len() {
            let b = bytes[*idx];
            if b == b'"' {
                *idx += 1;
                return Some(buf);
            }
            if b == b'\\' {
                *idx += 1;
                if *idx >= bytes.len() {
                    return None;
                }
                match bytes[*idx] {
                    b'"' => buf.push('"'),
                    b'\\' => buf.push('\\'),
                    b'n' => buf.push('\n'),
                    b't' => buf.push('\t'),
                    other => buf.push(other as char),
                }
                *idx += 1;
                continue;
            }
            let ch = raw[*idx..].chars().next()?;
            buf.push(ch);
            *idx += ch.len_utf8();
        }
        None
    };
    while i < bytes.len() {
        if bytes[i] == b'"' {
            if let Some(key) = read_str(&mut i) {
                while i < bytes.len() && (bytes[i].is_ascii_whitespace() || bytes[i] == b':') {
                    i += 1;
                }
                if let Some(val) = read_str(&mut i) {
                    out.push((key, val));
                    continue;
                }
            }
        }
        i += 1;
    }
    out
}

mod native;
mod spelling;
