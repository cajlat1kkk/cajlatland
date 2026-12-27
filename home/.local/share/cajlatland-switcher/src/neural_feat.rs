// Shared morphological & character-affix feature extractor used identically by
// build.rs (pretraining) and src/neural.rs (runtime inference).
// Zero external dependencies and zero heap allocations on the hot path.

pub const MORPH_BUCKETS: usize = 4096;
pub const MORPH_EMB_DIM: usize = 16;
pub const MORPH_DENSE_DIM: usize = 8;
pub const MORPH_IN_DIM: usize = MORPH_EMB_DIM + MORPH_DENSE_DIM;
pub const MORPH_HIDDEN: usize = 32;
pub const MORPH_OUT: usize = 6; // 0=Us, 1=Ru, 2=Fr, 3=De, 4=Es, 5=Gibberish
pub const MORPH_MAX_ACTIVE: usize = 64;

#[inline]
pub fn fnv1a_bucket(tag: u8, chars: &[char], buckets_mask: usize) -> u16 {
    let mut h: u64 = 0xcbf29ce484222325 ^ (tag as u64);
    h = h.wrapping_mul(0x100000001b3);
    for &c in chars {
        let mut buf = [0u8; 4];
        for &b in c.encode_utf8(&mut buf).as_bytes() {
            h ^= b as u64;
            h = h.wrapping_mul(0x100000001b3);
        }
    }
    ((h ^ (h >> 32)) as usize & buckets_mask) as u16
}

#[inline]
fn is_morph_cyrillic(c: char) -> bool {
    ('\u{0430}'..='\u{044F}').contains(&c) || c == 'ё'
}

#[inline]
fn is_morph_vowel(c: char) -> bool {
    matches!(
        c,
        'а' | 'е'
            | 'ё'
            | 'и'
            | 'о'
            | 'у'
            | 'ы'
            | 'э'
            | 'ю'
            | 'я'
            | 'a'
            | 'e'
            | 'i'
            | 'o'
            | 'u'
            | 'y'
            | 'à'
            | 'â'
            | 'æ'
            | 'é'
            | 'è'
            | 'ê'
            | 'ë'
            | 'î'
            | 'ï'
            | 'ô'
            | 'œ'
            | 'ù'
            | 'û'
            | 'ü'
            | 'ä'
            | 'ö'
            | 'á'
            | 'í'
            | 'ó'
            | 'ú'
    )
}

#[inline]
fn is_morph_accented_latin(c: char) -> bool {
    !c.is_ascii() && !is_morph_cyrillic(c) && c.is_alphabetic()
}

/// Extracts weighted subword/affix feature buckets (prefixes, endings, stem n-grams)
/// and 8 normalized morphological scalar features from a lowercase word.
pub fn extract_morph_features(
    word: &str,
    active: &mut [(u16, f32); MORPH_MAX_ACTIVE],
    dense: &mut [f32; MORPH_DENSE_DIM],
) -> usize {
    let mut chars = ['\0'; 32];
    let mut len = 0usize;
    let mut vowels = 0usize;
    let mut cyr = 0usize;
    let mut accented = 0usize;
    let mut cons_run = 0usize;
    let mut max_cons_run = 0usize;
    let mut has_ru_sign = false;
    let mut has_punct_or_digit = false;

    for raw in word.chars() {
        for c in raw.to_lowercase() {
            if len < chars.len() {
                chars[len] = c;
                len += 1;
            }
            if is_morph_cyrillic(c) {
                cyr += 1;
                if matches!(c, 'ь' | 'ъ' | 'й' | 'ы') {
                    has_ru_sign = true;
                }
            } else if is_morph_accented_latin(c) {
                accented += 1;
            } else if !c.is_ascii_lowercase() && c != '-' && c != '\'' {
                has_punct_or_digit = true;
            }

            if is_morph_vowel(c) {
                vowels += 1;
                cons_run = 0;
            } else if c.is_alphabetic() {
                cons_run += 1;
                if cons_run > max_cons_run {
                    max_cons_run = cons_run;
                }
            } else {
                cons_run = 0;
            }
        }
    }

    if len == 0 {
        *dense = [0.0; MORPH_DENSE_DIM];
        return 0;
    }

    let inv_len = 1.0 / len as f32;
    let last_vowel = if is_morph_vowel(chars[len - 1]) {
        1.0
    } else {
        0.0
    };
    *dense = [
        (len.min(16) as f32) / 16.0,
        vowels as f32 * inv_len,
        (max_cons_run.min(6) as f32) / 6.0,
        cyr as f32 * inv_len,
        accented as f32 * inv_len,
        if has_ru_sign { 1.0 } else { 0.0 },
        last_vowel,
        if has_punct_or_digit { 1.0 } else { 0.0 },
    ];

    let mask = MORPH_BUCKETS - 1;
    let mut n = 0usize;
    let mut push = |tag: u8, slice: &[char], w: f32| {
        if n < MORPH_MAX_ACTIVE {
            active[n] = (fnv1a_bucket(tag, slice, mask), w);
            n += 1;
        }
    };

    // High-weight morphological endings (declensions, conjugations, suffixes).
    if len >= 2 {
        push(b'e', &chars[len - 2..len], 2.0);
    }
    if len >= 3 {
        push(b'f', &chars[len - 3..len], 2.6);
    }
    if len >= 4 {
        push(b'g', &chars[len - 4..len], 3.0);
    }
    if len >= 5 {
        push(b'h', &chars[len - 5..len], 2.4);
    }

    // Word prefixes (preverbs, negative/aspect prefixes).
    if len >= 2 {
        push(b'p', &chars[..2], 1.5);
    }
    if len >= 3 {
        push(b'q', &chars[..3], 1.8);
    }
    if len >= 4 {
        push(b'r', &chars[..4], 1.4);
    }

    // Internal stem character trigrams & bigrams.
    if len >= 3 {
        for i in 0..=len - 3 {
            push(b't', &chars[i..i + 3], 1.0);
        }
    }
    if len >= 2 {
        for i in 0..=len - 2 {
            push(b'b', &chars[i..i + 2], 0.7);
        }
    }

    n
}
