// Compiled static character bigram and trigram log-probability tables for all 5
// languages (RU, EN, FR, DE, ES). Zero startup cost and zero heap allocations.
use crate::layout::Lang;

const RU_V: usize = 34;
const EN_V: usize = 27;
const FR_V: usize = 42;
const DE_V: usize = 31;
const ES_V: usize = 34;
const SCALE: f32 = 100.0;
const UNSEEN_BG_THRESHOLD: i16 = -1400;
const UNSEEN_TG_THRESHOLD: i16 = -1300;

const RU_BG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/ru_bg"));
const RU_TG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/ru_tg"));
const EN_BG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/en_bg"));
const EN_TG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/en_tg"));
const FR_BG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/fr_bg"));
const FR_TG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/fr_tg"));
const DE_BG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/de_bg"));
const DE_TG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/de_tg"));
const ES_BG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/es_bg"));
const ES_TG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/es_tg"));

#[derive(Clone, Copy, Debug)]
pub struct WordScore {
    pub avg_bg: f32,
    pub avg_tg: f32,
    pub combined: f32,
    pub unseen_bg: usize,
    pub unseen_tg: usize,
    pub valid_chars: bool,
}

#[inline]
fn read_i16(table: &[u8], idx: usize) -> i16 {
    let off = idx * 2;
    i16::from_le_bytes([table[off], table[off + 1]])
}

#[inline]
fn ru_idx(c: char) -> Option<usize> {
    if ('а'..='я').contains(&c) {
        Some((c as u32 - 'а' as u32 + 1) as usize)
    } else if c == 'ё' {
        Some(33)
    } else {
        None
    }
}

#[inline]
fn en_idx(c: char) -> Option<usize> {
    if c.is_ascii_lowercase() {
        Some((c as u32 - 'a' as u32 + 1) as usize)
    } else {
        None
    }
}

#[inline]
fn fr_idx(c: char) -> Option<usize> {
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

#[inline]
fn de_idx(c: char) -> Option<usize> {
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

#[inline]
fn es_idx(c: char) -> Option<usize> {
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

fn score_with(
    word: &str,
    v: usize,
    bg_table: &[u8],
    tg_table: &[u8],
    map_ch: fn(char) -> Option<usize>,
) -> WordScore {
    if word.is_empty() || word.starts_with('-') || word.ends_with('-') {
        return WordScore {
            avg_bg: -15.0,
            avg_tg: -14.0,
            combined: -14.35,
            unseen_bg: 1,
            unseen_tg: 1,
            valid_chars: false,
        };
    }

    let mut bg_sum = 0.0f32;
    let mut bg_cnt = 0usize;
    let mut tg_sum = 0.0f32;
    let mut tg_cnt = 0usize;
    let mut unseen_bg = 0usize;
    let mut unseen_tg = 0usize;
    let mut valid_chars = true;

    let mut seq = [0usize; 64];
    for seg in word.split('-') {
        if seg.is_empty() {
            valid_chars = false;
            continue;
        }
        let mut n = 0usize;
        seq[n] = 0;
        n += 1;
        for c in seg.chars() {
            let Some(id) = map_ch(c) else {
                valid_chars = false;
                continue;
            };
            if n + 1 < seq.len() {
                seq[n] = id;
                n += 1;
            }
        }
        if n <= 1 {
            valid_chars = false;
            continue;
        }
        seq[n] = 0;
        n += 1;

        for i in 0..n - 1 {
            let q = read_i16(bg_table, seq[i] * v + seq[i + 1]);
            if q <= UNSEEN_BG_THRESHOLD {
                unseen_bg += 1;
            }
            bg_sum += q as f32 / SCALE;
            bg_cnt += 1;
        }
        for i in 0..n - 2 {
            let q = read_i16(tg_table, (seq[i] * v + seq[i + 1]) * v + seq[i + 2]);
            if q <= UNSEEN_TG_THRESHOLD {
                unseen_tg += 1;
            }
            tg_sum += q as f32 / SCALE;
            tg_cnt += 1;
        }
    }

    if bg_cnt == 0 {
        return WordScore {
            avg_bg: -15.0,
            avg_tg: -14.0,
            combined: -14.35,
            unseen_bg: 1,
            unseen_tg: 1,
            valid_chars: false,
        };
    }

    let avg_bg = bg_sum / bg_cnt as f32;
    let avg_tg = if tg_cnt > 0 {
        tg_sum / tg_cnt as f32
    } else {
        avg_bg
    };
    let combined = 0.35 * avg_bg + 0.65 * avg_tg;

    WordScore {
        avg_bg,
        avg_tg,
        combined,
        unseen_bg,
        unseen_tg,
        valid_chars,
    }
}

pub fn score(word: &str, lang: Lang) -> WordScore {
    match lang {
        Lang::Ru => score_with(word, RU_V, RU_BG, RU_TG, ru_idx),
        Lang::Us => score_with(word, EN_V, EN_BG, EN_TG, en_idx),
        Lang::Fr => score_with(word, FR_V, FR_BG, FR_TG, fr_idx),
        Lang::De => score_with(word, DE_V, DE_BG, DE_TG, de_idx),
        Lang::Es => score_with(word, ES_V, ES_BG, ES_TG, es_idx),
    }
}

/// Maps compiled n-gram log-probability smoothly into [0.0, 1.0].
pub fn evidence(word: &str, lang: Lang) -> f32 {
    let s = score(word, lang);
    if !s.valid_chars {
        return 0.0;
    }
    ((s.combined + 9.0) / 7.5).clamp(0.0, 1.0)
}

#[inline]
pub fn is_ru_vowel(c: char) -> bool {
    matches!(c, 'а' | 'е' | 'ё' | 'и' | 'о' | 'у' | 'ы' | 'э' | 'ю' | 'я')
}

#[inline]
pub fn is_latin_vowel(c: char) -> bool {
    matches!(
        c,
        'a' | 'e'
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

pub fn has_vowel(word: &str, lang: Lang) -> bool {
    if lang.is_cyrillic() {
        word.chars().any(is_ru_vowel)
    } else {
        word.chars().any(is_latin_vowel)
    }
}

/// Checks for orthographically impossible patterns in OOV target candidates.
pub fn has_impossible_pattern(word: &str, lang: Lang) -> bool {
    for seg in word.split('-') {
        if seg.is_empty() {
            return true;
        }
        let chars: Vec<char> = seg.chars().collect();
        if lang == Lang::Ru {
            if matches!(chars[0], 'ъ' | 'ь' | 'ы') {
                return true;
            }
            let mut cons_run = 0usize;
            let mut same_run = 1usize;
            for i in 0..chars.len() {
                let c = chars[i];
                if is_ru_vowel(c) {
                    cons_run = 0;
                } else {
                    cons_run += 1;
                    if cons_run >= 6 {
                        return true;
                    }
                }
                if i > 0 {
                    let prev = chars[i - 1];
                    if prev == c {
                        same_run += 1;
                        if same_run >= 4 || matches!(c, 'ъ' | 'ь' | 'й' | 'ы') {
                            return true;
                        }
                    } else {
                        same_run = 1;
                    }
                    if matches!(c, 'ъ' | 'ь') && is_ru_vowel(prev) {
                        return true;
                    }
                    if prev == 'ъ' && !matches!(c, 'е' | 'ё' | 'ю' | 'я') {
                        return true;
                    }
                    if matches!(
                        (prev, c),
                        ('ч', 'я')
                            | ('щ', 'я')
                            | ('ж', 'я')
                            | ('ш', 'я')
                            | ('ч', 'ю')
                            | ('щ', 'ю')
                            | ('ш', 'ю')
                            | ('ж', 'ы')
                            | ('ш', 'ы')
                    ) {
                        return true;
                    }
                }
            }
            if chars.last() == Some(&'ъ') {
                return true;
            }
        } else {
            let max_cons = if lang == Lang::De { 7 } else { 6 };
            let mut cons_run = 0usize;
            let mut same_run = 1usize;
            for i in 0..chars.len() {
                let c = chars[i];
                if is_latin_vowel(c) {
                    cons_run = 0;
                } else {
                    cons_run += 1;
                    if cons_run >= max_cons {
                        return true;
                    }
                }
                if i > 0 {
                    let prev = chars[i - 1];
                    if prev == c {
                        same_run += 1;
                        if same_run >= 4 {
                            return true;
                        }
                    } else {
                        same_run = 1;
                    }
                    if prev == 'q' && c != 'u' {
                        return true;
                    }
                }
            }
            if chars.last() == Some(&'q') {
                return true;
            }
            if lang == Lang::De && chars[0] == 'ß' {
                return true;
            }
        }
    }
    false
}
