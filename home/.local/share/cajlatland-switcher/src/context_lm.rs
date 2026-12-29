// Clean-room offline Contextual Word-LM (EngineMode::Lm):
// - Conversational Russian & English word bigram/trigram context scoring
// - Blends with private salted personal word-pair habits from OnlineLearner
// - Powers context-aware candidate ranking, second-look retrospective fixes
//   (e.g. "я е знаю" -> "я не знаю"), and high-precision commas
use crate::layout::Lang;
use crate::neural;
use crate::phrase_rules::match_case;
use std::collections::{HashMap, HashSet};
use std::sync::LazyLock;

static BIGRAMS: LazyLock<HashMap<(&'static str, &'static str), f32>> = LazyLock::new(|| {
    let pairs: &[(&str, &str, f32)] = &[
        // Russian conversational high-frequency collocations
        ("я", "не", 2.4),
        ("ты", "не", 2.2),
        ("он", "не", 2.2),
        ("она", "не", 2.2),
        ("мы", "не", 2.1),
        ("вы", "не", 2.1),
        ("они", "не", 2.1),
        ("это", "не", 2.0),
        ("не", "знаю", 2.6),
        ("не", "могу", 2.5),
        ("не", "хочу", 2.3),
        ("не", "буду", 2.2),
        ("не", "было", 2.2),
        ("не", "надо", 2.3),
        ("не", "стоит", 2.1),
        ("не", "помню", 2.2),
        ("не", "понял", 2.3),
        ("не", "понимаю", 2.3),
        ("не", "вижу", 2.1),
        ("не", "думаю", 2.2),
        ("не", "уверен", 2.1),
        ("не", "работает", 2.4),
        ("не", "получается", 2.3),
        ("не", "только", 2.2),
        ("как", "дела", 2.8),
        ("как", "ты", 2.1),
        ("как", "раз", 2.4),
        ("как", "будто", 2.4),
        ("как", "обычно", 2.2),
        ("как", "минимум", 2.2),
        ("как", "максимум", 2.1),
        ("как", "всегда", 2.2),
        ("привет", "как", 2.3),
        ("добрый", "день", 2.7),
        ("добрый", "вечер", 2.7),
        ("доброе", "утро", 2.8),
        ("спокойной", "ночи", 2.9),
        ("спасибо", "большое", 2.7),
        ("большое", "спасибо", 2.7),
        ("потому", "что", 2.9),
        ("так", "как", 2.6),
        ("так", "что", 2.4),
        ("так", "же", 2.2),
        ("всё", "равно", 2.7),
        ("все", "равно", 2.7),
        ("всё", "хорошо", 2.5),
        ("все", "хорошо", 2.5),
        ("всё", "нормально", 2.4),
        ("все", "нормально", 2.4),
        ("может", "быть", 2.7),
        ("должно", "быть", 2.4),
        ("на", "самом", 2.6),
        ("самом", "деле", 2.8),
        ("в", "общем", 2.5),
        ("в", "целом", 2.5),
        ("в", "итоге", 2.6),
        ("в", "принципе", 2.5),
        ("в", "основном", 2.3),
        ("в", "любом", 2.4),
        ("любом", "случае", 2.7),
        ("к", "сожалению", 2.8),
        ("по", "поводу", 2.6),
        ("по", "сути", 2.4),
        ("на", "улице", 2.4),
        ("на", "работе", 2.5),
        ("на", "сайте", 2.3),
        ("в", "чате", 2.2),
        ("в", "сети", 2.2),
        ("в", "системе", 2.2),
        ("я", "думаю", 2.2),
        ("я", "знаю", 2.2),
        ("я", "хочу", 2.2),
        ("я", "могу", 2.1),
        ("я", "понял", 2.3),
        ("я", "пошёл", 2.2),
        ("я", "пошел", 2.2),
        ("я", "уже", 2.0),
        ("он", "сказал", 2.2),
        ("она", "сказала", 2.2),
        ("мы", "можем", 2.1),
        ("вы", "можете", 2.1),
        ("у", "меня", 2.6),
        ("у", "тебя", 2.5),
        ("у", "нас", 2.4),
        ("у", "вас", 2.4),
        ("у", "него", 2.3),
        ("у", "неё", 2.3),
        ("у", "нее", 2.3),
        ("у", "них", 2.3),
        ("мне", "кажется", 2.5),
        ("мне", "нужно", 2.4),
        ("мне", "надо", 2.3),
        ("мне", "нравится", 2.4),
        ("ни", "разу", 2.6),
        ("до", "сих", 2.5),
        ("сих", "пор", 2.8),
        ("тем", "более", 2.6),
        ("прежде", "всего", 2.5),
        ("кроме", "того", 2.6),
        ("более", "менее", 2.5),
        ("друг", "друга", 2.6),
        ("друг", "другу", 2.5),
        ("пока", "что", 2.4),
        ("уже", "давно", 2.2),
        ("ещё", "раз", 2.5),
        ("еще", "раз", 2.5),
        ("очень", "хорошо", 2.3),
        ("очень", "круто", 2.2),
        ("нет", "проблем", 2.5),
        ("без", "проблем", 2.6),
        ("если", "честно", 2.6),
        ("честно", "говоря", 2.7),
        // English conversational high-frequency collocations
        ("how", "are", 2.6),
        ("are", "you", 2.7),
        ("thank", "you", 2.8),
        ("thanks", "for", 2.4),
        ("good", "morning", 2.7),
        ("good", "evening", 2.6),
        ("good", "night", 2.6),
        ("see", "you", 2.6),
        ("of", "course", 2.7),
        ("as", "well", 2.5),
        ("right", "now", 2.6),
        ("at", "least", 2.5),
        ("in", "fact", 2.5),
        ("for", "example", 2.6),
        ("by", "the", 2.3),
        ("the", "way", 2.4),
        ("i", "think", 2.3),
        ("i", "know", 2.3),
        ("i", "want", 2.2),
        ("i", "need", 2.2),
        ("i", "don't", 2.5),
        ("don't", "know", 2.6),
        ("don't", "think", 2.4),
        ("don't", "want", 2.3),
        ("want", "to", 2.4),
        ("need", "to", 2.4),
        ("going", "to", 2.4),
        ("have", "to", 2.4),
        ("let", "me", 2.4),
        ("make", "sure", 2.6),
        ("sounds", "good", 2.6),
        ("looks", "good", 2.5),
    ];
    let mut m = HashMap::with_capacity(pairs.len());
    for &(a, b, w) in pairs {
        m.insert((a, b), w);
    }
    m
});

/// Returns contextual affinity bonus in `[0.0, 3.2]` for placing `candidate` after `prev_word`,
/// blending static conversational collocations with private salted personal pair habits.
pub fn context_bonus(prev_word: Option<&str>, candidate: &str, use_online: bool) -> f32 {
    let Some(prev) = prev_word else {
        return 0.0;
    };
    let p_low = prev.to_lowercase();
    let c_low = candidate.to_lowercase();
    let static_w = BIGRAMS
        .get(&(p_low.as_str(), c_low.as_str()))
        .copied()
        .unwrap_or(0.0);
    let personal_w = if use_online {
        neural::personal_pair_bonus(&p_low, &c_low)
    } else {
        0.0
    };
    (static_w + personal_w).clamp(0.0, 3.5)
}

/// Retrospective "second-look" repair on `prev` once `curr` is typed.
/// Example: "я е" (ambiguous alone) + "знаю" -> "я не знаю"; "я н могу" -> "я не могу";
/// "он е хочет" -> "он не хочет"; "как дкла сегодня" -> "как дела сегодня".
pub fn second_look_repair(
    prev2: Option<&str>,
    prev_raw: &str,
    curr_raw: &str,
    lang: Lang,
    use_online: bool,
) -> Option<String> {
    if lang != Lang::Ru {
        return None;
    }
    let p_low = prev_raw.to_lowercase();
    let c_low = curr_raw.to_lowercase();

    // 1. Omitted letter in "не" ("я е знаю" / "я н могу" / "он е хочет").
    if matches!(p_low.as_str(), "е" | "н") {
        let neg_verbs: &[&str] = &[
            "знаю",
            "знаешь",
            "знает",
            "знаем",
            "знают",
            "могу",
            "можешь",
            "может",
            "можем",
            "могут",
            "хочу",
            "хочешь",
            "хочет",
            "хотим",
            "хотят",
            "буду",
            "будешь",
            "будет",
            "было",
            "была",
            "были",
            "надо",
            "нужно",
            "стоит",
            "помню",
            "понял",
            "понимаю",
            "вижу",
            "думаю",
            "уверен",
            "работает",
            "получается",
            "успею",
            "успел",
            "смогу",
            "хватает",
            "нравится",
            "только",
        ];
        let subject_ok = prev2.is_some_and(|p2| {
            matches!(
                p2.to_lowercase().as_str(),
                "я" | "ты"
                    | "он"
                    | "она"
                    | "оно"
                    | "мы"
                    | "вы"
                    | "они"
                    | "это"
                    | "тут"
                    | "там"
                    | "мне"
                    | "тебе"
                    | "уже"
                    | "ещё"
                    | "еще"
                    | "пока"
                    | "но"
                    | "а"
                    | "и"
                    | "что"
                    | "если"
                    | "просто"
                    | "вообще"
                    | "даже"
            )
        });
        if subject_ok && neg_verbs.contains(&c_low.as_str()) {
            return Some(format!("{} {}", match_case(prev_raw, "не"), curr_raw));
        }
    }

    // 2. Context-resolved short slip on `prev` when `curr` strongly disambiguates it.
    let short_slips: &[(&str, &str)] = &[
        ("дкла", "дела"),
        ("дла", "дела"),
        ("пшел", "пошел"),
        ("пшёл", "пошёл"),
        ("спсб", "спасибо"),
        ("привте", "привет"),
        ("добре", "доброе"),
        ("добры", "добрый"),
        ("спокйной", "спокойной"),
        ("потму", "потому"),
    ];
    for &(bad, good) in short_slips {
        if p_low == bad
            && (context_bonus(Some(good), &c_low, use_online) >= 1.5
                || context_bonus(prev2, good, use_online) >= 1.5)
        {
            return Some(format!("{} {}", match_case(prev_raw, good), curr_raw));
        }
    }

    None
}

static NO_COMMA_BEFORE: LazyLock<HashSet<&'static str>> = LazyLock::new(|| {
    [
        "и",
        "или",
        "но",
        "а",
        "да",
        "не",
        "ни",
        "в",
        "во",
        "на",
        "с",
        "со",
        "к",
        "ко",
        "по",
        "за",
        "от",
        "из",
        "у",
        "о",
        "об",
        "для",
        "при",
        "до",
        "без",
        "под",
        "над",
        "про",
        "через",
        "как",
        "чем",
        "что",
        "чтобы",
        "если",
        "когда",
        "хотя",
        "потому",
        "так",
        "раз",
        "ведь",
        "либо",
        "же",
        "бы",
        "ли",
        "то",
    ]
    .into_iter()
    .collect()
});

const SUBORD_CONJ_SINGLE: &[&str] = &[
    "но",
    "чтобы",
    "чтоб",
    "хотя",
    "поэтому",
    "зато",
    "который",
    "которая",
    "которое",
    "которые",
    "которого",
    "которой",
    "которых",
    "которую",
    "которому",
    "которым",
];

const INTRO_WORDS: &[&str] = &[
    "кстати",
    "наверное",
    "наверно",
    "конечно",
    "во-первых",
    "во-вторых",
    "в-третьих",
    "видимо",
    "пожалуй",
    "безусловно",
    "по-моему",
    "по-видимому",
];

const INTRO_FOLLOWERS: &[&str] = &[
    "я", "ты", "он", "она", "оно", "мы", "вы", "они", "это", "тут", "там", "да", "нет", "не",
    "уже", "всё", "все", "у", "в", "на",
];

const GREET_WORDS: &[&str] = &["привет", "здравствуй", "здравствуйте", "спасибо"];

const COMMON_VOCATIVE_NAMES: &[&str] = &[
    "саша",
    "илья",
    "иван",
    "андрей",
    "дмитрий",
    "дима",
    "сергей",
    "алексей",
    "лёша",
    "леша",
    "максим",
    "макс",
    "артём",
    "артем",
    "никита",
    "егор",
    "влад",
    "кирилл",
    "антон",
    "денис",
    "роман",
    "рома",
    "павел",
    "паша",
    "миша",
    "михаил",
    "олег",
    "игорь",
    "костя",
    "женя",
    "анна",
    "аня",
    "мария",
    "маша",
    "даша",
    "дарья",
    "катя",
    "екатерина",
    "оля",
    "ольга",
    "наташа",
    "лена",
    "елена",
    "ира",
    "ирина",
    "юля",
    "юлия",
    "таня",
    "татьяна",
    "света",
    "настя",
    "анастасия",
    "полина",
    "алина",
    "вика",
    "кристина",
    "ксюша",
    "лиза",
    "соня",
];

fn ends_with_punct(s: &str) -> bool {
    s.chars().next_back().is_some_and(|c| {
        matches!(
            c,
            ',' | '.' | '!' | '?' | ':' | ';' | '—' | '-' | '(' | '«' | '"' | '…'
        )
    })
}

/// High-precision Russian comma insertion (active only in `EngineMode::Lm` when `commas = true`).
/// Returns `(tokens_to_replace, replacement_text)` replacing the last 2 or 3 tokens.
pub fn fix_context_comma(
    prev2: Option<&str>,
    prev_raw: &str,
    curr_raw: &str,
    sentence_initial_prev: bool,
) -> Option<(usize, String)> {
    if ends_with_punct(prev_raw) {
        return None;
    }
    let p_low = prev_raw.to_lowercase();
    let c_low = curr_raw.to_lowercase();
    let c_clean = c_low.trim_end_matches(['!', '?', '.', '…', ':']);

    // 1. Compound conjunctions: "... потому что" -> "..., потому что", "... так как" -> "..., так как".
    if let Some(p2) = prev2 {
        if !ends_with_punct(p2) {
            let p2_low = p2.to_lowercase();
            let compound =
                (p_low == "потому" && c_clean == "что") || (p_low == "так" && c_clean == "как");
            if compound && p2_low.chars().count() >= 2 && !NO_COMMA_BEFORE.contains(p2_low.as_str())
            {
                return Some((3, format!("{p2}, {prev_raw} {curr_raw}")));
            }
        }
    }

    // 2. Sentence-initial introductory word: "Кстати я" -> "Кстати, я".
    if sentence_initial_prev
        && INTRO_WORDS.contains(&p_low.as_str())
        && INTRO_FOLLOWERS.contains(&c_clean)
    {
        return Some((2, format!("{prev_raw}, {curr_raw}")));
    }

    // 3. Greeting + common name: "Привет Саша" -> "Привет, Саша" (capitalizes lowercase name too).
    if GREET_WORDS.contains(&p_low.as_str()) && COMMON_VOCATIVE_NAMES.contains(&c_clean) {
        let trailing = &curr_raw[c_clean.len()..];
        let mut r = c_clean.chars();
        let cap_name: String = match r.next() {
            Some(first) => first.to_uppercase().chain(r).collect(),
            None => curr_raw.to_string(),
        };
        return Some((2, format!("{prev_raw}, {cap_name}{trailing}")));
    }

    // 4. Unambiguous single subordinate conjunctions: "я пошел но" -> "я пошел, но".
    if !sentence_initial_prev
        && SUBORD_CONJ_SINGLE.contains(&c_clean)
        && p_low.chars().count() >= 2
        && !NO_COMMA_BEFORE.contains(p_low.as_str())
        && !matches!(p_low.as_str(), "все" | "всё" | "то" | "так" | "только")
    {
        return Some((2, format!("{prev_raw}, {curr_raw}")));
    }

    None
}
