// Each block stores its first word in full. Later entries store one prefix
// length and the remaining bytes. All dictionary words are NUL-free UTF-8.
const WORDS: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words"));
const OFFSETS: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/offsets"));

fn offset(i: usize) -> usize {
    u32::from_le_bytes(OFFSETS[i * 4..i * 4 + 4].try_into().unwrap()) as usize
}

pub fn contains(word: &str) -> bool {
    use std::cmp::Ordering;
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
    fn matches_the_source_dictionary() {
        let mut words = std::collections::BTreeSet::new();
        for file in [option_env!("CS_DICT_RU"), option_env!("CS_DICT_EN")]
            .into_iter()
            .flatten()
        {
            if let Ok(raw) = std::fs::read_to_string(file) {
                for line in raw.lines().skip(1) {
                    let word = line.split(['/', ' ', '\t']).next().unwrap();
                    if word.chars().count() >= 3 && word.chars().all(char::is_lowercase) {
                        words.insert(word.to_owned());
                    }
                }
            }
        }
        for word in &words {
            assert!(super::contains(word), "{word}");
            let near = format!("{word}я");
            assert_eq!(super::contains(&near), words.contains(&near), "{near}");
        }
        assert!(!super::contains(""));
        assert!(!super::contains("\u{10ffff}"));
    }
}
