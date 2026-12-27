use std::{
    env,
    fs::{self, File},
    io::{BufWriter, Write},
    path::{Path, PathBuf},
    thread,
};

const BLOCK_SIZE: usize = 16;
// Archaic / abbreviation Hunspell entries that collide with top-50 everyday words
// in the opposite keyboard layout ("еру" <- "the", "ult" <- "где", "dbl" <- "вид").
const NOISE_WORDS: &[&[u8]] = &["еру".as_bytes(), b"ult", b"dbl"];
const RU_V: usize = 34; // 0 = boundary, 1..=32 = а..я, 33 = ё
const EN_V: usize = 27; // 0 = boundary, 1..=26 = a..z
const CORE_WEIGHT: u64 = 40;
const UNSEEN_BG: i16 = -1500;
const UNSEEN_TG: i16 = -1400;
const MIN_SEEN: i16 = -1050;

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

/// Last-char hash (0..128) distinguishing Cyrillic 2-byte endings (`D0 xx` vs `D1 xx`)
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
    fn parse(text: &str, is_ru: bool) -> Self {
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
                        let add_valid = if is_ru {
                            add_str
                                .chars()
                                .all(|ch| ('а'..='я').contains(&ch) || ch == 'ё' || ch == '-')
                                && !add_str.ends_with('-')
                        } else {
                            add_str
                                .chars()
                                .all(|ch| ch.is_ascii_lowercase() || ch == '\'' || ch == '-')
                                && !add_str.ends_with(['-', '\''])
                        };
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

    /// Parallel radix-bucketed sort + dedup preserving exact lexicographical byte order.
    fn sort_and_dedup(&self, is_ru: bool) -> Vec<(u32, u16)> {
        let num_buckets = if is_ru { 34 * 34 } else { 27 * 27 };
        let mut buckets: Vec<Vec<(u32, u16)>> = (0..num_buckets).map(|_| Vec::new()).collect();
        let buf = &self.buf;

        if is_ru {
            #[inline]
            fn ru_byte_rank(b0: u8, b1: u8) -> usize {
                // Preserves exact UTF-8 byte order:
                // '-' (0x2D) = 0, D0 B0..BF = 1..=16, D1 80..8F = 17..=32, D1 91 = 33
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
                // Preserves exact ASCII byte order: '\'' (0x27) / '-' (0x2D) = 0, 'a'..='z' = 1..=26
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
    // Fast path for all-lowercase ASCII or all-lowercase Cyrillic stems (95%+ of dic).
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
    is_ru: bool,
    out: &mut WordArena,
) {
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
        let lower: &str = if is_ru && is_valid_ru(stem) || !is_ru && is_valid_en(stem) {
            stem
        } else {
            lower_owned = stem.to_lowercase();
            let ok = if is_ru {
                is_valid_ru(&lower_owned)
            } else {
                is_valid_en(&lower_owned)
            };
            if !ok {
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

fn accumulate_ru_ngrams(bytes: &[u8], weight: u64, bg: &mut [u64], tg: &mut [u64]) {
    let mut seq = [0usize; 64];
    let mut i = 0usize;
    while i < bytes.len() {
        let mut n = 1usize;
        seq[0] = 0;
        let mut ok = true;
        while i < bytes.len() && bytes[i] != b'-' {
            let b0 = bytes[i];
            if i + 1 < bytes.len() {
                let b1 = bytes[i + 1];
                let id = if b0 == 0xD0 && (0xB0..=0xBF).contains(&b1) {
                    (b1 - 0xB0 + 1) as usize
                } else if b0 == 0xD1 && (0x80..=0x8F).contains(&b1) {
                    (b1 - 0x80 + 17) as usize
                } else if b0 == 0xD1 && b1 == 0x91 {
                    33
                } else {
                    ok = false;
                    i += 1;
                    continue;
                };
                if n + 1 < seq.len() {
                    seq[n] = id;
                    n += 1;
                } else {
                    ok = false;
                }
                i += 2;
            } else {
                ok = false;
                break;
            }
        }
        if i < bytes.len() && bytes[i] == b'-' {
            i += 1;
        }
        if !ok || n < 3 {
            continue;
        }
        seq[n] = 0;
        n += 1;
        for k in 0..n - 1 {
            bg[seq[k] * RU_V + seq[k + 1]] += weight;
        }
        for k in 0..n - 2 {
            tg[(seq[k] * RU_V + seq[k + 1]) * RU_V + seq[k + 2]] += weight;
        }
    }
}

fn accumulate_en_ngrams(bytes: &[u8], weight: u64, bg: &mut [u64], tg: &mut [u64]) {
    let mut seq = [0usize; 64];
    let mut i = 0usize;
    while i < bytes.len() {
        let mut n = 1usize;
        seq[0] = 0;
        let mut ok = true;
        while i < bytes.len() && bytes[i] != b'-' {
            let b = bytes[i];
            i += 1;
            if b.is_ascii_lowercase() {
                if n + 1 < seq.len() {
                    seq[n] = (b - b'a' + 1) as usize;
                    n += 1;
                } else {
                    ok = false;
                }
            } else {
                ok = false;
            }
        }
        if i < bytes.len() && bytes[i] == b'-' {
            i += 1;
        }
        if !ok || n < 3 {
            continue;
        }
        seq[n] = 0;
        n += 1;
        for k in 0..n - 1 {
            bg[seq[k] * EN_V + seq[k + 1]] += weight;
        }
        for k in 0..n - 2 {
            tg[(seq[k] * EN_V + seq[k + 1]) * EN_V + seq[k + 2]] += weight;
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

fn build_lang(dir: &Path, lang: &str, core_text: &str, is_ru: bool) -> LangBuild {
    let dic = dir.join(format!("{lang}.dic"));
    let aff_path = dir.join(format!("{lang}.aff"));
    let mut arena = if is_ru {
        WordArena::with_capacity(42_000_000, 1_900_000)
    } else {
        WordArena::with_capacity(4_000_000, 350_000)
    };

    let threads = thread::available_parallelism()
        .map(|n| n.get())
        .unwrap_or(1)
        .min(8);

    if let Ok(dic_text) = fs::read_to_string(&dic) {
        let aff = fs::read_to_string(&aff_path)
            .ok()
            .map(|raw| AffixTable::parse(&raw, is_ru));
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
                            expand_hunspell_lines(chunk, aff_ref, is_ru, &mut local);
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
            expand_hunspell_lines(&lines, aff.as_ref(), is_ru, &mut arena);
        }
    }

    for w in core_text.split_whitespace() {
        let lower = w.to_lowercase();
        if is_ru {
            if is_valid_ru(&lower) {
                let has_yo = has_utf8_yo(lower.as_bytes());
                arena.push_concat(lower.as_bytes(), b"", has_yo);
            }
        } else if is_valid_en(&lower) {
            arena.push_bytes(lower.as_bytes());
        }
    }

    let sorted = arena.sort_and_dedup(is_ru);
    let v = if is_ru { RU_V } else { EN_V };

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
                        if is_ru {
                            for &sp in chunk {
                                accumulate_ru_ngrams(arena_ref.slice(sp), 1, &mut lbg, &mut ltg);
                            }
                        } else {
                            for &sp in chunk {
                                accumulate_en_ngrams(arena_ref.slice(sp), 1, &mut lbg, &mut ltg);
                            }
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
            if is_ru {
                accumulate_ru_ngrams(arena.slice(sp), 1, &mut bg, &mut tg);
            } else {
                accumulate_en_ngrams(arena.slice(sp), 1, &mut bg, &mut tg);
            }
        }
        (bg, tg)
    };

    for w in core_text.split_whitespace() {
        let lower = w.to_lowercase();
        if is_ru {
            accumulate_ru_ngrams(lower.as_bytes(), CORE_WEIGHT, &mut bg, &mut tg);
            if lower.contains('ё') {
                let alt = lower.replace('ё', "е");
                accumulate_ru_ngrams(alt.as_bytes(), CORE_WEIGHT / 2, &mut bg, &mut tg);
            }
        } else {
            accumulate_en_ngrams(lower.as_bytes(), CORE_WEIGHT, &mut bg, &mut tg);
        }
    }

    LangBuild {
        arena,
        sorted,
        bg,
        tg,
    }
}

fn main() {
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    println!("cargo:rerun-if-env-changed=CAJLATLAND_DICT_DIR");
    println!("cargo:rerun-if-changed=dictionaries/ru.txt");
    println!("cargo:rerun-if-changed=dictionaries/en.txt");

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

    let core_ru = fs::read_to_string("dictionaries/ru.txt").unwrap_or_default();
    let core_en = fs::read_to_string("dictionaries/en.txt").unwrap_or_default();

    let (ru, en) = thread::scope(|scope| {
        let h_ru = scope.spawn(|| build_lang(&dir, "ru_RU", &core_ru, true));
        let h_en = scope.spawn(|| build_lang(&dir, "en_US", &core_en, false));
        (h_ru.join().unwrap(), h_en.join().unwrap())
    });

    write_ngram_tables(&out, "ru", RU_V, &ru.bg, &ru.tg);
    write_ngram_tables(&out, "en", EN_V, &en.bg, &en.tg);

    // Emit prefix-compressed block-indexed lexicon into memory, then write once.
    let total_words = en.sorted.len() + ru.sorted.len();
    let mut words_buf = Vec::with_capacity(total_words * 6);
    let mut offsets_buf = Vec::with_capacity((total_words / BLOCK_SIZE + 2) * 4);
    let mut prev: &[u8] = b"";
    let mut count = 0usize;

    let all_words = en
        .sorted
        .iter()
        .map(|&s| en.arena.slice(s))
        .chain(ru.sorted.iter().map(|&s| ru.arena.slice(s)));

    for word in all_words {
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
    fs::write(out.join("words"), &words_buf).unwrap();
    fs::write(out.join("offsets"), &offsets_buf).unwrap();
    println!("cargo:rustc-env=CS_LEXICON_WORDS={count}");
}
