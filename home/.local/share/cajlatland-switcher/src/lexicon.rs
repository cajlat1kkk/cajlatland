// Per-language block-indexed prefix-compressed lexicons built in build.rs.
// Each block stores its first word in full; later entries store one prefix
// length byte and the remaining UTF-8 bytes.
use crate::layout::Lang;

const WORDS_EN: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words_en"));
const OFFSETS_EN: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/offsets_en"));

const WORDS_RU: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words_ru"));
const OFFSETS_RU: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/offsets_ru"));

const WORDS_FR: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words_fr"));
const OFFSETS_FR: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/offsets_fr"));

const WORDS_DE: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words_de"));
const OFFSETS_DE: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/offsets_de"));

const WORDS_ES: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/words_es"));
const OFFSETS_ES: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/offsets_es"));

fn tables(lang: Lang) -> (&'static [u8], &'static [u8]) {
    match lang {
        Lang::Us => (WORDS_EN, OFFSETS_EN),
        Lang::Ru => (WORDS_RU, OFFSETS_RU),
        Lang::Fr => (WORDS_FR, OFFSETS_FR),
        Lang::De => (WORDS_DE, OFFSETS_DE),
        Lang::Es => (WORDS_ES, OFFSETS_ES),
    }
}

fn offset(offsets: &[u8], i: usize) -> usize {
    u32::from_le_bytes(offsets[i * 4..i * 4 + 4].try_into().unwrap()) as usize
}

pub fn contains(lang: Lang, word: &str) -> bool {
    use std::cmp::Ordering;
    let (words, offsets) = tables(lang);
    if word.is_empty() || offsets.len() < 8 {
        return false;
    }
    let key = word.as_bytes();
    let mut lo = 0;
    let mut hi = offsets.len() / 4 - 1;
    while lo < hi {
        let mid = lo + (hi - lo) / 2;
        let first = words[offset(offsets, mid)..]
            .split(|b| *b == 0)
            .next()
            .unwrap();
        match first.cmp(key) {
            Ordering::Equal => return true,
            Ordering::Less => lo = mid + 1,
            Ordering::Greater => hi = mid,
        }
    }
    if lo == 0 {
        return false;
    }
    let mut block = &words[offset(offsets, lo - 1)..offset(offsets, lo)];
    let mut shared = 0;
    let mut matched = 0;
    loop {
        let end = block.iter().position(|b| *b == 0).unwrap();
        let suffix = &block[..end];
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
    use crate::layout::Lang;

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
        ] {
            assert!(super::contains(Lang::Ru, word), "expected in ru: {word}");
        }
        for word in [
            "working", "worked", "apples", "running", "messages", "settings", "tot", "net",
            "hello", "world",
        ] {
            assert!(super::contains(Lang::Us, word), "expected in en: {word}");
        }
        for (lang, samples) in [
            (
                Lang::Fr,
                &["bonjour", "merci", "français", "déjà", "école"][..],
            ),
            (
                Lang::De,
                &["können", "über", "straße", "zeit", "mädchen"][..],
            ),
            (
                Lang::Es,
                &["español", "mañana", "niño", "señor", "gracias"][..],
            ),
        ] {
            for &word in samples {
                assert!(super::contains(lang, word), "expected in {lang:?}: {word}");
            }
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
            assert!(!super::contains(Lang::Us, absent));
            assert!(!super::contains(Lang::Ru, absent));
        }
    }
}
