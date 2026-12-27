// Columns correspond to the same physical key in XKB us and ru (йцукен).
const ROWS: [(&str, &str); 2] = [
    (
        "`qwertyuiop[]asdfghjkl;'zxcvbnm,./",
        "ёйцукенгшщзхъфывапролджэячсмитьбю.",
    ),
    (
        "~QWERTYUIOP{}ASDFGHJKL:\"ZXCVBNM<>?",
        "ЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,",
    ),
];

pub fn convert(word: &str, to_russian: bool) -> Option<String> {
    let mut out = String::with_capacity(word.len() * 2);
    for c in word.chars() {
        if c == '-' {
            out.push('-');
            continue;
        }
        let mapped = ROWS.iter().find_map(|&(en, ru)| {
            let (from, to) = if to_russian { (en, ru) } else { (ru, en) };
            from.chars()
                .zip(to.chars())
                .find_map(|(a, b)| (a == c).then_some(b))
        })?;
        out.push(mapped);
    }
    Some(out)
}

#[inline]
pub fn is_us_punct_letter(c: char) -> bool {
    matches!(
        c,
        '`' | '~' | '[' | '{' | ']' | '}' | ';' | ':' | '\'' | '"' | ',' | '<' | '.' | '>'
    )
}

#[inline]
pub fn is_us_shifted_punct_letter(c: char) -> bool {
    matches!(c, '~' | '{' | '}' | ':' | '"' | '<' | '>')
}

pub fn has_us_punct_letter(word: &str) -> bool {
    word.chars().any(is_us_punct_letter)
}

#[inline]
pub fn is_cyrillic_letter(c: char) -> bool {
    matches!(c, 'а'..='я' | 'А'..='Я' | 'ё' | 'Ё')
}

/// Returns true iff `word` is all-lowercase or TitleCase (first char uppercase,
/// all subsequent alphabetic characters lowercase). Rejects ALL-CAPS (len > 1)
/// and internal uppercase (camelCase / PascalCase / mixed case).
pub fn is_valid_case_shape(word: &str) -> bool {
    let mut chars = word.chars();
    let Some(first) = chars.next() else {
        return false;
    };
    let mut alpha_count = usize::from(first.is_alphabetic());
    let upper_count = usize::from(first.is_uppercase());
    for c in chars {
        if c.is_alphabetic() {
            alpha_count += 1;
            if c.is_uppercase() {
                return false;
            }
        }
    }
    if alpha_count == 0 {
        return false;
    }
    // Single uppercase letter (e.g. "Я", "I") is valid TitleCase; 2+ letters all-caps is not.
    if alpha_count > 1 && upper_count == alpha_count {
        return false;
    }
    // Disallow non-alphabetic first char followed by anything that wasn't already checked
    let _ = upper_count;
    true
}
