use std::{
    env,
    fs::{self, File},
    io::{BufWriter, Write},
    path::{Path, PathBuf},
    thread,
};

mod neural_feat {
    include!("src/neural_feat.rs");
}

const BLOCK_SIZE: usize = 16;
// Archaic / abbreviation Hunspell entries that collide with top-50 everyday words
// in the opposite keyboard layout ("еру" <- "the", "ult" <- "где", "dbl" <- "вид").
const NOISE_WORDS: &[&[u8]] = &["еру".as_bytes(), b"ult", b"dbl", b"bp", b"pf"];
const RU_V: usize = 34; // 0 = boundary, 1..=32 = а..я, 33 = ё
const EN_V: usize = 27; // 0 = boundary, 1..=26 = a..z
const FR_V: usize = 42; // 0 = boundary, 1..=26 = a..z, 27..=41 = àâæçéèêëîïôœùûü
const DE_V: usize = 31; // 0 = boundary, 1..=26 = a..z, 27..=30 = äöüß
const ES_V: usize = 34; // 0 = boundary, 1..=26 = a..z, 27..=33 = áéíóúüñ
const CORE_WEIGHT: u64 = 40;
const UNSEEN_BG: i16 = -1500;
const UNSEEN_TG: i16 = -1400;
const MIN_SEEN: i16 = -1050;

#[derive(Clone, Copy, PartialEq, Eq)]
enum BuildLangId {
    Ru,
    En,
    Fr,
    De,
    Es,
}

impl BuildLangId {
    fn vocab_size(self) -> usize {
        match self {
            Self::Ru => RU_V,
            Self::En => EN_V,
            Self::Fr => FR_V,
            Self::De => DE_V,
            Self::Es => ES_V,
        }
    }

    fn char_idx(self, c: char) -> Option<usize> {
        match self {
            Self::Ru => {
                if ('а'..='я').contains(&c) {
                    Some((c as u32 - 'а' as u32 + 1) as usize)
                } else if c == 'ё' {
                    Some(33)
                } else {
                    None
                }
            }
            Self::En => {
                if c.is_ascii_lowercase() {
                    Some((c as u32 - 'a' as u32 + 1) as usize)
                } else {
                    None
                }
            }
            Self::Fr => {
                if c.is_ascii_lowercase() {
                    Some((c as u32 - 'a' as u32 + 1) as usize)
                } else {
                    match c {
                        'à' => Some(27),
                        'â' => Some(28),
                        'æ' => Some(29),
                        'ç' => Some(30),
                        'é' => Some(31),
                        'è' => Some(32),
                        'ê' => Some(33),
                        'ë' => Some(34),
                        'î' => Some(35),
                        'ï' => Some(36),
                        'ô' => Some(37),
                        'œ' => Some(38),
                        'ù' => Some(39),
                        'û' => Some(40),
                        'ü' => Some(41),
                        _ => None,
                    }
                }
            }
            Self::De => {
                if c.is_ascii_lowercase() {
                    Some((c as u32 - 'a' as u32 + 1) as usize)
                } else {
                    match c {
                        'ä' => Some(27),
                        'ö' => Some(28),
                        'ü' => Some(29),
                        'ß' => Some(30),
                        _ => None,
                    }
                }
            }
            Self::Es => {
                if c.is_ascii_lowercase() {
                    Some((c as u32 - 'a' as u32 + 1) as usize)
                } else {
                    match c {
                        'á' => Some(27),
                        'é' => Some(28),
                        'í' => Some(29),
                        'ó' => Some(30),
                        'ú' => Some(31),
                        'ü' => Some(32),
                        'ñ' => Some(33),
                        _ => None,
                    }
                }
            }
        }
    }

    fn allows_apostrophe(self) -> bool {
        matches!(self, Self::En | Self::Fr)
    }

    fn is_valid_word(self, w: &str) -> bool {
        match self {
            Self::Ru => is_valid_ru(w),
            Self::En => is_valid_en(w),
            Self::Fr | Self::De | Self::Es => {
                let mut count = 0usize;
                let mut first = '\0';
                let mut last = '\0';
                for c in w.chars() {
                    if count == 0 {
                        first = c;
                    }
                    last = c;
                    if c == '-'
                        || (c == '\'' && self.allows_apostrophe())
                        || self.char_idx(c).is_some()
                    {
                        count += 1;
                    } else {
                        return false;
                    }
                }
                if count < 2 {
                    return false;
                }
                if matches!(first, '-' | '\'') || matches!(last, '-' | '\'') {
                    return false;
                }
                true
            }
        }
    }

    fn is_valid_affix_add(self, add_str: &str) -> bool {
        if add_str.ends_with(['-', '\'']) {
            return false;
        }
        match self {
            Self::Ru => add_str
                .chars()
                .all(|ch| ('а'..='я').contains(&ch) || ch == 'ё' || ch == '-'),
            Self::En => add_str
                .chars()
                .all(|ch| ch.is_ascii_lowercase() || ch == '\'' || ch == '-'),
            Self::Fr | Self::De | Self::Es => add_str.chars().all(|ch| {
                self.char_idx(ch).is_some() || ch == '-' || (ch == '\'' && self.allows_apostrophe())
            }),
        }
    }
}

#[derive(Clone)]
enum CondToken {
    Any,
    Char(char),
    Class { negated: bool, chars: Vec<char> },
}

#[derive(Clone)]
enum Condition {
    Any,
    Literal(Vec<u8>),
    Tokens(Vec<CondToken>),
}

impl Condition {
    fn parse(raw: &str) -> Self {
        if raw == "." || raw.is_empty() {
            return Self::Any;
        }
        if !raw.contains(['[', ']', '.']) {
            return Self::Literal(raw.to_lowercase().into_bytes());
        }
        let mut tokens = Vec::new();
        let mut chars = raw.chars().peekable();
        while let Some(c) = chars.next() {
            match c {
                '.' => tokens.push(CondToken::Any),
                '[' => {
                    let negated = chars.peek() == Some(&'^');
                    if negated {
                        chars.next();
                    }
                    let mut set = Vec::new();
                    for ch in chars.by_ref() {
                        if ch == ']' {
                            break;
                        }
                        for lc in ch.to_lowercase() {
                            set.push(lc);
                        }
                    }
                    tokens.push(CondToken::Class {
                        negated,
                        chars: set,
                    });
                }
                other => {
                    for lc in other.to_lowercase() {
                        tokens.push(CondToken::Char(lc));
                    }
                }
            }
        }
        Self::Tokens(tokens)
    }

    #[inline]
    fn matches_suffix(&self, word: &str) -> bool {
        match self {
            Self::Any => true,
            Self::Literal(lit) => word.as_bytes().ends_with(lit),
            Self::Tokens(tokens) => {
                let mut rev = word.chars().rev();
                for tok in tokens.iter().rev() {
                    let Some(c) = rev.next() else {
                        return false;
                    };
                    if !token_matches(tok, c) {
                        return false;
                    }
                }
                true
            }
        }
    }

    #[inline]
    fn matches_prefix(&self, word: &str) -> bool {
        match self {
            Self::Any => true,
            Self::Literal(lit) => word.as_bytes().starts_with(lit),
            Self::Tokens(tokens) => {
                let mut it = word.chars();
                for tok in tokens {
                    let Some(c) = it.next() else {
                        return false;
                    };
                    if !token_matches(tok, c) {
                        return false;
                    }
                }
                true
            }
        }
    }
}

#[inline]
fn token_matches(tok: &CondToken, c: char) -> bool {
    match tok {
        CondToken::Any => true,
        CondToken::Char(expected) => c == *expected,
        CondToken::Class { negated, chars } => chars.contains(&c) != *negated,
    }
}

struct AffixRule {
    strip: Vec<u8>,
    add: Vec<u8>,
    add_has_yo: bool,
    add_valid: bool,
    cond: Condition,
}

struct PfxGroup {
    cross: bool,
    rules: Vec<AffixRule>,
}

/// Last-char hash (0..128) distinguishing UTF-8 2-byte endings (`C3/D0/D1 xx`)
/// as well as ASCII bytes (`0x00..0x7F`).
#[inline]
fn tail_bucket(bytes: &[u8]) -> usize {
    let n = bytes.len();
    let last = bytes[n - 1];
    if last < 0x80 {
        last as usize
    } else if n >= 2 {
        (((bytes[n - 2] & 1) << 6) | (last & 0x3F)) as usize
    } else {
        (last & 0x7F) as usize
    }
}

struct SfxGroup {
    cross: bool,
    by_tail: Vec<Vec<AffixRule>>,
    fallback: Vec<AffixRule>,
}

impl SfxGroup {
    fn new(cross: bool) -> Self {
        Self {
            cross,
            by_tail: (0..128).map(|_| Vec::new()).collect(),
            fallback: Vec::new(),
        }
    }

    fn push(&mut self, rule: AffixRule) {
        let key = if !rule.strip.is_empty() {
            Some(tail_bucket(&rule.strip))
        } else if let Condition::Literal(ref lit) = rule.cond {
            if !lit.is_empty() {
                Some(tail_bucket(lit))
            } else {
                None
            }
        } else {
            None
        };
        if let Some(k) = key {
            self.by_tail[k].push(rule);
        } else {
            self.fallback.push(rule);
        }
    }

    #[inline]
    fn apply_slice(
        rules: &[AffixRule],
        stem: &str,
        stem_has_yo: bool,
        out: &mut WordArena,
        is_ru: bool,
    ) {
        let stem_bytes = stem.as_bytes();
        let min_bytes = if is_ru { 4 } else { 2 };
        for rule in rules {
            if !rule.add_valid {
                continue;
            }
            if !rule.strip.is_empty() && !stem_bytes.ends_with(&rule.strip) {
                continue;
            }
            if !rule.cond.matches_suffix(stem) {
                continue;
            }
            let base = &stem_bytes[..stem_bytes.len() - rule.strip.len()];
            if base.len() + rule.add.len() < min_bytes {
                continue;
            }
            out.push_concat(base, &rule.add, is_ru && (stem_has_yo || rule.add_has_yo));
        }
    }

    fn apply(&self, stem: &str, stem_has_yo: bool, out: &mut WordArena, is_ru: bool) {
        let stem_bytes = stem.as_bytes();
        if stem_bytes.is_empty() {
            return;
        }
        let k = tail_bucket(stem_bytes);
        let bucket = &self.by_tail[k];
        if !bucket.is_empty() {
            Self::apply_slice(bucket, stem, stem_has_yo, out, is_ru);
        }
        if !self.fallback.is_empty() {
            Self::apply_slice(&self.fallback, stem, stem_has_yo, out, is_ru);
        }
    }
}

struct AffixTable {
    only_in_compound: Option<u8>,
    pfx: [Option<PfxGroup>; 128],
    sfx: [Option<SfxGroup>; 128],
}

impl AffixTable {
    fn parse(text: &str, lang: BuildLangId) -> Self {
        let is_ru = lang == BuildLangId::Ru;
        let mut only_in_compound = None;
        let mut pfx: [Option<PfxGroup>; 128] = std::array::from_fn(|_| None);
        let mut sfx: [Option<SfxGroup>; 128] = std::array::from_fn(|_| None);

        for line in text.lines() {
            let line = line.trim();
            if line.is_empty() || line.starts_with('#') {
                continue;
            }
            let mut parts = line.split_whitespace();
            let Some(kind) = parts.next() else { continue };
            match kind {
                "ONLYINCOMPOUND" => {
                    if let Some(b) = parts.next().and_then(|s| s.as_bytes().first().copied()) {
                        only_in_compound = Some(b);
                    }
                }
                "PFX" | "SFX" => {
                    let Some(flag_str) = parts.next() else {
                        continue;
                    };
                    if flag_str.len() != 1 {
                        continue;
                    }
                    let flag_b = flag_str.as_bytes()[0];
                    if flag_b >= 128 {
                        continue;
                    }
                    let fi = flag_b as usize;
                    let Some(a) = parts.next() else { continue };
                    let Some(b) = parts.next() else { continue };
                    let c = parts.next();
                    if c.is_none()
                        && (a == "Y" || a == "N")
                        && b.chars().all(|d| d.is_ascii_digit())
                    {
                        let cross = a == "Y";
                        if kind == "PFX" {
                            if pfx[fi].is_none() {
                                pfx[fi] = Some(PfxGroup {
                                    cross,
                                    rules: Vec::new(),
                                });
                            }
                        } else if sfx[fi].is_none() {
                            sfx[fi] = Some(SfxGroup::new(cross));
                        }
                    } else {
                        let strip = if a == "0" {
                            Vec::new()
                        } else {
                            a.to_lowercase().into_bytes()
                        };
                        let raw_add = b.split('/').next().unwrap_or("");
                        let add_str = if raw_add == "0" {
                            String::new()
                        } else {
                            raw_add.to_lowercase()
                        };
                        let add_has_yo = is_ru && add_str.contains('ё');
                        let add_valid = lang.is_valid_affix_add(&add_str);
                        let mut cond = Condition::parse(c.unwrap_or("."));
                        if let Condition::Literal(ref lit) = cond {
                            if lit == &strip {
                                cond = Condition::Any;
                            }
                        }
                        let rule = AffixRule {
                            strip,
                            add: add_str.into_bytes(),
                            add_has_yo,
                            add_valid,
                            cond,
                        };
                        if kind == "PFX" {
                            if let Some(group) = pfx[fi].as_mut() {
                                group.rules.push(rule);
                            }
                        } else if let Some(group) = sfx[fi].as_mut() {
                            group.push(rule);
                        }
                    }
                }
                _ => {}
            }
        }
        Self {
            only_in_compound,
            pfx,
            sfx,
        }
    }
}

/// Compact flat byte arena storing all words without per-word heap allocations.
struct WordArena {
    buf: Vec<u8>,
    spans: Vec<(u32, u16)>,
}

impl WordArena {
    fn with_capacity(bytes: usize, words: usize) -> Self {
        Self {
            buf: Vec::with_capacity(bytes),
            spans: Vec::with_capacity(words),
        }
    }

    #[inline]
    fn push_bytes(&mut self, bytes: &[u8]) {
        if bytes.is_empty() || bytes.len() > u16::MAX as usize {
            return;
        }
        let off = self.buf.len() as u32;
        self.buf.extend_from_slice(bytes);
        self.spans.push((off, bytes.len() as u16));
    }

    #[inline]
    fn push_concat(&mut self, a: &[u8], b: &[u8], maybe_yo: bool) {
        let len = a.len() + b.len();
        if len == 0 || len > u16::MAX as usize {
            return;
        }
        let off = self.buf.len() as u32;
        self.buf.extend_from_slice(a);
        self.buf.extend_from_slice(b);
        self.spans.push((off, len as u16));

        if maybe_yo {
            let start = off as usize;
            let end = start + len;
            let mut has_yo = false;
            let mut i = start;
            while i + 1 < end {
                if self.buf[i] == 0xD1 && self.buf[i + 1] == 0x91 {
                    has_yo = true;
                    break;
                }
                i += 1;
            }
            if has_yo {
                let alt_off = self.buf.len() as u32;
                self.buf.reserve(len);
                let mut j = start;
                while j < end {
                    if j + 1 < end && self.buf[j] == 0xD1 && self.buf[j + 1] == 0x91 {
                        self.buf.push(0xD0);
                        self.buf.push(0xB5);
                        j += 2;
                    } else {
                        let byte = self.buf[j];
                        self.buf.push(byte);
                        j += 1;
                    }
                }
                self.spans.push((alt_off, len as u16));
            }
        }
    }

    #[inline]
    fn slice(&self, span: (u32, u16)) -> &[u8] {
        let start = span.0 as usize;
        &self.buf[start..start + span.1 as usize]
    }

    fn sort_and_dedup(&self, lang: BuildLangId) -> Vec<(u32, u16)> {
        let buf = &self.buf;
        if !matches!(lang, BuildLangId::Ru | BuildLangId::En) {
            let mut sorted = self.spans.clone();
            sorted.sort_unstable_by(|&a, &b| {
                let sa = &buf[a.0 as usize..a.0 as usize + a.1 as usize];
                let sb = &buf[b.0 as usize..b.0 as usize + b.1 as usize];
                sa.cmp(sb)
            });
            let mut write = 0usize;
            let mut prev: &[u8] = b"";
            for read in 0..sorted.len() {
                let sp = sorted[read];
                let s = &buf[sp.0 as usize..sp.0 as usize + sp.1 as usize];
                if s != prev {
                    sorted[write] = sp;
                    write += 1;
                    prev = s;
                }
            }
            sorted.truncate(write);
            return sorted;
        }

        let is_ru = lang == BuildLangId::Ru;
        let num_buckets = if is_ru { 34 * 34 } else { 27 * 27 };
        let mut buckets: Vec<Vec<(u32, u16)>> = (0..num_buckets).map(|_| Vec::new()).collect();

        if is_ru {
            #[inline]
            fn ru_byte_rank(b0: u8, b1: u8) -> usize {
                if b0 == 0xD0 && (0xB0..=0xBF).contains(&b1) {
                    (b1 - 0xB0 + 1) as usize
                } else if b0 == 0xD1 && (0x80..=0x8F).contains(&b1) {
                    (b1 - 0x80 + 17) as usize
                } else if b0 == 0xD1 && b1 == 0x91 {
                    33
                } else {
                    0
                }
            }
            for &span in &self.spans {
                let s = &buf[span.0 as usize..span.0 as usize + span.1 as usize];
                let k0 = if s.len() >= 2 {
                    ru_byte_rank(s[0], s[1])
                } else {
                    0
                };
                let k1 = if s.len() >= 4 {
                    ru_byte_rank(s[2], s[3])
                } else {
                    0
                };
                buckets[k0 * 34 + k1].push(span);
            }
        } else {
            #[inline]
            fn en_byte_rank(b: u8) -> usize {
                if b.is_ascii_lowercase() {
                    (b - b'a' + 1) as usize
                } else {
                    0
                }
            }
            for &span in &self.spans {
                let s = &buf[span.0 as usize..span.0 as usize + span.1 as usize];
                let k0 = en_byte_rank(s[0]);
                let k1 = if s.len() >= 2 { en_byte_rank(s[1]) } else { 0 };
                buckets[k0 * 27 + k1].push(span);
            }
        }

        let threads = thread::available_parallelism()
            .map(|n| n.get())
            .unwrap_or(1)
            .min(8);
        let chunk_size = buckets.len().div_ceil(threads);

        thread::scope(|scope| {
            for chunk in buckets.chunks_mut(chunk_size) {
                scope.spawn(move || {
                    for bucket in chunk {
                        if bucket.len() <= 1 {
                            continue;
                        }
                        bucket.sort_unstable_by(|&a, &b| {
                            let sa = &buf[a.0 as usize..a.0 as usize + a.1 as usize];
                            let sb = &buf[b.0 as usize..b.0 as usize + b.1 as usize];
                            sa.cmp(sb)
                        });
                        let mut write = 0usize;
                        let mut prev: &[u8] = b"";
                        for read in 0..bucket.len() {
                            let sp = bucket[read];
                            let s = &buf[sp.0 as usize..sp.0 as usize + sp.1 as usize];
                            if s != prev {
                                bucket[write] = sp;
                                write += 1;
                                prev = s;
                            }
                        }
                        bucket.truncate(write);
                    }
                });
            }
        });

        let total: usize = buckets.iter().map(Vec::len).sum();
        let mut sorted = Vec::with_capacity(total);
        for bucket in buckets {
            sorted.extend_from_slice(&bucket);
        }
        sorted
    }
}

fn is_valid_ru(w: &str) -> bool {
    let bytes = w.as_bytes();
    if bytes.len() < 4 || bytes[0] == b'-' || bytes[bytes.len() - 1] == b'-' {
        return false;
    }
    let mut i = 0;
    let mut len = 0usize;
    while i < bytes.len() {
        let b0 = bytes[i];
        if b0 == b'-' {
            i += 1;
            len += 1;
        } else if i + 1 < bytes.len() {
            let b1 = bytes[i + 1];
            let ok = (b0 == 0xD0 && (0xB0..=0xBF).contains(&b1))
                || (b0 == 0xD1 && ((0x80..=0x8F).contains(&b1) || b1 == 0x91));
            if !ok {
                return false;
            }
            i += 2;
            len += 1;
        } else {
            return false;
        }
    }
    len >= 2
}

fn is_valid_en(w: &str) -> bool {
    let bytes = w.as_bytes();
    if bytes.len() < 2
        || matches!(bytes[0], b'-' | b'\'')
        || matches!(bytes[bytes.len() - 1], b'-' | b'\'')
    {
        return false;
    }
    bytes
        .iter()
        .all(|&b| b.is_ascii_lowercase() || b == b'\'' || b == b'-')
}

fn accept_dic_stem(stem: &str) -> bool {
    let mut chars = stem.chars();
    let Some(first) = chars.next() else {
        return false;
    };
    let mut total = 1usize;
    let mut alpha_count = usize::from(first.is_alphabetic());
    let mut upper_count = usize::from(first.is_uppercase());
    let mut internal_upper = false;
    for c in chars {
        if c.is_ascii_digit() {
            return false;
        }
        total += 1;
        if c.is_alphabetic() {
            alpha_count += 1;
            if c.is_uppercase() {
                upper_count += 1;
                internal_upper = true;
            }
        }
    }
    if total < 2 || alpha_count == 0 {
        return false;
    }
    if (alpha_count > 1 && upper_count == alpha_count) || internal_upper {
        return false;
    }
    if total == 2 && first.is_uppercase() {
        return false;
    }
    true
}

fn expand_hunspell_lines(
    lines: &[&str],
    aff: Option<&AffixTable>,
    lang: BuildLangId,
    out: &mut WordArena,
) {
    let is_ru = lang == BuildLangId::Ru;
    let mut prefixed: Vec<(String, bool)> = Vec::new();
    for &line in lines {
        let entry = line.split_whitespace().next().unwrap_or("");
        if entry.is_empty() {
            continue;
        }
        let (stem, flags) = match entry.split_once('/') {
            Some((s, f)) => (s, f),
            None => (entry, ""),
        };
        if let Some(aff) = aff {
            if let Some(oic) = aff.only_in_compound {
                if flags.as_bytes().contains(&oic) {
                    continue;
                }
            }
        }
        if !accept_dic_stem(stem) {
            continue;
        }
        let lower_owned;
        let lower: &str = if lang.is_valid_word(stem) {
            stem
        } else {
            lower_owned = stem.to_lowercase();
            if !lang.is_valid_word(&lower_owned) {
                continue;
            }
            &lower_owned
        };
        let stem_has_yo = is_ru && has_utf8_yo(lower.as_bytes());
        out.push_concat(lower.as_bytes(), b"", stem_has_yo);

        let Some(aff) = aff else { continue };
        if flags.is_empty() {
            continue;
        }

        prefixed.clear();
        for &fb in flags.as_bytes() {
            if fb >= 128 {
                continue;
            }
            if let Some(group) = aff.pfx[fb as usize].as_ref() {
                for rule in &group.rules {
                    if !rule.add_valid {
                        continue;
                    }
                    if !rule.strip.is_empty() && !lower.as_bytes().starts_with(&rule.strip) {
                        continue;
                    }
                    if !rule.cond.matches_prefix(lower) {
                        continue;
                    }
                    let rest = &lower.as_bytes()[rule.strip.len()..];
                    let has_yo = is_ru && (stem_has_yo || rule.add_has_yo);
                    out.push_concat(&rule.add, rest, has_yo);
                    if group.cross {
                        let mut word = String::with_capacity(rule.add.len() + rest.len());
                        word.push_str(std::str::from_utf8(&rule.add).unwrap());
                        word.push_str(std::str::from_utf8(rest).unwrap());
                        prefixed.push((word, has_yo));
                    }
                }
            }
        }

        for &fb in flags.as_bytes() {
            if fb >= 128 {
                continue;
            }
            if let Some(group) = aff.sfx[fb as usize].as_ref() {
                group.apply(lower, stem_has_yo, out, is_ru);
                if group.cross {
                    for &(ref pw, pyo) in &prefixed {
                        group.apply(pw, pyo, out, is_ru);
                    }
                }
            }
        }
    }
}

#[inline]
fn has_utf8_yo(bytes: &[u8]) -> bool {
    let mut i = 0;
    while i + 1 < bytes.len() {
        if bytes[i] == 0xD1 && bytes[i + 1] == 0x91 {
            return true;
        }
        i += 1;
    }
    false
}

fn accumulate_ngrams(lang: BuildLangId, bytes: &[u8], weight: u64, bg: &mut [u64], tg: &mut [u64]) {
    let Ok(text) = std::str::from_utf8(bytes) else {
        return;
    };
    let v = lang.vocab_size();
    let mut seq = [0usize; 64];
    for seg in text.split('-') {
        if seg.is_empty() {
            continue;
        }
        let mut n = 1usize;
        seq[0] = 0;
        let mut ok = true;
        for c in seg.chars() {
            let Some(id) = lang.char_idx(c) else {
                ok = false;
                break;
            };
            if n + 1 < seq.len() {
                seq[n] = id;
                n += 1;
            } else {
                ok = false;
                break;
            }
        }
        if !ok || n < 3 {
            continue;
        }
        seq[n] = 0;
        n += 1;
        for k in 0..n - 1 {
            bg[seq[k] * v + seq[k + 1]] += weight;
        }
        for k in 0..n - 2 {
            tg[(seq[k] * v + seq[k + 1]) * v + seq[k + 2]] += weight;
        }
    }
}

fn write_ngram_tables(out: &Path, prefix: &str, v: usize, bg: &[u64], tg: &[u64]) {
    let alpha = 0.05_f64;
    let mut bg_file = BufWriter::new(File::create(out.join(format!("{prefix}_bg"))).unwrap());
    for a in 0..v {
        let row = &bg[a * v..(a + 1) * v];
        let denom: u64 = row.iter().sum();
        for &cnt in row {
            let q = if cnt == 0 || denom == 0 {
                UNSEEN_BG
            } else {
                let p = (cnt as f64 + alpha) / (denom as f64 + alpha * v as f64);
                ((p.ln() * 100.0).round() as i32).clamp(MIN_SEEN as i32, 0) as i16
            };
            bg_file.write_all(&q.to_le_bytes()).unwrap();
        }
    }
    bg_file.flush().unwrap();

    let mut tg_file = BufWriter::new(File::create(out.join(format!("{prefix}_tg"))).unwrap());
    for a in 0..v {
        for b in 0..v {
            let base = (a * v + b) * v;
            let row = &tg[base..base + v];
            let denom: u64 = row.iter().sum();
            for &cnt in row {
                let q = if cnt == 0 || denom == 0 {
                    UNSEEN_TG
                } else {
                    let p = (cnt as f64 + alpha) / (denom as f64 + alpha * v as f64);
                    ((p.ln() * 100.0).round() as i32).clamp(MIN_SEEN as i32, 0) as i16
                };
                tg_file.write_all(&q.to_le_bytes()).unwrap();
            }
        }
    }
    tg_file.flush().unwrap();
}

struct LangBuild {
    arena: WordArena,
    sorted: Vec<(u32, u16)>,
    bg: Vec<u64>,
    tg: Vec<u64>,
}

fn find_hunspell_stem(dir: &Path, candidates: &[&str]) -> Option<String> {
    for &stem in candidates {
        if dir.join(format!("{stem}.dic")).is_file() {
            return Some(stem.to_string());
        }
    }
    None
}

fn build_lang(dir: &Path, candidates: &[&str], core_text: &str, lang: BuildLangId) -> LangBuild {
    let is_ru = lang == BuildLangId::Ru;
    let mut arena = match lang {
        BuildLangId::Ru => WordArena::with_capacity(42_000_000, 1_900_000),
        BuildLangId::En => WordArena::with_capacity(4_000_000, 350_000),
        _ => WordArena::with_capacity(512_000, 32_000),
    };

    let threads = thread::available_parallelism()
        .map(|n| n.get())
        .unwrap_or(1)
        .min(8);

    if let Some(stem) = find_hunspell_stem(dir, candidates) {
        let dic = dir.join(format!("{stem}.dic"));
        let aff_path = dir.join(format!("{stem}.aff"));
        if let Ok(dic_text) = fs::read_to_string(&dic) {
            let aff = fs::read_to_string(&aff_path)
                .ok()
                .map(|raw| AffixTable::parse(&raw, lang));
            let lines: Vec<&str> = dic_text.lines().skip(1).collect();
            if lines.len() > 20_000 && threads > 1 {
                let chunk_size = lines.len().div_ceil(threads);
                let aff_ref = aff.as_ref();
                let parts: Vec<WordArena> = thread::scope(|scope| {
                    let handles: Vec<_> = lines
                        .chunks(chunk_size)
                        .map(|chunk| {
                            scope.spawn(move || {
                                let mut local = WordArena::with_capacity(
                                    if is_ru { 7_000_000 } else { 1_000_000 },
                                    if is_ru { 300_000 } else { 60_000 },
                                );
                                expand_hunspell_lines(chunk, aff_ref, lang, &mut local);
                                local
                            })
                        })
                        .collect();
                    handles.into_iter().map(|h| h.join().unwrap()).collect()
                });
                for part in parts {
                    let base_off = arena.buf.len() as u32;
                    arena.buf.extend_from_slice(&part.buf);
                    arena.spans.reserve(part.spans.len());
                    for (off, len) in part.spans {
                        arena.spans.push((base_off + off, len));
                    }
                }
            } else {
                expand_hunspell_lines(&lines, aff.as_ref(), lang, &mut arena);
            }
        }
    }

    for w in core_text.split_whitespace() {
        let lower = w.to_lowercase();
        if lang.is_valid_word(&lower) {
            if is_ru {
                let has_yo = has_utf8_yo(lower.as_bytes());
                arena.push_concat(lower.as_bytes(), b"", has_yo);
            } else {
                arena.push_bytes(lower.as_bytes());
            }
        }
    }

    let sorted = arena.sort_and_dedup(lang);
    let v = lang.vocab_size();

    let (mut bg, mut tg) = if sorted.len() > 20_000 && threads > 1 {
        let chunk_size = sorted.len().div_ceil(threads);
        let partials: Vec<(Vec<u64>, Vec<u64>)> = thread::scope(|scope| {
            let handles: Vec<_> = sorted
                .chunks(chunk_size)
                .map(|chunk| {
                    let arena_ref = &arena;
                    scope.spawn(move || {
                        let mut lbg = vec![0u64; v * v];
                        let mut ltg = vec![0u64; v * v * v];
                        for &sp in chunk {
                            accumulate_ngrams(lang, arena_ref.slice(sp), 1, &mut lbg, &mut ltg);
                        }
                        (lbg, ltg)
                    })
                })
                .collect();
            handles.into_iter().map(|h| h.join().unwrap()).collect()
        });
        let mut bg = vec![0u64; v * v];
        let mut tg = vec![0u64; v * v * v];
        for (lbg, ltg) in partials {
            for (dst, src) in bg.iter_mut().zip(lbg.iter()) {
                *dst += *src;
            }
            for (dst, src) in tg.iter_mut().zip(ltg.iter()) {
                *dst += *src;
            }
        }
        (bg, tg)
    } else {
        let mut bg = vec![0u64; v * v];
        let mut tg = vec![0u64; v * v * v];
        for &sp in &sorted {
            accumulate_ngrams(lang, arena.slice(sp), 1, &mut bg, &mut tg);
        }
        (bg, tg)
    };

    for w in core_text.split_whitespace() {
        let lower = w.to_lowercase();
        accumulate_ngrams(lang, lower.as_bytes(), CORE_WEIGHT, &mut bg, &mut tg);
        if is_ru && lower.contains('ё') {
            let alt = lower.replace('ё', "е");
            accumulate_ngrams(lang, alt.as_bytes(), CORE_WEIGHT / 2, &mut bg, &mut tg);
        }
    }

    LangBuild {
        arena,
        sorted,
        bg,
        tg,
    }
}

fn write_lexicon(out: &Path, suffix: &str, built: &LangBuild) -> usize {
    let mut words_buf = Vec::with_capacity(built.sorted.len() * 6 + 16);
    let mut offsets_buf = Vec::with_capacity((built.sorted.len() / BLOCK_SIZE + 2) * 4);
    let mut prev: &[u8] = b"";
    let mut count = 0usize;

    for &sp in &built.sorted {
        let word = built.arena.slice(sp);
        if NOISE_WORDS.contains(&word) {
            continue;
        }
        debug_assert!(prev < word);
        let shared = if count.is_multiple_of(BLOCK_SIZE) {
            offsets_buf.extend_from_slice(&(words_buf.len() as u32).to_le_bytes());
            0
        } else {
            let limit = prev.len().min(word.len()).min(255);
            let mut n = 0;
            while n < limit && prev[n] == word[n] {
                n += 1;
            }
            words_buf.push(n as u8);
            n
        };
        words_buf.extend_from_slice(&word[shared..]);
        words_buf.push(0);
        prev = word;
        count += 1;
    }
    offsets_buf.extend_from_slice(&(words_buf.len() as u32).to_le_bytes());
    fs::write(out.join(format!("words_{suffix}")), &words_buf).unwrap();
    fs::write(out.join(format!("offsets_{suffix}")), &offsets_buf).unwrap();
    count
}

fn xorshift64(state: &mut u64) -> u64 {
    let mut x = *state;
    x ^= x >> 12;
    x ^= x << 25;
    x ^= x >> 27;
    *state = x;
    x.wrapping_mul(0x2545F4914F6CDD1D)
}

fn rand_f32(state: &mut u64) -> f32 {
    ((xorshift64(state) >> 40) as f32) / ((1u32 << 24) as f32)
}

fn build_wrong_layout(word: &str, mode: usize) -> Option<String> {
    // 0: ru->us, 1: us->ru, 2: de->us, 3: fr->us, 4: es->us
    const US: &[char] = &[
        '`', '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '=', 'q', 'w', 'e', 'r', 't',
        'y', 'u', 'i', 'o', 'p', '[', ']', 'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', ';', '\'',
        '\\', 'z', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.', '/',
    ];
    const RU: &[char] = &[
        'ё', '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '-', '=', 'й', 'ц', 'у', 'к', 'е',
        'н', 'г', 'ш', 'щ', 'з', 'х', 'ъ', 'ф', 'ы', 'в', 'а', 'п', 'р', 'о', 'л', 'д', 'ж', 'э',
        '\\', 'я', 'ч', 'с', 'м', 'и', 'т', 'ь', 'б', 'ю', '.',
    ];
    const DE: &[char] = &[
        '^', '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 'ß', '´', 'q', 'w', 'e', 'r', 't',
        'z', 'u', 'i', 'o', 'p', 'ü', '+', 'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'ö', 'ä',
        '#', 'y', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.', '-',
    ];
    const FR: &[char] = &[
        '²', '&', 'é', '"', '\'', '(', '-', 'è', '_', 'ç', 'à', ')', '=', 'a', 'z', 'e', 'r', 't',
        'y', 'u', 'i', 'o', 'p', '^', '$', 'q', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'm', 'ù',
        '*', 'w', 'x', 'c', 'v', 'b', 'n', ',', ';', ':', '!',
    ];
    const ES: &[char] = &[
        'º', '1', '2', '3', '4', '5', '6', '7', '8', '9', '0', '\'', '¡', 'q', 'w', 'e', 'r', 't',
        'y', 'u', 'i', 'o', 'p', '`', '+', 'a', 's', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'ñ', '´',
        'ç', 'z', 'x', 'c', 'v', 'b', 'n', 'm', ',', '.', '-',
    ];
    let (from, to) = match mode {
        0 => (RU, US),
        1 => (US, RU),
        2 => (DE, US),
        3 => (FR, US),
        _ => (ES, US),
    };
    let mut out = String::with_capacity(word.len());
    for c in word.chars() {
        let pos = from.iter().position(|&x| x == c)?;
        out.push(to[pos]);
    }
    (out != word).then_some(out)
}

struct MorphSample {
    active: Vec<(u16, f32)>,
    dense: [f32; neural_feat::MORPH_DENSE_DIM],
    label: u8,
}

fn push_sample(samples: &mut Vec<MorphSample>, word: &str, label: u8) {
    let mut active = [(0u16, 0.0f32); neural_feat::MORPH_MAX_ACTIVE];
    let mut dense = [0.0f32; neural_feat::MORPH_DENSE_DIM];
    let n = neural_feat::extract_morph_features(word, &mut active, &mut dense);
    if n == 0 {
        return;
    }
    samples.push(MorphSample {
        active: active[..n].to_vec(),
        dense,
        label,
    });
}

fn collect_lang_words(built: &LangBuild, core_text: &str, target: usize) -> Vec<String> {
    let mut out = Vec::with_capacity(target);
    for w in core_text.split_whitespace() {
        let lower = w.to_lowercase();
        let len = lower.chars().count();
        if (3..=24).contains(&len) {
            out.push(lower);
            if out.len() >= target / 2 {
                break;
            }
        }
    }
    let total = built.sorted.len();
    if total > 0 && out.len() < target {
        let need = target - out.len();
        let step = (total / need).max(1);
        let mut idx = 0usize;
        while out.len() < target && idx < total {
            if let Ok(s) = std::str::from_utf8(built.arena.slice(built.sorted[idx])) {
                let len = s.chars().count();
                if (3..=24).contains(&len) {
                    out.push(s.to_string());
                }
            }
            idx += step;
        }
    }
    // Upsample smaller bundled dictionaries gently so all 5 languages stay balanced.
    let base_len = out.len();
    if base_len > 0 {
        let mut i = 0usize;
        while out.len() < target {
            out.push(out[i % base_len].clone());
            i += 1;
        }
    }
    out
}

fn train_morph_mlp(
    out: &Path,
    en: &LangBuild,
    ru: &LangBuild,
    fr: &LangBuild,
    de: &LangBuild,
    es: &LangBuild,
    cores: [&str; 5],
) {
    use neural_feat::*;

    let per_lang = 6000usize;
    let en_w = collect_lang_words(en, cores[0], per_lang);
    let ru_w = collect_lang_words(ru, cores[1], per_lang);
    let fr_w = collect_lang_words(fr, cores[2], per_lang);
    let de_w = collect_lang_words(de, cores[3], per_lang);
    let es_w = collect_lang_words(es, cores[4], per_lang);

    let mut samples: Vec<MorphSample> = Vec::with_capacity(per_lang * 5 + 6500);
    for (label, list) in [
        (0u8, &en_w),
        (1u8, &ru_w),
        (2u8, &fr_w),
        (3u8, &de_w),
        (4u8, &es_w),
    ] {
        for w in list {
            push_sample(&mut samples, w, label);
        }
    }

    let mut rng: u64 = 0x5EED_CAFE_1234_5678;

    // Negative class 5: realistic wrong-layout strings across all 5 languages.
    let neg_sources: [(&[String], usize, usize); 5] = [
        (&ru_w, 0, 1800),
        (&en_w, 1, 1300),
        (&de_w, 2, 600),
        (&fr_w, 3, 600),
        (&es_w, 4, 600),
    ];
    for (words, mode, count) in neg_sources {
        let mut added = 0usize;
        let mut tries = 0usize;
        while added < count && tries < count * 5 && !words.is_empty() {
            tries += 1;
            let idx = (xorshift64(&mut rng) as usize) % words.len();
            let w = &words[idx];
            if w.chars().count() < 4 {
                continue;
            }
            if let Some(bad) = build_wrong_layout(w, mode) {
                push_sample(&mut samples, &bad, 5);
                added += 1;
            }
        }
    }

    // Scrambled/reversed words and random consonant-heavy gibberish (invalid endings/morphology).
    let ru_cons = [
        'б', 'в', 'г', 'д', 'ж', 'з', 'к', 'л', 'м', 'н', 'п', 'р', 'с', 'т', 'ф', 'х', 'ц', 'ч',
        'ш', 'щ', 'ъ', 'ь',
    ];
    let lat_cons = [
        'b', 'c', 'd', 'f', 'g', 'h', 'j', 'k', 'l', 'm', 'n', 'p', 'q', 'r', 's', 't', 'v', 'w',
        'x', 'z',
    ];
    for i in 0..800 {
        let src = if i % 2 == 0 { &ru_w } else { &en_w };
        if !src.is_empty() {
            let w = &src[(xorshift64(&mut rng) as usize) % src.len()];
            let mut cs: Vec<char> = w.chars().collect();
            if cs.len() >= 5 {
                cs.reverse();
                let n = cs.len();
                cs.swap(1, n - 1);
                let rev: String = cs.into_iter().collect();
                if &rev != w {
                    push_sample(&mut samples, &rev, 5);
                }
            }
        }
    }
    for i in 0..700 {
        let len = 4 + (xorshift64(&mut rng) as usize % 6);
        let mut s = String::with_capacity(len * 2);
        let alpha = if i % 2 == 0 {
            &ru_cons[..]
        } else {
            &lat_cons[..]
        };
        for _ in 0..len {
            s.push(alpha[(xorshift64(&mut rng) as usize) % alpha.len()]);
        }
        push_sample(&mut samples, &s, 5);
    }

    // Initialize weights (Xavier/He scaling).
    let mut emb = vec![0.0f32; MORPH_BUCKETS * MORPH_EMB_DIM];
    for v in &mut emb {
        *v = (rand_f32(&mut rng) * 2.0 - 1.0) * 0.12;
    }
    let mut w1 = [0.0f32; MORPH_HIDDEN * MORPH_IN_DIM];
    let s1 = (2.0f32 / MORPH_IN_DIM as f32).sqrt();
    for v in &mut w1 {
        *v = (rand_f32(&mut rng) * 2.0 - 1.0) * s1;
    }
    let mut b1 = [0.0f32; MORPH_HIDDEN];
    let mut w2 = [0.0f32; MORPH_OUT * MORPH_HIDDEN];
    let s2 = (2.0f32 / MORPH_HIDDEN as f32).sqrt();
    for v in &mut w2 {
        *v = (rand_f32(&mut rng) * 2.0 - 1.0) * s2;
    }
    let mut b2 = [0.0f32; MORPH_OUT];

    let mut order: Vec<usize> = (0..samples.len()).collect();
    let epochs = 5usize;
    let total_steps = epochs * order.len();
    let mut step = 0usize;

    for _epoch in 0..epochs {
        // Fisher-Yates shuffle.
        for i in (1..order.len()).rev() {
            let j = (xorshift64(&mut rng) as usize) % (i + 1);
            order.swap(i, j);
        }

        for &idx in &order {
            let progress = step as f32 / total_steps as f32;
            let lr = 0.055 * (1.0 - 0.82 * progress);
            step += 1;

            let sample = &samples[idx];
            let mut input = [0.0f32; MORPH_IN_DIM];
            let mut w_sum = 0.0f32;
            for &(bucket, wt) in &sample.active {
                let base = bucket as usize * MORPH_EMB_DIM;
                for d in 0..MORPH_EMB_DIM {
                    input[d] += emb[base + d] * wt;
                }
                w_sum += wt;
            }
            let inv_w = if w_sum > 0.0 { 1.0 / w_sum } else { 1.0 };
            for x in input.iter_mut().take(MORPH_EMB_DIM) {
                *x *= inv_w;
            }
            input[MORPH_EMB_DIM..MORPH_IN_DIM].copy_from_slice(&sample.dense);

            // Hidden layer with SiLU activation: h = z * sigmoid(z).
            let mut z1 = [0.0f32; MORPH_HIDDEN];
            let mut sig1 = [0.0f32; MORPH_HIDDEN];
            let mut h1 = [0.0f32; MORPH_HIDDEN];
            for j in 0..MORPH_HIDDEN {
                let row = j * MORPH_IN_DIM;
                let mut acc = b1[j];
                for i in 0..MORPH_IN_DIM {
                    acc += w1[row + i] * input[i];
                }
                z1[j] = acc;
                let s = 1.0 / (1.0 + (-acc.clamp(-12.0, 12.0)).exp());
                sig1[j] = s;
                h1[j] = acc * s;
            }

            // Output logits + softmax.
            let mut logits = [0.0f32; MORPH_OUT];
            let mut max_l = f32::NEG_INFINITY;
            for o in 0..MORPH_OUT {
                let row = o * MORPH_HIDDEN;
                let mut acc = b2[o];
                for j in 0..MORPH_HIDDEN {
                    acc += w2[row + j] * h1[j];
                }
                logits[o] = acc;
                if acc > max_l {
                    max_l = acc;
                }
            }
            let mut probs = [0.0f32; MORPH_OUT];
            let mut sum_exp = 0.0f32;
            for o in 0..MORPH_OUT {
                let e = (logits[o] - max_l).exp();
                probs[o] = e;
                sum_exp += e;
            }
            let inv_exp = 1.0 / sum_exp;
            for p in &mut probs {
                *p *= inv_exp;
            }

            // Cross-entropy gradient at output.
            let mut d_out = probs;
            d_out[sample.label as usize] -= 1.0;

            let mut d_h1 = [0.0f32; MORPH_HIDDEN];
            for o in 0..MORPH_OUT {
                let go = d_out[o];
                let row = o * MORPH_HIDDEN;
                b2[o] -= lr * go;
                for j in 0..MORPH_HIDDEN {
                    let w_old = w2[row + j];
                    d_h1[j] += w_old * go;
                    w2[row + j] = w_old * (1.0 - lr * 1e-4) - lr * go * h1[j];
                }
            }

            // Backprop through SiLU + W1.
            let mut d_in = [0.0f32; MORPH_EMB_DIM];
            for j in 0..MORPH_HIDDEN {
                let s = sig1[j];
                let dsilu = s * (1.0 + z1[j] * (1.0 - s));
                let gz = d_h1[j] * dsilu;
                let row = j * MORPH_IN_DIM;
                b1[j] -= lr * gz;
                for i in 0..MORPH_EMB_DIM {
                    let w_old = w1[row + i];
                    d_in[i] += w_old * gz;
                    w1[row + i] = w_old * (1.0 - lr * 1e-4) - lr * gz * input[i];
                }
                for i in MORPH_EMB_DIM..MORPH_IN_DIM {
                    let w_old = w1[row + i];
                    w1[row + i] = w_old * (1.0 - lr * 1e-4) - lr * gz * input[i];
                }
            }

            // Update sparse affix/ending embeddings.
            let emb_lr = lr * 1.4 * inv_w;
            for &(bucket, wt) in &sample.active {
                let base = bucket as usize * MORPH_EMB_DIM;
                let step_w = emb_lr * wt;
                for d in 0..MORPH_EMB_DIM {
                    emb[base + d] -= step_w * d_in[d];
                }
            }
        }
    }

    // Quantize embeddings to i8 for ultra-compact <70 KB binary model.
    let mut max_abs = 1e-4f32;
    for &v in &emb {
        let a = v.abs();
        if a > max_abs {
            max_abs = a;
        }
    }
    let scale = max_abs / 127.0;
    let inv_scale = 1.0 / scale;

    let mut file = BufWriter::new(File::create(out.join("morph_mlp.bin")).unwrap());
    file.write_all(b"CMML").unwrap();
    file.write_all(&1u32.to_le_bytes()).unwrap();
    file.write_all(&scale.to_le_bytes()).unwrap();
    for &v in &emb {
        let q = (v * inv_scale).round().clamp(-127.0, 127.0) as i8;
        file.write_all(&[q as u8]).unwrap();
    }
    for &v in &w1 {
        file.write_all(&v.to_le_bytes()).unwrap();
    }
    for &v in &b1 {
        file.write_all(&v.to_le_bytes()).unwrap();
    }
    for &v in &w2 {
        file.write_all(&v.to_le_bytes()).unwrap();
    }
    for &v in &b2 {
        file.write_all(&v.to_le_bytes()).unwrap();
    }
    file.flush().unwrap();
}

fn main() {
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    println!("cargo:rerun-if-env-changed=CAJLATLAND_DICT_DIR");
    println!("cargo:rerun-if-changed=src/neural_feat.rs");
    for f in [
        "dictionaries/ru.txt",
        "dictionaries/en.txt",
        "dictionaries/fr.txt",
        "dictionaries/de.txt",
        "dictionaries/es.txt",
    ] {
        println!("cargo:rerun-if-changed={f}");
    }

    let system = PathBuf::from("/usr/share/hunspell");
    let local = env::var_os("HOME")
        .map(PathBuf::from)
        .unwrap_or_default()
        .join(".local/share/cajlatland-switcher/dicts");
    let dir = env::var_os("CAJLATLAND_DICT_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            if system.join("ru_RU.dic").is_file() {
                system
            } else {
                local
            }
        });

    for (lang, key) in [("ru_RU", "CS_DICT_RU"), ("en_US", "CS_DICT_EN")] {
        let dic = dir.join(format!("{lang}.dic"));
        let aff = dir.join(format!("{lang}.aff"));
        println!("cargo:rerun-if-changed={}", dic.display());
        println!("cargo:rerun-if-changed={}", aff.display());
        println!("cargo:rustc-env={key}={}", dic.display());
    }
    for stem in ["fr_FR", "fr", "de_DE", "de_DE_frami", "es_ES", "es_ANY"] {
        println!(
            "cargo:rerun-if-changed={}",
            dir.join(format!("{stem}.dic")).display()
        );
        println!(
            "cargo:rerun-if-changed={}",
            dir.join(format!("{stem}.aff")).display()
        );
    }

    let core_ru = fs::read_to_string("dictionaries/ru.txt").unwrap_or_default();
    let core_en = fs::read_to_string("dictionaries/en.txt").unwrap_or_default();
    let core_fr = fs::read_to_string("dictionaries/fr.txt").unwrap_or_default();
    let core_de = fs::read_to_string("dictionaries/de.txt").unwrap_or_default();
    let core_es = fs::read_to_string("dictionaries/es.txt").unwrap_or_default();

    let (ru, en, fr, de, es) = thread::scope(|scope| {
        let h_ru = scope.spawn(|| build_lang(&dir, &["ru_RU"], &core_ru, BuildLangId::Ru));
        let h_en = scope.spawn(|| build_lang(&dir, &["en_US"], &core_en, BuildLangId::En));
        let h_fr = scope.spawn(|| {
            build_lang(
                &dir,
                &["fr_FR", "fr", "fr-moderne", "fr-classique"],
                &core_fr,
                BuildLangId::Fr,
            )
        });
        let h_de = scope.spawn(|| {
            build_lang(
                &dir,
                &["de_DE", "de_DE_frami", "de"],
                &core_de,
                BuildLangId::De,
            )
        });
        let h_es =
            scope.spawn(|| build_lang(&dir, &["es_ES", "es_ANY", "es"], &core_es, BuildLangId::Es));
        (
            h_ru.join().unwrap(),
            h_en.join().unwrap(),
            h_fr.join().unwrap(),
            h_de.join().unwrap(),
            h_es.join().unwrap(),
        )
    });

    write_ngram_tables(&out, "ru", RU_V, &ru.bg, &ru.tg);
    write_ngram_tables(&out, "en", EN_V, &en.bg, &en.tg);
    write_ngram_tables(&out, "fr", FR_V, &fr.bg, &fr.tg);
    write_ngram_tables(&out, "de", DE_V, &de.bg, &de.tg);
    write_ngram_tables(&out, "es", ES_V, &es.bg, &es.tg);

    let mut total = 0usize;
    total += write_lexicon(&out, "en", &en);
    total += write_lexicon(&out, "ru", &ru);
    total += write_lexicon(&out, "fr", &fr);
    total += write_lexicon(&out, "de", &de);
    total += write_lexicon(&out, "es", &es);
    println!("cargo:rustc-env=CS_LEXICON_WORDS={total}");

    train_morph_mlp(
        &out,
        &en,
        &ru,
        &fr,
        &de,
        &es,
        [&core_en, &core_ru, &core_fr, &core_de, &core_es],
    );
}
