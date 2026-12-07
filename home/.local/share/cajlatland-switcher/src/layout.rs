// Columns correspond to the same physical key in XKB Latin layouts and ru (йцукен).
#[derive(Clone, Copy, PartialEq, Eq, Default, Debug)]
pub enum LatinLayout {
    #[default]
    Us,
    Fr,
    De,
    Es,
}

impl LatinLayout {
    pub fn from_code(code: &str) -> Self {
        match code.trim().to_ascii_lowercase().as_str() {
            "fr" | "azerty" => Self::Fr,
            "de" | "qwertz" => Self::De,
            "es" => Self::Es,
            _ => Self::Us,
        }
    }
}

const US_ROWS: [(&str, &str); 2] = [
    (
        "`qwertyuiop[]asdfghjkl;'zxcvbnm,./",
        "ёйцукенгшщзхъфывапролджэячсмитьбю.",
    ),
    (
        "~QWERTYUIOP{}ASDFGHJKL:\"ZXCVBNM<>?",
        "ЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,",
    ),
];

const FR_ROWS: [(&str, &str); 2] = [
    (
        "²azertyuiop^$qsdfghjklmùwxcvbn,;:!",
        "ёйцукенгшщзхъфывапролджэячсмитьбю.",
    ),
    (
        "~AZERTYUIOP¨£QSDFGHJKLM%WXCVBN?./§",
        "ЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,",
    ),
];

const DE_ROWS: [(&str, &str); 2] = [
    (
        "^qwertzuiopü+asdfghjklöäyxcvbnm,.-",
        "ёйцукенгшщзхъфывапролджэячсмитьбю.",
    ),
    (
        "°QWERTZUIOPÜ*ASDFGHJKLÖÄYXCVBNM;:_",
        "ЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,",
    ),
];

const ES_ROWS: [(&str, &str); 2] = [
    (
        "ºqwertyuiop`+asdfghjklñ´zxcvbnm,.-",
        "ёйцукенгшщзхъфывапролджэячсмитьбю.",
    ),
    (
        "ªQWERTYUIOP^*ASDFGHJKLÑ¨ZXCVBNM;:_",
        "ЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,",
    ),
];

pub fn convert_with(word: &str, to_russian: bool, layout: LatinLayout) -> Option<String> {
    let rows = match layout {
        LatinLayout::Us => &US_ROWS,
        LatinLayout::Fr => &FR_ROWS,
        LatinLayout::De => &DE_ROWS,
        LatinLayout::Es => &ES_ROWS,
    };
    word.chars()
        .map(|c| {
            rows.iter().find_map(|&(latin, ru)| {
                let (from, to) = if to_russian { (latin, ru) } else { (ru, latin) };
                from.chars()
                    .zip(to.chars())
                    .find_map(|(a, b)| (a == c).then_some(b))
            })
        })
        .collect()
}

pub fn convert(word: &str, to_russian: bool) -> Option<String> {
    convert_with(word, to_russian, LatinLayout::Us)
}
