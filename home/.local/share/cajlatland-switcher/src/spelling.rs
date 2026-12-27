// A small noisy-channel spelling model. Learn the relative likelihood of edits
// from aligned typo/target pairs. An ambiguous correction is left to the user.
use crate::layout::Lang;
use std::collections::{HashMap, HashSet};
use std::sync::LazyLock;

#[derive(Clone, Copy, Hash, Eq, PartialEq)]
enum Edit {
    Insert(char),
    Remove(char),
    Swap,
    Replace(char, char),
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

fn edit(input: &[char], target: &[char]) -> Option<Edit> {
    let i = input.iter().zip(target).take_while(|(a, b)| a == b).count();
    match target.len() as isize - input.len() as isize {
        1 if input[i..] == target[i + 1..] => Some(Edit::Insert(target[i])),
        -1 if input[i + 1..] == target[i..] => Some(Edit::Remove(input[i])),
        0 if i < target.len() && input[i + 1..] == target[i + 1..] => {
            Some(Edit::Replace(input[i], target[i]))
        }
        0 if i + 1 < target.len()
            && input[i] == target[i + 1]
            && input[i + 1] == target[i]
            && input[i + 2..] == target[i + 2..] =>
        {
            Some(Edit::Swap)
        }
        _ => None,
    }
}

static ERRORS: LazyLock<HashMap<Edit, u32>> = LazyLock::new(|| {
    let mut counts = HashMap::new();
    for line in include_str!("../dictionaries/typos.tsv").lines() {
        let Some((a, b)) = line.split_once('\t') else {
            continue;
        };
        if let Some(key) = edit(
            &a.chars().collect::<Vec<_>>(),
            &b.chars().collect::<Vec<_>>(),
        ) {
            *counts.entry(key).or_default() += 1;
        }
    }
    counts
});

static KNOWN_TYPOS: LazyLock<HashMap<&'static str, &'static str>> = LazyLock::new(|| {
    include_str!("../dictionaries/typos.tsv")
        .lines()
        .filter_map(|s| s.split_once('\t'))
        .collect()
});

pub fn known(word: &str) -> Option<&'static str> {
    KNOWN_TYPOS.get(word).copied()
}

pub fn predict(
    word: &str,
    lang: Lang,
    seeds: &HashSet<String>,
    use_ai: bool,
    evidence: impl Fn(&str) -> f32,
) -> Option<String> {
    let mut chars: Vec<_> = word.chars().collect();
    if !(5..=32).contains(&chars.len()) {
        return None;
    }
    let mut candidates: HashMap<String, (Edit, bool)> = HashMap::new();
    for seed in seeds {
        let seed_chars: Vec<_> = seed.chars().collect();
        if seed_chars.len().abs_diff(chars.len()) > 1 {
            continue;
        }
        if let Some(op) = edit(&chars, &seed_chars) {
            candidates.insert(seed.clone(), (op, false));
        }
    }
    // Consult the language dictionary for transpositions and accidental repeated letters.
    for i in 1..chars.len() {
        let same = chars[i] == chars[i - 1];
        let candidate = if same {
            chars
                .iter()
                .enumerate()
                .filter_map(|(j, c)| (j != i).then_some(c))
                .collect()
        } else {
            chars.swap(i - 1, i);
            let result: String = chars.iter().collect();
            chars.swap(i - 1, i);
            result
        };
        if super::lexicon::contains(lang, &candidate) {
            candidates.insert(
                candidate,
                (
                    if same {
                        Edit::Remove(chars[i])
                    } else {
                        Edit::Swap
                    },
                    false,
                ),
            );
        }
    }

    // Morphological ending & vowel-confusion repair for longer words (gated by MorphMLP).
    if use_ai && chars.len() >= 7 && candidates.is_empty() {
        // 1. Single vowel confusion inside word/ending (e.g. "оканчания" -> "окончания").
        for i in 1..chars.len() {
            let orig = chars[i];
            for &alt in vowel_confusions(lang, orig) {
                chars[i] = alt;
                let cand: String = chars.iter().collect();
                if super::lexicon::contains(lang, &cand) {
                    candidates
                        .entry(cand)
                        .or_insert((Edit::Replace(orig, alt), true));
                }
            }
            chars[i] = orig;
        }
        // 2. Missing single letter in word/ending (e.g. "делаетс" -> "делается", "пожалуста" -> "пожалуйста").
        let pool = missing_letter_pool(lang);
        let mut buf: Vec<char> = Vec::with_capacity(chars.len() + 1);
        for pos in 1..=chars.len() {
            for &ins in pool {
                buf.clear();
                buf.extend_from_slice(&chars[..pos]);
                buf.push(ins);
                buf.extend_from_slice(&chars[pos..]);
                let cand: String = buf.iter().collect();
                if super::lexicon::contains(lang, &cand) {
                    candidates.entry(cand).or_insert((Edit::Insert(ins), true));
                }
            }
        }
    }

    let mut ranked: Vec<_> = candidates
        .into_iter()
        .filter_map(|(s, (op, is_morph_ext))| {
            let ev = evidence(&s);
            let neural_p = if use_ai {
                crate::neural::lang_prob(&s, lang)
            } else {
                0.0
            };
            if is_morph_ext && (neural_p < 0.72 || ev < 0.35) {
                return None;
            }
            let count = *ERRORS.get(&op).unwrap_or(&0) as f32;
            let score = (1.0 + count).ln()
                + ev
                + if use_ai { 0.65 * neural_p } else { 0.0 }
                + if seeds.contains(&s) { 0.8 } else { 0.0 };
            Some((score, s, is_morph_ext))
        })
        .collect();
    ranked.sort_by(|a, b| b.0.total_cmp(&a.0));
    let best = ranked.first()?;
    let min_score = if best.2 { 1.15 } else { 1.0 };
    if best.0 < min_score || ranked.get(1).is_some_and(|next| best.0 - next.0 < 1.2) {
        return None;
    }
    Some(best.1.clone())
}
