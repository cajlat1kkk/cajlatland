// Physical XKB keyboard layout tables for US (QWERTY), RU (ЙЦУКЕН),
// FR (AZERTY), DE (QWERTZ), and ES (Spanish QWERTY).
// Each table has 47 physical key slots:
//   0..13 : number row (` 1 2 3 4 5 6 7 8 9 0 - =)
//  13..25 : top row    (q w e r t y u i o p [ ])
//  25..37 : home row   (a s d f g h j k l ; ' \)
//  37..47 : bottom row (z x c v b n m , . /)
// '\0' marks a dead key that produces no standalone character.

#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
#[repr(u8)]
pub enum Lang {
    Us = 0,
    Ru = 1,
    Fr = 2,
    De = 3,
    Es = 4,
}

impl Lang {
    pub const ALL: [Lang; 5] = [Lang::Us, Lang::Ru, Lang::Fr, Lang::De, Lang::Es];

    pub fn parse(code: &str) -> Option<Self> {
        match code.trim().to_ascii_lowercase().as_str() {
            "us" | "en" | "en_us" => Some(Self::Us),
            "ru" | "ru_ru" => Some(Self::Ru),
            "fr" | "fr_fr" => Some(Self::Fr),
            "de" | "de_de" => Some(Self::De),
            "es" | "es_es" => Some(Self::Es),
            _ => None,
        }
    }

    pub fn from_u8(v: u8) -> Option<Self> {
        match v {
            0 => Some(Self::Us),
            1 => Some(Self::Ru),
            2 => Some(Self::Fr),
            3 => Some(Self::De),
            4 => Some(Self::Es),
            _ => None,
        }
    }

    pub const fn code(self) -> &'static str {
        match self {
            Self::Us => "us",
            Self::Ru => "ru",
            Self::Fr => "fr",
            Self::De => "de",
            Self::Es => "es",
        }
    }

    #[inline]
    pub const fn idx(self) -> usize {
        self as usize
    }

    #[inline]
    pub const fn is_cyrillic(self) -> bool {
        matches!(self, Self::Ru)
    }

    #[inline]
    pub fn is_lower_letter(self, c: char) -> bool {
        match self {
            Self::Us => c.is_ascii_lowercase(),
            Self::Ru => ('а'..='я').contains(&c) || c == 'ё',
            Self::Fr => {
                c.is_ascii_lowercase()
                    || matches!(
                        c,
                        'à' | 'â'
                            | 'æ'
                            | 'ç'
                            | 'é'
                            | 'è'
                            | 'ê'
                            | 'ë'
                            | 'î'
                            | 'ï'
                            | 'ô'
                            | 'œ'
                            | 'ù'
                            | 'û'
                            | 'ü'
                    )
            }
            Self::De => c.is_ascii_lowercase() || matches!(c, 'ä' | 'ö' | 'ü' | 'ß'),
            Self::Es => {
                c.is_ascii_lowercase() || matches!(c, 'á' | 'é' | 'í' | 'ó' | 'ú' | 'ü' | 'ñ')
            }
        }
    }

    #[inline]
    pub fn is_letter(self, c: char) -> bool {
        if self.is_lower_letter(c) {
            return true;
        }
        c.to_lowercase().all(|lc| self.is_lower_letter(lc))
    }

    #[inline]
    pub const fn allows_apostrophe(self) -> bool {
        matches!(self, Self::Us | Self::Fr)
    }
}

const SLOTS: usize = 47;

#[rustfmt::skip]
const L0: [[char; SLOTS]; 5] = [
    // Us
    [
        '`','1','2','3','4','5','6','7','8','9','0','-','=',
        'q','w','e','r','t','y','u','i','o','p','[',']',
        'a','s','d','f','g','h','j','k','l',';','\'','\\',
        'z','x','c','v','b','n','m',',','.','/',
    ],
    // Ru
    [
        'ё','1','2','3','4','5','6','7','8','9','0','-','=',
        'й','ц','у','к','е','н','г','ш','щ','з','х','ъ',
        'ф','ы','в','а','п','р','о','л','д','ж','э','\\',
        'я','ч','с','м','и','т','ь','б','ю','.',
    ],
    // Fr (AZERTY)
    [
        '²','&','é','"','\'','(','-','è','_','ç','à',')','=',
        'a','z','e','r','t','y','u','i','o','p','\0','$',
        'q','s','d','f','g','h','j','k','l','m','ù','*',
        'w','x','c','v','b','n',',',';',':','!',
    ],
    // De (QWERTZ)
    [
        '\0','1','2','3','4','5','6','7','8','9','0','ß','\0',
        'q','w','e','r','t','z','u','i','o','p','ü','+',
        'a','s','d','f','g','h','j','k','l','ö','ä','#',
        'y','x','c','v','b','n','m',',','.','-',
    ],
    // Es (Spanish QWERTY)
    [
        'º','1','2','3','4','5','6','7','8','9','0','\'','¡',
        'q','w','e','r','t','y','u','i','o','p','\0','+',
        'a','s','d','f','g','h','j','k','l','ñ','\0','ç',
        'z','x','c','v','b','n','m',',','.','-',
    ],
];

#[rustfmt::skip]
const L1: [[char; SLOTS]; 5] = [
    // Us
    [
        '~','!','@','#','$','%','^','&','*','(',')','_','+',
        'Q','W','E','R','T','Y','U','I','O','P','{','}',
        'A','S','D','F','G','H','J','K','L',':','"','|',
        'Z','X','C','V','B','N','M','<','>','?',
    ],
    // Ru
    [
        'Ё','!','"','№',';','%',':','?','*','(',')','_','+',
        'Й','Ц','У','К','Е','Н','Г','Ш','Щ','З','Х','Ъ',
        'Ф','Ы','В','А','П','Р','О','Л','Д','Ж','Э','/',
        'Я','Ч','С','М','И','Т','Ь','Б','Ю',',',
    ],
    // Fr (AZERTY)
    [
        '~','1','2','3','4','5','6','7','8','9','0','°','+',
        'A','Z','E','R','T','Y','U','I','O','P','\0','£',
        'Q','S','D','F','G','H','J','K','L','M','%','µ',
        'W','X','C','V','B','N','?','.','/','§',
    ],
    // De (QWERTZ)
    [
        '°','!','"','§','$','%','&','/','(',')','=','?','\0',
        'Q','W','E','R','T','Z','U','I','O','P','Ü','*',
        'A','S','D','F','G','H','J','K','L','Ö','Ä','\'',
        'Y','X','C','V','B','N','M',';',':','_',
    ],
    // Es (Spanish QWERTY)
    [
        'ª','!','"','·','$','%','&','/','(',')','=','?','¿',
        'Q','W','E','R','T','Y','U','I','O','P','\0','*',
        'A','S','D','F','G','H','J','K','L','Ñ','\0','Ç',
        'Z','X','C','V','B','N','M',';',':','_',
    ],
];

#[inline]
pub fn convert_char(c: char, from: Lang, to: Lang) -> Option<char> {
    if c == '\0' {
        return None;
    }
    let f0 = &L0[from.idx()];
    let t0 = &L0[to.idx()];
    for i in 0..SLOTS {
        if f0[i] == c {
            let out = t0[i];
            return (out != '\0').then_some(out);
        }
    }
    let f1 = &L1[from.idx()];
    let t1 = &L1[to.idx()];
    for i in 0..SLOTS {
        if f1[i] == c {
            let out = t1[i];
            return (out != '\0').then_some(out);
        }
    }
    None
}

pub fn convert_word(word: &str, from: Lang, to: Lang) -> Option<String> {
    if from == to {
        return None;
    }
    let mut out = String::with_capacity(word.len() * 2);
    for c in word.chars() {
        if let Some(mapped) = convert_char(c, from, to) {
            out.push(mapped);
        } else if c == '-' {
            out.push('-');
        } else {
            return None;
        }
    }
    Some(out)
}

pub fn convert_text_lossy(text: &str, from: Lang, to: Lang) -> String {
    text.chars()
        .map(|c| convert_char(c, from, to).unwrap_or(c))
        .collect()
}

#[inline]
pub fn is_punct_letter(c: char, from: Lang, to: Lang) -> bool {
    !c.is_alphabetic() && convert_char(c, from, to).is_some_and(|t| to.is_letter(t))
}

#[inline]
pub fn is_shifted_punct_letter(c: char, from: Lang, to: Lang) -> bool {
    !c.is_alphabetic()
        && convert_char(c, from, to).is_some_and(|t| to.is_letter(t) && t.is_uppercase())
}

pub fn has_punct_letter(word: &str, from: Lang, to: Lang) -> bool {
    word.chars().any(|c| is_punct_letter(c, from, to))
}

#[inline]
pub fn is_cyrillic_letter(c: char) -> bool {
    matches!(c, 'а'..='я' | 'А'..='Я' | 'ё' | 'Ё')
}

#[inline]
pub fn is_latin_letter(c: char) -> bool {
    c.is_ascii_alphabetic()
        || Lang::Fr.is_letter(c)
        || Lang::De.is_letter(c)
        || Lang::Es.is_letter(c)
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
    if alpha_count > 1 && upper_count == alpha_count {
        return false;
    }
    let _ = upper_count;
    true
}
