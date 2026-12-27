// Each block stores its first word in full. Later entries store one prefix
// length and the remaining bytes. All dictionary words are NUL-free UTF-8.
const WORDS: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words"));
const OFFSETS: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/offsets"));

fn offset(i: usize) -> usize {
    u32::from_le_bytes(OFFSETS[i * 4..i * 4 + 4].try_into().unwrap()) as usize
}

pub fn contains(word: &str) -> bool {
    use std::cmp::Ordering;
    if word.is_empty() || OFFSETS.len() < 8 {
        return false;
    }
    let key = word.as_bytes();
    let mut lo = 0;
    let mut hi = OFFSETS.len() / 4 - 1;
    while lo < hi {
        let mid = lo + (hi - lo) / 2;
        let first = WORDS[offset(mid)..].split(|b| *b == 0).next().unwrap();
        match first.cmp(key) {
            Ordering::Equal => return true,
            Ordering::Less => lo = mid + 1,
            Ordering::Greater => hi = mid,
        }
    }
    if lo == 0 {
        return false;
    }
    let mut block = &WORDS[offset(lo - 1)..offset(lo)];
    let mut shared = 0;
    let mut matched = 0;
    loop {
        let end = block.iter().position(|b| *b == 0).unwrap();
        let suffix = &block[..end];
        // If this entry inherits the previous word's mismatching byte, it
        // is still less than the key. No reconstructed string is needed.
        if shared <= matched {
            let rest = &key[shared..];
            match suffix.cmp(rest) {
                Ordering::Equal => return true,
                Ordering::Greater => return false,
                Ordering::Less => {
                    matched = shared + suffix.iter().zip(rest).take_while(|(a, b)| a == b).count();
                }
            }
        }
        let Some((&prefix, next)) = block[end + 1..].split_first() else {
            return false;
        };
        shared = prefix as usize;
        block = next;
    }
}

#[cfg(test)]
mod tests {
    #[test]
    fn contains_inflected_and_normalized_forms() {
        for word in [
            "работаю",
            "работаешь",
            "делаешь",
            "машиной",
            "сделал",
            "написал",
            "посмотрю",
            "хорошего",
            "привета",
            "люблю",
            "жизнь",
            "чтобы",
            "знаю",
            "приложением",
            "раскладкой",
            "настройками",
            "переключается",
            "еще",
            "ещё",
            "все",
            "всё",
            "ежик",
            "ёжик",
            "идет",
            "идёт",
            "живет",
            "живёт",
            "черный",
            "чёрный",
            "working",
            "worked",
            "apples",
            "running",
            "messages",
            "settings",
            "tot",
            "net",
            "hello",
            "world",
        ] {
            assert!(super::contains(word), "expected in lexicon: {word}");
        }
        for absent in [
            "",
            "\u{10ffff}",
            "ghbdtn",
            "руддщ",
            "цщкдв",
            "qzmx",
            "абракадабрафыва",
            "API",
            "HTTP",
        ] {
            assert!(!super::contains(absent), "unexpected in lexicon: {absent}");
        }
    }
}
