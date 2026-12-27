// Compiled static character bigram and trigram log-probability tables.
// Trained in build.rs over expanded Hunspell wordforms + heavily weighted core
// vocabularies. Zero startup cost and zero heap allocations.

const RU_V: usize = 34; // 0 = boundary, 1..=32 = а..я, 33 = ё
const EN_V: usize = 27; // 0 = boundary, 1..=26 = a..z
const SCALE: f32 = 100.0;
const UNSEEN_BG_THRESHOLD: i16 = -1400;
const UNSEEN_TG_THRESHOLD: i16 = -1300;

const RU_BG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/ru_bg"));
const RU_TG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/ru_tg"));
const EN_BG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/en_bg"));
const EN_TG: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/en_tg"));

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

pub fn score(word: &str, russian: bool) -> WordScore {
    if russian {
        score_with(word, RU_V, RU_BG, RU_TG, ru_idx)
    } else {
        score_with(word, EN_V, EN_BG, EN_TG, en_idx)
    }
}

/// Maps compiled n-gram log-probability smoothly into [0.0, 1.0].
pub fn evidence(word: &str, russian: bool) -> f32 {
    let s = score(word, russian);
    if !s.valid_chars {
        return 0.0;
    }
    // Typical natural words have combined in [-5.5, -1.8]; garbage is < -8.0.
    ((s.combined + 9.0) / 7.5).clamp(0.0, 1.0)
}

#[inline]
pub fn is_ru_vowel(c: char) -> bool {
    matches!(c, 'а' | 'е' | 'ё' | 'и' | 'о' | 'у' | 'ы' | 'э' | 'ю' | 'я')
}

#[inline]
pub fn is_en_vowel(c: char) -> bool {
    matches!(c, 'a' | 'e' | 'i' | 'o' | 'u' | 'y')
}

pub fn has_vowel(word: &str, russian: bool) -> bool {
    if russian {
        word.chars().any(is_ru_vowel)
    } else {
        word.chars().any(is_en_vowel)
    }
}

/// Checks for orthographically impossible patterns in OOV target candidates.
pub fn has_impossible_pattern(word: &str, russian: bool) -> bool {
    for seg in word.split('-') {
        if seg.is_empty() {
            return true;
        }
        let chars: Vec<char> = seg.chars().collect();
        if russian {
            // Russian words do not start with ъ, ь, or ы (except rare lexicon toponyms).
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
                    // ъ and ь never follow a vowel in Russian.
                    if matches!(c, 'ъ' | 'ь') && is_ru_vowel(prev) {
                        return true;
                    }
                    // ъ must be followed by iotated vowel (е, ё, ю, я).
                    if prev == 'ъ' && !matches!(c, 'е' | 'ё' | 'ю' | 'я') {
                        return true;
                    }
                    // Forbidden Russian orthographic pairs.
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
            let mut cons_run = 0usize;
            let mut same_run = 1usize;
            for i in 0..chars.len() {
                let c = chars[i];
                if is_en_vowel(c) {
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
        }
    }
    false
}
