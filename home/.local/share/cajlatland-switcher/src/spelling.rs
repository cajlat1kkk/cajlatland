// Weighted keyboard-geometry + phonetic + MorphMLP + Context-LM spelling model.
// Supports 1-edit and affordable 2-edit keyboard/phonetic slips (e.g. "прмвте" -> "привет"),
// as well as combined wrong-layout + typo recovery ("ghtdtn" -> "привет", "рудщ" -> "hello").
use crate::context_lm;
use crate::keyboard_geo;
use crate::layout::Lang;
use crate::neural;
use std::collections::{HashMap, HashSet};
use std::sync::LazyLock;

static KNOWN_TYPOS: LazyLock<HashMap<&'static str, &'static str>> = LazyLock::new(|| {
    include_str!("../dictionaries/typos.tsv")
        .lines()
        .filter_map(|s| s.split_once('\t'))
        .collect()
});

pub fn known(word: &str) -> Option<&'static str> {
    KNOWN_TYPOS.get(word).copied()
}

fn vowel_confusions(lang: Lang, c: char) -> &'static [char] {
    if lang == Lang::Ru {
        match c {
            'а' => &['о', 'я'],
            'о' => &['а', 'у', 'ё'],
            'е' => &['и', 'ё', 'я'],
            'и' => &['е', 'ы'],
            'ы' => &['и'],
            'я' => &['е', 'а'],
            'у' => &['о'],
            _ => &[],
        }
    } else {
        match c {
            'a' => &['e', 'o'],
            'e' => &['a', 'i'],
            'i' => &['e', 'y'],
            'o' => &['u', 'a'],
            'u' => &['o'],
            _ => &[],
        }
    }
}

fn missing_letter_pool(lang: Lang) -> &'static [char] {
    if lang == Lang::Ru {
        &[
            'я', 'е', 'а', 'о', 'и', 'й', 'т', 'с', 'н', 'м', 'ь', 'в', 'л', 'р',
        ]
    } else {
        &['e', 'a', 'i', 'o', 'n', 'r', 's', 't', 'l']
    }
}

#[derive(Clone, Copy)]
pub struct PredictOpts<'a> {
    pub lang: Lang,
    pub use_ai: bool,
    pub lm_mode: bool,
    pub use_online: bool,
    pub prev_word: Option<&'a str>,
    pub allow_short: bool,
}

pub fn predict(
    word: &str,
    seeds: &HashSet<String>,
    opts: PredictOpts<'_>,
    evidence: impl Fn(&str) -> f32,
) -> Option<String> {
    let mut chars: Vec<char> = word.chars().collect();
    let min_len = if opts.allow_short { 4 } else { 5 };
    if !(min_len..=32).contains(&chars.len()) {
        return None;
    }

    let slip_disc = |kind: u8, want: char, got: char| -> f32 {
        if opts.use_online {
            neural::personal_slip_discount(kind, want, got)
        } else {
            0.0
        }
    };

    // Candidate map: word -> (weighted_edit_cost, is_seed, is_extended_lexicon_scan)
    let mut candidates: HashMap<String, (f32, bool, bool)> = HashMap::new();
    let max_seed_cost = if chars.len() >= 6 { 1.48 } else { 1.12 };

    // 1. Search core vocabulary with weighted keyboard+phonetic Damerau-Levenshtein (handles 1 & 2 slips).
    for seed in seeds {
        let sc: Vec<char> = seed.chars().collect();
        if sc.len().abs_diff(chars.len()) > 1 {
            continue;
        }
        // Fast lower-bound character-overlap filter before running DP.
        let mut shared = 0usize;
        for &c in &chars {
            if sc.contains(&c) {
                shared += 1;
            }
        }
        if shared + 2 < chars.len().max(sc.len()) {
            continue;
        }
        let cost = keyboard_geo::weighted_edit_cost(opts.lang, &chars, &sc, slip_disc);
        if cost > 0.0 && cost <= max_seed_cost {
            candidates.insert(seed.clone(), (cost, true, false));
        }
    }

    // 2. Consult the full compiled wordform lexicon for 1-edit transpositions and accidental doubles.
    for i in 1..chars.len() {
        let same = chars[i] == chars[i - 1];
        let cand: String = if same {
            chars
                .iter()
                .enumerate()
                .filter_map(|(j, c)| (j != i).then_some(c))
                .collect()
        } else {
            chars.swap(i - 1, i);
            let res: String = chars.iter().collect();
            chars.swap(i - 1, i);
            res
        };
        if super::lexicon::contains(opts.lang, &cand) {
            let cost = if same { 0.42 } else { 0.55 };
            let is_seed = seeds.contains(&cand);
            candidates
                .entry(cand)
                .and_modify(|e| e.0 = e.0.min(cost))
                .or_insert((cost, is_seed, false));
        }
    }

    // 3. Omitted double consonant/vowel (e.g. "програмирование" -> "программирование") &
    //    morphological vowel/missing-letter repair on longer words (gated by MorphMLP).
    if chars.len() >= 7 && candidates.is_empty() {
        // Double-letter omission check (any letter doubled in lexicon, e.g. "програмист" -> "программист").
        let mut buf: Vec<char> = Vec::with_capacity(chars.len() + 1);
        for pos in 1..chars.len() {
            buf.clear();
            buf.extend_from_slice(&chars[..pos]);
            buf.push(chars[pos - 1]);
            buf.extend_from_slice(&chars[pos..]);
            let cand: String = buf.iter().collect();
            if super::lexicon::contains(opts.lang, &cand) {
                let is_seed = seeds.contains(&cand);
                candidates.entry(cand).or_insert((0.52, is_seed, true));
            }
        }
        if opts.use_ai && candidates.is_empty() {
            // Single vowel confusion inside word/ending ("оканчания" -> "окончания").
            for i in 1..chars.len() {
                let orig = chars[i];
                for &alt in vowel_confusions(opts.lang, orig) {
                    chars[i] = alt;
                    let cand: String = chars.iter().collect();
                    if super::lexicon::contains(opts.lang, &cand) {
                        let is_seed = seeds.contains(&cand);
                        candidates.entry(cand).or_insert((0.66, is_seed, true));
                    }
                }
                chars[i] = orig;
            }
            // Missing single letter ("пожалуста" -> "пожалуйста", "приветсвую" -> "приветствую").
            let pool = missing_letter_pool(opts.lang);
            for pos in 1..=chars.len() {
                for &ins in pool {
                    buf.clear();
                    buf.extend_from_slice(&chars[..pos]);
                    buf.push(ins);
                    buf.extend_from_slice(&chars[pos..]);
                    let cand: String = buf.iter().collect();
                    if super::lexicon::contains(opts.lang, &cand) {
                        let is_seed = seeds.contains(&cand);
                        candidates.entry(cand).or_insert((0.92, is_seed, true));
                    }
                }
            }
        }
    }

    let mut ranked: Vec<(f32, f32, String, bool)> = candidates
        .into_iter()
        .filter_map(|(s, (cost, is_seed, is_ext))| {
            let ev = evidence(&s);
            let neural_p = if opts.use_ai {
                neural::lang_prob(&s, opts.lang)
            } else {
                0.0
            };
            if is_ext && opts.use_ai && (neural_p < 0.70 || ev < 0.35) {
                return None;
            }
            // Protect against far 2-edit guesses unless they are strong core words or contextually backed.
            let ctx = if opts.lm_mode {
                context_lm::context_bonus(opts.prev_word, &s, opts.use_online)
            } else {
                0.0
            };
            if cost > 1.05 && !is_seed && ctx < 1.2 {
                return None;
            }
            let score = (2.2 - cost * 1.45)
                + ev * 1.1
                + if opts.use_ai { 0.65 * neural_p } else { 0.0 }
                + if is_seed { 0.65 } else { 0.0 }
                + ctx * 0.55;
            Some((score, cost, s, is_ext))
        })
        .collect();

    ranked.sort_by(|a, b| b.0.total_cmp(&a.0));
    let best = ranked.first()?;
    let min_score = if best.1 > 1.05 {
        2.15
    } else if best.3 {
        1.65
    } else {
        1.45
    };
    let min_margin = if best.1 > 1.05 { 0.85 } else { 0.75 };
    if best.0 < min_score
        || ranked
            .get(1)
            .is_some_and(|next| best.0 - next.0 < min_margin)
    {
        return None;
    }
    Some(best.2.clone())
}
