// A small noisy-channel spelling model. Learn the relative likelihood of edits
// from aligned typo/target pairs. An ambiguous correction is left to the user.
use std::collections::{HashMap, HashSet};
use std::sync::LazyLock;

#[derive(Clone, Copy, Hash, Eq, PartialEq)]
enum Edit {
    Insert(char),
    Remove(char),
    Swap,
    Replace(char, char),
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
    seeds: &HashSet<String>,
    evidence: impl Fn(&str) -> f32,
) -> Option<String> {
    let mut chars: Vec<_> = word.chars().collect();
    if !(5..=32).contains(&chars.len()) {
        return None;
    }
    let mut candidates = HashMap::new();
    for seed in seeds {
        let seed_chars: Vec<_> = seed.chars().collect();
        if seed_chars.len().abs_diff(chars.len()) > 1 {
            continue;
        }
        if let Some(op) = edit(&chars, &seed_chars) {
            candidates.insert(seed.clone(), op);
        }
    }
    // Consult the large dictionary for transpositions and accidental repeated letters.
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
        if super::lexicon::contains(&candidate) {
            candidates.insert(
                candidate,
                if same {
                    Edit::Remove(chars[i])
                } else {
                    Edit::Swap
                },
            );
        }
    }
    let mut ranked: Vec<_> = candidates
        .into_iter()
        .map(|(s, op)| {
            let count = *ERRORS.get(&op).unwrap_or(&0) as f32;
            let score =
                (1.0 + count).ln() + evidence(&s) + if seeds.contains(&s) { 0.8 } else { 0.0 };
            (score, s)
        })
        .collect();
    ranked.sort_by(|a, b| b.0.total_cmp(&a.0));
    let best = ranked.first()?;
    if best.0 < 1.0 || ranked.get(1).is_some_and(|next| best.0 - next.0 < 1.2) {
        return None;
    }
    Some(best.1.clone())
}
