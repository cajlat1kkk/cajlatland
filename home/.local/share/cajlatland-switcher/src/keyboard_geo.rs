// Clean-room physical keyboard geometry (all 5 layouts), phonetic confusion
// pairs, weighted Damerau-Levenshtein edit distance, and secret/token shape guard.
use crate::layout::Lang;

// Row coordinates (with realistic keyboard stagger) for the 3 letter rows
// of each supported layout.
const ROWS_US: [&str; 3] = ["qwertyuiop", "asdfghjkl'", "zxcvbnm,."];
const ROWS_RU: [&str; 3] = ["йцукенгшщзхъ", "фывапролджэ", "ячсмитьбю"];
const ROWS_FR: [&str; 3] = ["azertyuiop", "qsdfghjklmù", "wxcvbn,;"];
const ROWS_DE: [&str; 3] = ["qwertzuiopü", "asdfghjklöä", "yxcvbnm,."];
const ROWS_ES: [&str; 3] = ["qwertyuiop", "asdfghjklñç", "zxcvbnm,."];

fn rows_for(lang: Lang) -> [&'static str; 3] {
    match lang {
        Lang::Us => ROWS_US,
        Lang::Ru => ROWS_RU,
        Lang::Fr => ROWS_FR,
        Lang::De => ROWS_DE,
        Lang::Es => ROWS_ES,
    }
}

#[inline]
pub fn key_pos(lang: Lang, c: char) -> Option<(f32, f32)> {
    let lc = c.to_lowercase().next()?;
    let norm = if lang == Lang::Ru && lc == 'ё' {
        'е'
    } else {
        lc
    };
    for (row_idx, row) in rows_for(lang).iter().enumerate() {
        for (col_idx, ch) in row.chars().enumerate() {
            if ch == norm {
                let stagger = match row_idx {
                    0 => 0.0,
                    1 => 0.28,
                    _ => 0.72,
                };
                return Some((col_idx as f32 + stagger, row_idx as f32));
            }
        }
    }
    None
}

/// True if two characters sit on neighboring physical keys on `lang`'s layout.
#[inline]
pub fn is_adjacent(lang: Lang, a: char, b: char) -> bool {
    if a == b {
        return false;
    }
    let (Some((ax, ay)), Some((bx, by))) = (key_pos(lang, a), key_pos(lang, b)) else {
        return false;
    };
    let dx = ax - bx;
    let dy = ay - by;
    dx * dx + dy * dy <= 1.45
}

/// True if `a` and `b` are commonly confused phonetically or orthographically.
#[inline]
pub fn is_phonetic_pair(lang: Lang, a: char, b: char) -> bool {
    if a == b {
        return false;
    }
    let (x, y) = if a < b { (a, b) } else { (b, a) };
    if lang == Lang::Ru {
        matches!(
            (x, y),
            ('а', 'о')
                | ('а', 'я')
                | ('а', 'е')
                | ('б', 'п')
                | ('в', 'ф')
                | ('г', 'к')
                | ('д', 'т')
                | ('е', 'и')
                | ('е', 'я')
                | ('е', 'э')
                | ('е', 'ё')
                | ('ж', 'ш')
                | ('з', 'с')
                | ('и', 'ы')
                | ('и', 'я')
                | ('и', 'ю')
                | ('о', 'у')
                | ('о', 'ё')
                | ('у', 'ю')
                | ('ш', 'щ')
                | ('ъ', 'ь')
        )
    } else {
        matches!(
            (x, y),
            ('a', 'e')
                | ('a', 'o')
                | ('c', 'k')
                | ('c', 's')
                | ('c', 'z')
                | ('d', 't')
                | ('e', 'i')
                | ('f', 'v')
                | ('i', 'y')
                | ('o', 'u')
                | ('s', 'z')
                | ('a', 'ä')
                | ('o', 'ö')
                | ('u', 'ü')
                | ('a', 'à')
                | ('a', 'á')
                | ('e', 'é')
                | ('e', 'è')
                | ('e', 'ê')
                | ('i', 'í')
                | ('o', 'ó')
                | ('u', 'ú')
                | ('c', 'ç')
                | ('n', 'ñ')
        )
    }
}

/// Returns a bounded keyboard+phonetic weighted Damerau-Levenshtein cost between
/// `typed` (noisy input) and `target` (candidate word).
/// `slip_discount(kind, want, got)` returns a personal discount in `[0.0, 0.25]`:
/// kind: 0 = sub, 1 = omit, 2 = extra, 3 = swap.
pub fn weighted_edit_cost(
    lang: Lang,
    typed: &[char],
    target: &[char],
    slip_discount: impl Fn(u8, char, char) -> f32,
) -> f32 {
    let n = typed.len();
    let m = target.len();
    if n > 32 || m > 32 {
        return 99.0;
    }
    let mut dp = [[99.0f32; 33]; 33];
    dp[0][0] = 0.0;
    for i in 1..=n {
        let extra = if i >= 2 && typed[i - 1] == typed[i - 2] {
            0.42
        } else {
            0.95
        };
        dp[i][0] = dp[i - 1][0] + (extra - slip_discount(2, '\0', typed[i - 1])).max(0.25);
    }
    for j in 1..=m {
        let omit = if j >= 2 && target[j - 1] == target[j - 2] {
            0.52
        } else {
            0.95
        };
        dp[0][j] = dp[0][j - 1] + (omit - slip_discount(1, target[j - 1], '\0')).max(0.25);
    }
    for i in 1..=n {
        let got = typed[i - 1];
        for j in 1..=m {
            let want = target[j - 1];
            let sub = if got == want {
                0.0
            } else {
                let base = if is_adjacent(lang, got, want) {
                    0.62
                } else if is_phonetic_pair(lang, got, want) {
                    0.66
                } else {
                    1.28
                };
                (base - slip_discount(0, want, got)).max(0.30)
            };

            let extra_base = if (i >= 2 && got == typed[i - 2]) || (i < n && got == typed[i]) {
                0.42
            } else if (i >= 2 && is_adjacent(lang, got, typed[i - 2]))
                || (i < n && is_adjacent(lang, got, typed[i]))
            {
                0.72
            } else {
                1.05
            };
            let extra = (extra_base - slip_discount(2, '\0', got)).max(0.25);

            let omit_base = if j >= 2 && want == target[j - 2] {
                0.52
            } else {
                0.96
            };
            let omit = (omit_base - slip_discount(1, want, '\0')).max(0.25);

            let mut best = (dp[i - 1][j - 1] + sub)
                .min(dp[i - 1][j] + extra)
                .min(dp[i][j - 1] + omit);

            if i >= 2 && j >= 2 && typed[i - 1] == target[j - 2] && typed[i - 2] == target[j - 1] {
                let swap = (0.55 - slip_discount(3, target[j - 2], target[j - 1])).max(0.25);
                best = best.min(dp[i - 2][j - 2] + swap);
            }
            dp[i][j] = best;
        }
    }
    dp[n][m]
}

/// Pure-shape heuristic that detects secrets, passwords, API tokens, card numbers,
/// hashes, and multi-hump identifiers so they are never corrected or learned from.
pub fn looks_like_secret(token: &str) -> bool {
    let s = token.trim_matches(|c: char| {
        matches!(
            c,
            '(' | ')' | '[' | ']' | '"' | '\'' | '«' | '»' | ',' | '!' | '?' | ';'
        )
    });
    let len = s.chars().count();
    if len == 0 {
        return false;
    }
    let lower_ascii = s.to_ascii_lowercase();
    if lower_ascii.starts_with("sk-")
        || lower_ascii.starts_with("pk_")
        || lower_ascii.starts_with("ghp_")
        || lower_ascii.starts_with("gho_")
        || lower_ascii.starts_with("glpat-")
        || lower_ascii.starts_with("xoxb-")
        || lower_ascii.starts_with("eyj")
        || lower_ascii.starts_with("bearer")
    {
        return true;
    }

    let mut digits = 0usize;
    let mut lower = 0usize;
    let mut upper = 0usize;
    let mut special = 0usize;
    let mut hex_only = true;
    let mut prev_lower = false;
    let mut humps = 0usize;

    for c in s.chars() {
        if c.is_ascii_digit() {
            digits += 1;
            prev_lower = false;
        } else if c.is_lowercase() {
            lower += 1;
            if !matches!(c, 'a'..='f') {
                hex_only = false;
            }
            prev_lower = true;
        } else if c.is_uppercase() {
            upper += 1;
            if prev_lower {
                humps += 1;
            }
            if !matches!(c, 'A'..='F') {
                hex_only = false;
            }
            prev_lower = false;
        } else {
            hex_only = false;
            prev_lower = false;
            if matches!(
                c,
                '@' | '$'
                    | '%'
                    | '^'
                    | '&'
                    | '*'
                    | '+'
                    | '='
                    | '/'
                    | '\\'
                    | '|'
                    | '_'
                    | '#'
                    | '!'
                    | '?'
            ) {
                special += 1;
            }
        }
    }

    let letters = lower + upper;
    // Long digit runs (PINs, card numbers, IDs).
    if digits >= 4 {
        return true;
    }
    // Hex hash / commit SHA (8+ hex chars with at least one digit and one letter).
    if len >= 8 && hex_only && digits > 0 && letters > 0 {
        return true;
    }
    // Password-like mix of symbols + letters (e.g. "Tr0ub4dor&3", "my_pass!word").
    if special > 0 && letters > 0 && len >= 6 {
        return true;
    }
    // Mixed upper + lower + digits (e.g. "Passw0rd1", "A1b2C3").
    if digits > 0 && upper > 0 && lower > 0 && len >= 5 {
        return true;
    }
    // Multiple camelCase humps (tokens/API keys/identifiers like "aBcDeFgH", "getUserById").
    if humps >= 2 {
        return true;
    }
    // Unusually long un-hyphenated letter token (>34 chars, likely encoded secret).
    if letters > 0 && len > 34 && !s.contains('-') {
        return true;
    }
    false
}

/// Extracts single key-slip events `(kind, want, got)` when `typed` is within 2 edits of `wanted`.
pub fn extract_key_slips(wanted: &str, typed: &str) -> Vec<(u8, char, char)> {
    let a: Vec<char> = wanted.to_lowercase().chars().collect();
    let b: Vec<char> = typed.to_lowercase().chars().collect();
    if a.is_empty() || b.is_empty() || a.len() > 32 || b.len() > 32 || a == b {
        return Vec::new();
    }
    let mut dp = vec![vec![0usize; b.len() + 1]; a.len() + 1];
    for (i, row) in dp.iter_mut().enumerate() {
        row[0] = i;
    }
    for (j, cell) in dp[0].iter_mut().enumerate() {
        *cell = j;
    }
    for i in 1..=a.len() {
        for j in 1..=b.len() {
            let mut v = (dp[i - 1][j] + 1)
                .min(dp[i][j - 1] + 1)
                .min(dp[i - 1][j - 1] + usize::from(a[i - 1] != b[j - 1]));
            if i >= 2 && j >= 2 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                v = v.min(dp[i - 2][j - 2] + 1);
            }
            dp[i][j] = v;
        }
    }
    if dp[a.len()][b.len()] > 2 {
        return Vec::new();
    }
    let (mut i, mut j) = (a.len(), b.len());
    let mut out = Vec::with_capacity(2);
    while i > 0 || j > 0 {
        let cur = dp[i][j];
        if i > 0 && j > 0 && a[i - 1] == b[j - 1] && dp[i - 1][j - 1] == cur {
            i -= 1;
            j -= 1;
        } else if i >= 2
            && j >= 2
            && a[i - 1] == b[j - 2]
            && a[i - 2] == b[j - 1]
            && dp[i - 2][j - 2] + 1 == cur
        {
            out.push((3, a[i - 2], a[i - 1]));
            i -= 2;
            j -= 2;
        } else if i > 0 && j > 0 && dp[i - 1][j - 1] + 1 == cur {
            out.push((0, a[i - 1], b[j - 1]));
            i -= 1;
            j -= 1;
        } else if i > 0 && dp[i - 1][j] + 1 == cur {
            out.push((1, a[i - 1], '\0'));
            i -= 1;
        } else {
            out.push((2, '\0', b[j - 1]));
            j -= 1;
        }
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn adjacent_and_phonetic_costs_beat_distant_subs() {
        let no_disc = |_, _, _| 0.0;
        let near = weighted_edit_cost(
            Lang::Ru,
            &"прмвте".chars().collect::<Vec<_>>(),
            &"привет".chars().collect::<Vec<_>>(),
            no_disc,
        );
        let far = weighted_edit_cost(
            Lang::Ru,
            &"прфвте".chars().collect::<Vec<_>>(),
            &"привет".chars().collect::<Vec<_>>(),
            no_disc,
        );
        assert!(near < far, "near={near} should be < far={far}");
        assert!(near < 1.35, "prmvte -> privet should be affordable: {near}");
    }

    #[test]
    fn secrets_are_protected_without_false_positives() {
        for s in [
            "4111111111111111",
            "sk-ant-api03-abc",
            "ghp_1234567890abcdef",
            "Tr0ub4dor&3",
            "my_pass!word",
            "aBcDeFgH",
            "deadbeef99",
        ] {
            assert!(looks_like_secret(s), "expected secret: {s}");
        }
        for ok in [
            "привет",
            "Привет!",
            "как-нибудь",
            "don't",
            "iPhone",
            "frqn9qis",
            "d2j0",
        ] {
            assert!(!looks_like_secret(ok), "false positive secret: {ok}");
        }
    }
}
