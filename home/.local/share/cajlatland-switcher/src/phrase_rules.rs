// Clean-room phrase and word-level rules:
// - Mixed layout inside a single word (homoglyph + physical key + mid-word switch)
// - Caps/Shift slips ("ПРивет", "пРИВЕТ") while preserving brands/abbreviations
// - Productive stem orthography rules for RU/EN preserving arbitrary inflections
// - Accidental split / glued words, hyphenated particles, duplicate words, careful grammar
use crate::layout::{self, Lang};
use crate::lexicon;

/// Preserves Title/Lower/Upper casing of `template` on `lower_replacement`.
pub fn match_case(template: &str, lower_repl: &str) -> String {
    let mut tchars = template.chars();
    let Some(first) = tchars.next() else {
        return lower_repl.to_string();
    };
    let all_upper = template.chars().filter(|c| c.is_alphabetic()).count() > 1
        && template
            .chars()
            .filter(|c| c.is_alphabetic())
            .all(char::is_uppercase);
    if all_upper {
        return lower_repl.to_uppercase();
    }
    if first.is_uppercase() {
        let mut r = lower_repl.chars();
        return match r.next() {
            Some(c) => c.to_uppercase().chain(r).collect(),
            None => String::new(),
        };
    }
    lower_repl.to_string()
}

/// Fixes Caps/Shift slips:
/// - "ПРивет" -> "Привет" (two leading capitals + lowercase tail)
/// - "пРИВЕТ" -> "Привет" (inverted Caps Lock: 1 lowercase + >=3 uppercase)
///
/// Never touches known mixed-case brands ("iPhone", "iPad", "macOS", "eBay") or 3-letter
/// abbreviations ("СПб", "PCs").
pub fn fix_caps_slip<F>(word: &str, is_known: F) -> Option<String>
where
    F: Fn(&str) -> bool,
{
    let chars: Vec<char> = word.chars().collect();
    let len = chars.len();
    if len < 3 || !chars.iter().all(|c| c.is_alphabetic()) {
        return None;
    }
    let lower = word.to_lowercase();
    if matches!(
        lower.as_str(),
        "iphone" | "ipad" | "ipod" | "imac" | "icloud" | "macos" | "ios" | "ebay" | "спб" | "pcs"
    ) {
        return None;
    }
    let two_leading_caps = chars[0].is_uppercase()
        && chars[1].is_uppercase()
        && chars[2..].iter().all(|c| c.is_lowercase())
        && !(len == 3 && chars[2] == 's');
    let inverted_caps =
        len >= 4 && chars[0].is_lowercase() && chars[1..].iter().all(|c| c.is_uppercase());

    if !(two_leading_caps || inverted_caps) || !is_known(&lower) {
        return None;
    }
    let mut r = lower.chars();
    let first = r.next()?;
    Some(first.to_uppercase().chain(r).collect())
}

fn map_visual_homoglyph(c: char, to_ru: bool) -> char {
    const LAT: &str = "aceopxykmtbh";
    const CYR: &str = "асеорхукмтвн";
    let lc = c.to_lowercase().next().unwrap_or(c);
    let (src, dst) = if to_ru { (LAT, CYR) } else { (CYR, LAT) };
    if let Some(idx) = src.chars().position(|ch| ch == lc) {
        if let Some(mapped) = dst.chars().nth(idx) {
            return if c.is_uppercase() {
                mapped.to_uppercase().next().unwrap_or(mapped)
            } else {
                mapped
            };
        }
    }
    c
}

/// Repairs words containing both Cyrillic and Latin letters:
/// 1. Single foreign letter (e.g. "поlтвердите" -> "подтвердите", "Cовместимость" -> "Совместимость"):
///    checks BOTH visual homoglyph and physical key mapping; rejects ambiguity (e.g. "Pабота").
/// 2. Mid-word layout transition (e.g. "приvtn" -> "привет"):
///    fixes and returns target layout to switch to.
pub fn fix_mixed_layout<F>(
    word: &str,
    primary: Lang,
    secondary: Lang,
    is_known: F,
) -> Option<(String, Option<Lang>)>
where
    F: Fn(&str, Lang) -> bool,
{
    if primary.is_cyrillic() == secondary.is_cyrillic() {
        return None;
    }
    let lat_lang = if primary == Lang::Ru {
        secondary
    } else {
        primary
    };
    let chars: Vec<char> = word.chars().collect();
    let len = chars.len();
    if len < 4
        || !chars
            .iter()
            .all(|c| layout::is_cyrillic_letter(*c) || layout::is_latin_letter(*c))
    {
        return None;
    }
    let cyr_count = chars
        .iter()
        .filter(|&&c| layout::is_cyrillic_letter(c))
        .count();
    let lat_count = len - cyr_count;
    if cyr_count == 0 || lat_count == 0 {
        return None;
    }

    // Case 1: Single foreign letter (visual homoglyph OR physical key slip).
    if len >= 5 && cyr_count.min(lat_count) == 1 {
        let target_ru = cyr_count > lat_count;
        let target_lang = if target_ru { Lang::Ru } else { lat_lang };
        let visual: String = chars
            .iter()
            .map(|&c| {
                let foreign = if target_ru {
                    layout::is_latin_letter(c)
                } else {
                    layout::is_cyrillic_letter(c)
                };
                if foreign {
                    map_visual_homoglyph(c, target_ru)
                } else {
                    c
                }
            })
            .collect();
        let physical: String = chars
            .iter()
            .map(|&c| {
                let foreign = if target_ru {
                    layout::is_latin_letter(c)
                } else {
                    layout::is_cyrillic_letter(c)
                };
                if foreign {
                    if target_ru {
                        layout::convert_char(c, lat_lang, Lang::Ru).unwrap_or(c)
                    } else {
                        layout::convert_char(c, Lang::Ru, lat_lang).unwrap_or(c)
                    }
                } else {
                    c
                }
            })
            .collect();

        let mut winner: Option<String> = None;
        for cand in [visual, physical] {
            let valid_script = if target_ru {
                cand.chars().all(layout::is_cyrillic_letter)
            } else {
                cand.chars().all(|c| target_lang.is_letter(c))
            };
            if !valid_script || !layout::is_valid_case_shape(&cand) {
                continue;
            }
            let lower = cand.to_lowercase();
            if !is_known(&lower, target_lang) {
                continue;
            }
            if winner.as_ref().is_some_and(|w| w != &cand) {
                // Ambiguous (e.g. "Pабота" -> "Работа" vs "Забота").
                return None;
            }
            winner = Some(cand);
        }
        // Single-char slip/homoglyph does not force a layout change.
        return winner.map(|w| (w, None));
    }

    // Case 2: Clean single script transition mid-word (e.g. "приvtn" -> "привет").
    let first_cyr = layout::is_cyrillic_letter(chars[0]);
    let mut transitions = 0usize;
    let mut prev_cyr = first_cyr;
    for &c in &chars[1..] {
        let cur_cyr = layout::is_cyrillic_letter(c);
        if cur_cyr != prev_cyr {
            transitions += 1;
            prev_cyr = cur_cyr;
        }
    }
    if transitions != 1 || cyr_count.min(lat_count) < 2 {
        return None;
    }

    let mut winner: Option<(String, Lang)> = None;
    for (target_lang, to_ru) in [(Lang::Ru, true), (lat_lang, false)] {
        let converted: String = chars
            .iter()
            .map(|&c| {
                let foreign = if to_ru {
                    layout::is_latin_letter(c)
                } else {
                    layout::is_cyrillic_letter(c)
                };
                if foreign {
                    if to_ru {
                        layout::convert_char(c, lat_lang, Lang::Ru).unwrap_or(c)
                    } else {
                        layout::convert_char(c, Lang::Ru, lat_lang).unwrap_or(c)
                    }
                } else {
                    c
                }
            })
            .collect();
        let valid_script = if to_ru {
            converted.chars().all(layout::is_cyrillic_letter)
        } else {
            converted.chars().all(|c| target_lang.is_letter(c))
        };
        if !valid_script || !layout::is_valid_case_shape(&converted) {
            continue;
        }
        let lower = converted.to_lowercase();
        if !is_known(&lower, target_lang) {
            continue;
        }
        if winner.is_some() {
            return None;
        }
        winner = Some((converted, target_lang));
    }
    winner.map(|(w, lang)| (w, Some(lang)))
}

/// Productive Russian & English stem orthography corrections that preserve any valid
/// inflectional suffix, verified against the compiled full wordform lexicon.
const RU_STEMS: &[(&str, &str)] = &[
    ("расказ", "рассказ"),
    ("разказ", "рассказ"),
    ("расматрив", "рассматрив"),
    ("расмотр", "рассмотр"),
    ("расчит", "рассчит"),
    ("отвествен", "ответствен"),
    ("подержк", "поддержк"),
    ("обьясн", "объясн"),
    ("обьяв", "объяв"),
    ("обьект", "объект"),
    ("субьект", "субъект"),
    ("здела", "сдела"),
    ("здава", "сдава"),
    ("бессониц", "бессонниц"),
    ("безсон", "бессон"),
    ("професи", "професси"),
    ("комиси", "комисси"),
    ("коммис", "комис"),
    ("однокласник", "одноклассник"),
    ("одногрупник", "одногруппник"),
    ("искуств", "искусств"),
    ("исскуств", "искусств"),
    ("празник", "праздник"),
    ("чуств", "чувств"),
    ("учавств", "участв"),
    ("счаслив", "счастлив"),
    ("сумашедш", "сумасшедш"),
    ("переодич", "периодич"),
    ("интирес", "интерес"),
    ("эксперемент", "эксперимент"),
    ("паралел", "параллел"),
    ("програмир", "программир"),
    ("програмист", "программист"),
    ("компютер", "компьютер"),
    ("компъютер", "компьютер"),
    ("следущ", "следующ"),
    ("будующ", "будущ"),
    ("сожелени", "сожалени"),
    ("извен", "извин"),
    ("удевл", "удивл"),
    ("обезател", "обязател"),
    ("обизател", "обязател"),
    ("здраству", "здравству"),
    ("здравсту", "здравству"),
    ("пожалуст", "пожалуйст"),
    ("безплат", "бесплат"),
    ("сдесь", "здесь"),
    ("зарание", "заранее"),
    ("конешн", "конечн"),
    ("лутч", "лучш"),
    ("щитаю", "считаю"),
    ("щитае", "считае"),
    ("адресс", "адрес"),
    ("мозайк", "мозаик"),
    ("ненавидить", "ненавидеть"),
    ("независем", "независим"),
    ("автокорект", "автокоррект"),
];

const EN_STEMS: &[(&str, &str)] = &[
    ("accomod", "accommod"),
    ("acommod", "accommod"),
    ("reciev", "receiv"),
    ("beleiv", "believ"),
    ("acheiv", "achiev"),
    ("seperat", "separat"),
    ("definat", "definit"),
    ("neccess", "necess"),
    ("necesar", "necessar"),
    ("recomend", "recommend"),
    ("embarass", "embarrass"),
    ("goverment", "government"),
    ("enviroment", "environment"),
    ("succesful", "successful"),
    ("sucessful", "successful"),
    ("occurence", "occurrence"),
    ("begining", "beginning"),
    ("buisness", "business"),
    ("tommor", "tomor"),
    ("tomorow", "tomorrow"),
    ("writting", "writing"),
    ("maintainance", "maintenance"),
    ("independant", "independent"),
    ("apparant", "apparent"),
    ("existance", "existence"),
    ("refering", "referring"),
    ("restaraunt", "restaurant"),
    ("similiar", "similar"),
    ("comming", "coming"),
    ("wierd", "weird"),
    ("untill", "until"),
    ("thier", "their"),
    ("freind", "friend"),
    ("diffrent", "different"),
];

pub fn fix_common_stem(lower: &str, lang: Lang) -> Option<String> {
    let table = match lang {
        Lang::Ru => RU_STEMS,
        Lang::Us => EN_STEMS,
        _ => return None,
    };
    for &(bad, good) in table {
        if let Some(rest) = lower.strip_prefix(bad) {
            let cand = format!("{good}{rest}");
            if lexicon::contains(lang, &cand) {
                return Some(cand);
            }
        }
    }
    None
}

/// Careful non-standard Russian single-word grammar fixes.
const GRAMMAR_SINGLE_RU: &[(&str, &str)] = &[
    ("хочем", "хотим"),
    ("хочете", "хотите"),
    ("хочут", "хотят"),
    ("ложить", "класть"),
    ("ложу", "кладу"),
    ("ложит", "кладет"),
    ("ложим", "кладем"),
    ("ложите", "кладите"),
    ("ложат", "кладут"),
    ("ложил", "клал"),
    ("ложила", "клала"),
    ("ложили", "клали"),
    ("поклал", "положил"),
    ("поклала", "положила"),
    ("покласть", "положить"),
    ("ездиют", "ездят"),
    ("бегит", "бежит"),
    ("текет", "течет"),
    ("пекет", "печет"),
    ("жгет", "жжет"),
    ("ехай", "езжай"),
    ("ехайте", "езжайте"),
    ("ихний", "их"),
    ("ихняя", "их"),
    ("ихнее", "их"),
    ("ихние", "их"),
    ("ихнего", "их"),
    ("ихней", "их"),
    ("ихних", "их"),
    ("ихнему", "их"),
    ("евоный", "его"),
    ("евонный", "его"),
    ("ейный", "её"),
    ("врятли", "вряд ли"),
    ("врядли", "вряд ли"),
];

pub fn fix_single_grammar(lower: &str, lang: Lang) -> Option<&'static str> {
    if lang != Lang::Ru {
        return None;
    }
    GRAMMAR_SINGLE_RU
        .iter()
        .find_map(|&(bad, good)| (bad == lower).then_some(good))
}

/// Two-word grammar fixes: "одеть куртку" -> "надеть куртку", "не разу" -> "ни разу", etc.
const ODET_FORMS: &[(&str, &str)] = &[
    ("одеть", "надеть"),
    ("одел", "надел"),
    ("одела", "надела"),
    ("одели", "надели"),
    ("одень", "надень"),
    ("оденьте", "наденьте"),
    ("одену", "надену"),
    ("оденешь", "наденешь"),
    ("оденет", "наденет"),
    ("оденем", "наденем"),
    ("оденете", "наденете"),
    ("оденут", "наденут"),
    ("одевать", "надевать"),
    ("одеваю", "надеваю"),
    ("одеваешь", "надеваешь"),
    ("одевает", "надевает"),
    ("одеваем", "надеваем"),
    ("одевают", "надевают"),
    ("одевал", "надевал"),
    ("одевала", "надевала"),
    ("одевали", "надевали"),
];

const CLOTHING_NOUNS: &[&str] = &[
    "куртку",
    "шапку",
    "пальто",
    "штаны",
    "джинсы",
    "платье",
    "носки",
    "футболку",
    "перчатки",
    "шарф",
    "кофту",
    "свитер",
    "рубашку",
    "ботинки",
    "кроссовки",
    "туфли",
    "сапоги",
    "очки",
    "маску",
    "костюм",
    "кольцо",
    "брюки",
    "юбку",
    "тапки",
    "тапочки",
    "шубу",
    "шорты",
    "пиджак",
    "галстук",
    "кепку",
    "шлем",
    "наушники",
    "часы",
    "форму",
    "плащ",
    "худи",
    "толстовку",
    "пижаму",
    "халат",
    "пуховик",
    "майку",
    "ремень",
    "жилет",
    "жилетку",
    "рюкзак",
    "капюшон",
    "линзы",
    "одежду",
    "обувь",
    "кеды",
    "блузку",
    "шляпу",
];

const GRAMMAR_PAIRS_RU: &[(&str, &str, &str)] = &[
    ("не", "разу", "ни разу"),
    ("более", "лучше", "лучше"),
    ("более", "хуже", "хуже"),
    ("иметь", "ввиду", "иметь в виду"),
    ("имею", "ввиду", "имею в виду"),
    ("имеешь", "ввиду", "имеешь в виду"),
    ("имеет", "ввиду", "имеет в виду"),
    ("имеете", "ввиду", "имеете в виду"),
    ("имел", "ввиду", "имел в виду"),
    ("имела", "ввиду", "имела в виду"),
    ("имели", "ввиду", "имели в виду"),
    ("имей", "ввиду", "имей в виду"),
    ("имейте", "ввиду", "имейте в виду"),
];

pub fn fix_pair_grammar(prev_raw: &str, curr_raw: &str) -> Option<String> {
    let p_low = prev_raw.to_lowercase();
    let c_low = curr_raw.to_lowercase();
    if CLOTHING_NOUNS.contains(&c_low.as_str()) {
        if let Some(&(_, nadet)) = ODET_FORMS.iter().find(|&&(o, _)| o == p_low) {
            return Some(format!("{} {}", match_case(prev_raw, nadet), curr_raw));
        }
    }
    for &(a, b, repl) in GRAMMAR_PAIRS_RU {
        if p_low == a && c_low == b {
            return Some(match_case(prev_raw, repl));
        }
    }
    None
}

/// Unambiguous hyphenated Russian compounds/particles typed with a space.
const HYPHEN_PAIRS: &[(&str, &str)] = &[
    ("кто", "то"),
    ("что", "то"),
    ("где", "то"),
    ("куда", "то"),
    ("откуда", "то"),
    ("когда", "то"),
    ("как", "то"),
    ("какой", "то"),
    ("какая", "то"),
    ("какое", "то"),
    ("какие", "то"),
    ("почему", "то"),
    ("зачем", "то"),
    ("чей", "то"),
    ("чья", "то"),
    ("кто", "нибудь"),
    ("что", "нибудь"),
    ("где", "нибудь"),
    ("куда", "нибудь"),
    ("когда", "нибудь"),
    ("как", "нибудь"),
    ("какой", "нибудь"),
    ("какая", "нибудь"),
    ("какое", "нибудь"),
    ("какие", "нибудь"),
    ("кто", "либо"),
    ("что", "либо"),
    ("где", "либо"),
    ("как", "либо"),
    ("кое", "кто"),
    ("кое", "что"),
    ("кое", "где"),
    ("кое", "как"),
    ("всё", "таки"),
    ("все", "таки"),
    ("во", "первых"),
    ("во", "вторых"),
    ("в", "третьих"),
    ("из", "за"),
    ("из", "под"),
    ("по", "русски"),
    ("по", "английски"),
    ("по", "немецки"),
    ("по", "французски"),
    ("по", "испански"),
    ("по", "видимому"),
    ("по", "прежнему"),
    ("по", "настоящему"),
];

pub fn fix_hyphen_pair(prev_raw: &str, curr_raw: &str) -> Option<String> {
    if curr_raw.chars().next().is_some_and(char::is_uppercase) {
        return None;
    }
    let p_low = prev_raw.to_lowercase();
    let c_low = curr_raw.to_lowercase();
    for &(a, b) in HYPHEN_PAIRS {
        if p_low == a && c_low == b {
            return Some(format!("{prev_raw}-{curr_raw}"));
        }
    }
    None
}

/// Function words that are virtually never typed twice intentionally.
const NO_REPEAT_WORDS: &[&str] = &[
    "и",
    "в",
    "на",
    "с",
    "к",
    "по",
    "за",
    "от",
    "из",
    "у",
    "о",
    "для",
    "но",
    "или",
    "если",
    "при",
    "до",
    "без",
    "под",
    "над",
    "про",
    "через",
    "об",
    "со",
    "во",
    "он",
    "она",
    "они",
    "мы",
    "вы",
    "ты",
    "я",
    "его",
    "ее",
    "её",
    "их",
    "это",
    "этот",
    "эта",
    "эти",
    "этого",
    "мне",
    "меня",
    "тебя",
    "тебе",
    "нас",
    "вас",
    "нам",
    "вам",
    "был",
    "была",
    "было",
    "были",
    "будет",
    "буду",
    "быть",
    "бы",
    "же",
    "ли",
    "чтобы",
    "потому",
    "который",
    "которая",
    "которые",
    "которое",
    "когда",
    "уже",
    "хочу",
    "может",
    "могу",
    "есть",
    "the",
    "a",
    "an",
    "to",
    "of",
    "in",
    "is",
    "and",
    "for",
    "with",
    "it",
    "this",
    "be",
    "are",
    "was",
    "at",
    "by",
    "from",
    "as",
    "or",
    "on",
    "you",
    "we",
    "they",
    "he",
    "she",
    "i",
    "my",
    "your",
    "will",
    "can",
    "if",
    "but",
];

pub fn is_accidental_duplicate(prev_raw: &str, curr_raw: &str) -> bool {
    let p_low = prev_raw.to_lowercase();
    let c_low = curr_raw.to_lowercase();
    p_low == c_low
        && !curr_raw.chars().next().is_some_and(char::is_uppercase)
        && NO_REPEAT_WORDS.contains(&c_low.as_str())
}

/// Attempts to split a glued lowercase word (e.g. "какдела" -> "как дела", "незнаю" -> "не знаю")
/// into two valid words in `lang`. Requires at least one half to be a frequent core word, the
/// other half to exist in the lexicon, and the split to be unique.
pub fn try_split_glued_word<FC, FK>(
    word: &str,
    lang: Lang,
    is_core: FC,
    is_known: FK,
) -> Option<String>
where
    FC: Fn(&str, Lang) -> bool,
    FK: Fn(&str, Lang) -> bool,
{
    let chars: Vec<char> = word.chars().collect();
    let len = chars.len();
    if !(6..=22).contains(&len) || !chars.iter().all(|c| lang.is_letter(*c)) {
        return None;
    }
    let lower = word.to_lowercase();
    let mut hits: Vec<(String, String)> = Vec::new();
    for (byte_idx, _) in lower.char_indices().skip(2) {
        let left = &lower[..byte_idx];
        let right = &lower[byte_idx..];
        let l_len = left.chars().count();
        let r_len = right.chars().count();
        if l_len < 2 || r_len < 3 {
            continue;
        }
        if l_len == 2 && r_len < 4 {
            continue;
        }
        let ok = (is_core(left, lang) && is_known(right, lang))
            || (l_len >= 3 && is_known(left, lang) && is_core(right, lang));
        if ok {
            hits.push((left.to_string(), right.to_string()));
        }
    }
    if hits.len() == 1 {
        let (l, r) = hits.pop().unwrap();
        let joined = format!("{l} {r}");
        return Some(match_case(word, &joined));
    }
    None
}
