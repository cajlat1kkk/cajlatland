use cajlatland_switcher::{Engine, EngineMode, Lang, Options};
use std::ffi::{c_char, CStr, CString};

extern "C" {
    fn cs_warmup();
    fn cs_set_pair(primary: *const c_char, secondary: *const c_char);
    fn cs_correct_phrase(
        phrase: *const c_char,
        flags: u32,
        replace_bytes: *mut usize,
        kind: *mut u32,
        dest: *mut u8,
        cap: usize,
    ) -> bool;
    fn cs_correct_phrase_ex(
        phrase: *const c_char,
        flags: u32,
        active_slot: u32,
        replace_bytes: *mut usize,
        kind: *mut u32,
        target_layout: *mut u8,
        target_cap: usize,
        dest: *mut u8,
        cap: usize,
    ) -> bool;
    fn cs_convert_ex(
        input: *const c_char,
        active_slot: u32,
        target_layout: *mut u8,
        target_cap: usize,
        dest: *mut u8,
        cap: usize,
    ) -> bool;
}

#[test]
fn acceptance() {
    let e = Engine::new(Options::default());
    for (s, t) in [
        ("ghbdtn", "привет"),
        ("руддщ", "hello"),
        ("rfr ltkf", "как дела"),
        ("цщкдв", "world"),
        ("vjkjrj", "молоко"),
        ("Ghbdtn!", "Привет!"),
        ("Z jxtym k.,k. Linux", "Я очень люблю Linux"),
        (
            "привте здраствуйте teh helo recieve thier",
            "привет здравствуйте the hello receive their",
        ),
        ("  ghbdtn,\tруддщ!\n", "  привет,\thello!\n"),
    ] {
        assert_eq!(e.correct(s), t);
        assert_eq!(e.correct(t), t);
    }
}

#[test]
fn protected() {
    let mut e = Engine::new(Options::default());
    e.exclude("ghbdtn");
    for s in [
        "GitHub ghbdtn XJG",
        "https://site/ghbdtn a@ghbdtn.ru 10.0.0.1 /tmp/ghbdtn",
        "sudo echo руддщ",
        "git commit -m ghbdtn",
        "`ghbdtn`",
        "world HELLO ssh qzmx",
    ] {
        assert_eq!(e.correct(s), s);
    }
}

#[test]
fn controls() {
    let e = Engine::new(Options {
        typos: false,
        ..Default::default()
    });
    assert_eq!(e.correct("ghbdtn teh"), "привет teh");
    let e = Engine::new(Options {
        layout: false,
        ..Default::default()
    });
    assert_eq!(e.correct("ghbdtn teh"), "ghbdtn the");
    let e = Engine::new(Options {
        threshold: 1.0,
        ..Default::default()
    });
    assert_eq!(e.correct("ghbdtn teh"), "ghbdtn teh");
}

#[test]
fn fix_unambiguous_transposition_and_preserve_case() {
    let e = Engine::new(Options::default());
    assert_eq!(e.correct("Клавиатуар"), "Клавиатура");
    assert_eq!(e.correct("клавиатура"), "клавиатура");
}

#[test]
fn spelling_model_handles_unlisted_errors_and_respects_controls() {
    let model = Engine::new(Options::default());
    for (input, expected) in [
        ("Исправлние", "Исправление"),
        ("рабоота", "работа"),
        ("ghbdnt", "привет"),
        ("keybooard", "keyboard"),
        ("неккоректно написаное", "некорректно написанное"),
        ("Настройки", "Настройки"),
        ("ghbdtn@example.org", "ghbdtn@example.org"),
    ] {
        assert_eq!(model.correct(input), expected);
    }
    let layout_only = Engine::new(Options {
        typos: false,
        ..Default::default()
    });
    assert_eq!(layout_only.correct("рабоота ghbdtn"), "рабоота привет");
}

#[test]
fn russian_inflections_and_punctuation_letters_in_wrong_layout() {
    let e = Engine::new(Options::default());
    for (input, expected) in [
        ("hf,jnf.", "работаю"),
        ("hf,jnftim", "работаешь"),
        ("vfibyjq", "машиной"),
        ("cltkfk", "сделал"),
        ("yfgbcfk", "написал"),
        ("gjcvjnh.", "посмотрю"),
        ("[jhjituj", "хорошего"),
        ("ghbdtnf", "привета"),
        ("k.,k.", "люблю"),
        (";bpym", "жизнь"),
        ("xnj,s", "чтобы"),
        ("pyf.", "знаю"),
        ("ltkftim", "делаешь"),
        ("ctqxfc", "сейчас"),
        ("gjnjve", "потому"),
        ("ghjcnj", "просто"),
        ("d[jl", "вход"),
        ("c]tcnm", "съесть"),
        ("~;br", "Ёжик"),
        ("`;br", "ёжик"),
        ("`krf", "ёлка"),
        ("'nj", "это"),
        ("\"nj", "Это"),
        (":bpym", "Жизнь"),
        ("<hfn", "Брат"),
        ("{jhjij", "Хорошо"),
        ("xnj-nj", "что-то"),
        ("rfr-yb,elm", "как-нибудь"),
        ("gj-vjtve", "по-моему"),
        ("bp-pf", "из-за"),
        ("rfrjq-nj", "какой-то"),
        ("ult", "где"),
        (";t", "же"),
        (",s", "бы"),
        ("e;", "уж"),
        ("gk.c", "плюс"),
        ("vfybr.h", "маникюр"),
        ("rh.rb", "крюки"),
        ("nh.rb", "трюки"),
        ("dtk.h", "велюр"),
    ] {
        assert_eq!(e.correct(input), expected, "input={input}");
        assert_eq!(e.correct(expected), expected, "idempotent={expected}");
    }
}

#[test]
fn english_inflections_and_common_words_in_wrong_layout() {
    let e = Engine::new(Options::default());
    for (input, expected) in [
        ("цщклштп", "working"),
        ("цщклув", "worked"),
        ("фзздуы", "apples"),
        ("кгттштп", "running"),
        ("руддщ", "hello"),
        ("цщкдв", "world"),
        ("ьуыыфпу", "message"),
        ("ыуеештпы", "settings"),
        ("нщг", "you"),
        ("еру", "the"),
        ("фтв", "and"),
        ("ащк", "for"),
        ("тще", "not"),
        ("цфы", "was"),
        ("сфт", "can"),
        ("рщц", "how"),
        ("црн", "why"),
        ("црщ", "who"),
        ("щге", "out"),
        ("пуе", "get"),
        ("ыуе", "set"),
        ("туц", "new"),
        ("тщц", "now"),
        ("Цщкдв", "World"),
        ("Руддщ", "Hello"),
    ] {
        assert_eq!(e.correct(input), expected, "input={input}");
        assert_eq!(e.correct(expected), expected, "idempotent={expected}");
    }
}

#[test]
fn oov_and_slang_in_wrong_layout_via_ngram_model() {
    let e = Engine::new(Options::default());
    for (input, expected) in [
        ("ghbdtnbr", "приветик"),
        ("rhfcfdxbr", "красавчик"),
        ("ytgthtrk.xftncz", "непереключается"),
    ] {
        assert_eq!(e.correct(input), expected, "oov input={input}");
    }
}

#[test]
fn phrase_lookback_with_short_words() {
    let e = Engine::new(Options::default());
    for (input, expected) in [
        ("z yt pyf.", "я не знаю"),
        ("d ljvt", "в доме"),
        ("yf hf,jnt", "на работе"),
        ("lf ghbdtn", "да привет"),
        ("f xnj", "а что"),
        ("b dct", "и все"),
        ("Z jxtym k.,k. Linux", "Я очень люблю Linux"),
        ("ш фь цщклштп", "i am working"),
        ("ещ еуые", "to test"),
        ("шт еру цщкдв", "in the world"),
        // Negative lookback boundaries: valid source words before a switched token stay untouched.
        ("I want ghbdtn", "I want привет"),
        ("ok ghbdtn", "ok привет"),
        ("in ghbdtn", "in привет"),
        ("to be ghbdtn", "to be привет"),
    ] {
        assert_eq!(e.correct(input), expected, "phrase={input}");
        assert_eq!(e.correct(expected), expected, "idempotent={expected}");
    }
}

#[test]
fn trailing_punctuation_handling() {
    let e = Engine::new(Options::default());
    for (input, expected) in [
        ("Ghbdtn!", "Привет!"),
        ("Ghbdtn,", "Привет,"),
        ("ghbdtn.", "привет."),
        ("k.,k..", "люблю."),
        ("pyf.!", "знаю!"),
        ("руддщ!", "hello!"),
        ("руддщ.", "hello."),
        ("руддщ,", "hello,"),
        ("net.", "net."),
        ("tot,", "tot,"),
        ("working!", "working!"),
        ("it.", "it."),
    ] {
        assert_eq!(e.correct(input), expected, "punct input={input}");
    }
}

#[test]
fn zero_false_positives_corpus() {
    let e = Engine::new(Options::default());
    // Valid English words (including cross-layout traps) and short IT abbreviations.
    for word in [
        "tot", "net", "pot", "bar", "cat", "dog", "git", "fix", "log", "run", "set", "get", "let",
        "var", "app", "dev", "pro", "top", "bot", "dot", "hot", "not", "lot", "got", "put", "red",
        "add", "ok", "yt", "js", "ts", "rs", "py", "go", "ui", "ux", "db", "id", "ip", "pr", "ci",
        "cd", "os", "vm", "ai", "ml", "buf", "cfg", "req", "res", "ptr", "ctx", "env", "arg",
        "opt", "dst", "src", "tmp", "dir",
    ] {
        assert_eq!(e.correct(word), word, "false positive EN: {word}");
    }

    // Valid Russian inflections and ё/е variants must NEVER be typo-mangled or switched.
    for word in [
        "работаю",
        "работаешь",
        "делаешь",
        "машиной",
        "написал",
        "сделал",
        "посмотрю",
        "хорошего",
        "красивого",
        "приложением",
        "раскладкой",
        "настройками",
        "переключается",
        "ещё",
        "еще",
        "всё",
        "все",
        "ёжик",
        "ежик",
        "идёт",
        "идет",
        "живёт",
        "живет",
        "чёрный",
        "черный",
    ] {
        assert_eq!(e.correct(word), word, "false positive RU: {word}");
    }

    // Tech, code identifiers, slang, URLs, domains, filenames, acronyms, keyboard mashes.
    for token in [
        "camelCase",
        "snake_case",
        "PascalCase",
        "GitHub",
        "Hyprland",
        "Wayland",
        "Arch",
        "CachyOS",
        "iPhone",
        "macOS",
        "HTTP",
        "JSON",
        "HTML",
        "API",
        "SSH",
        "VPN",
        "XJG",
        "HELLO",
        "main.rs",
        "main.c",
        "runtime.h",
        "app.rb",
        "config.json",
        "example.com",
        "site.ru",
        "https://site/ghbdtn",
        "user@mail.ru",
        "v2",
        "utf8",
        "mp3",
        "кринж",
        "вайб",
        "рофл",
        "кекв",
        "винда",
        "деплой",
        "коммит",
        "рефакторинг",
        "lol",
        "lmao",
        "btw",
        "tbh",
        "idk",
        "nvim",
        "waybar",
        "pacman",
        "hyprctl",
        "asdf",
        "qwerty",
        "qzmx",
        "foobar",
    ] {
        assert_eq!(e.correct(token), token, "false positive protected: {token}");
    }

    // Standalone short words must remain untouched.
    for short in [
        "z", "b", "d", "yt", "yf", "ok", "in", "to", "on", "no", "go", "js", "ts",
    ] {
        assert_eq!(e.correct(short), short, "false positive short: {short}");
    }
}

#[test]
fn c_abi_correct_phrase_works() {
    unsafe {
        cs_warmup();

        // Phrase lookback: "z yt pyf." -> "я не знаю" (layout kind = 1)
        let input = CString::new("z yt pyf.").unwrap();
        let mut replace_bytes = 0usize;
        let mut kind = 0u32;
        let mut buf = [0u8; 128];
        let ok = cs_correct_phrase(
            input.as_ptr(),
            3,
            &mut replace_bytes,
            &mut kind,
            buf.as_mut_ptr(),
            buf.len(),
        );
        assert!(ok);
        assert_eq!(replace_bytes, "z yt pyf.".len());
        assert_eq!(kind, 1);
        let out = CStr::from_ptr(buf.as_ptr() as *const c_char)
            .to_str()
            .unwrap();
        assert_eq!(out, "я не знаю");

        // Partial trailing phrase: "hello z yt pyf." replaces only "z yt pyf."
        let input2 = CString::new("hello z yt pyf.").unwrap();
        let mut rep2 = 0usize;
        let mut kind2 = 0u32;
        let ok2 = cs_correct_phrase(
            input2.as_ptr(),
            3,
            &mut rep2,
            &mut kind2,
            buf.as_mut_ptr(),
            buf.len(),
        );
        assert!(ok2);
        assert_eq!(rep2, "z yt pyf.".len());
        assert_eq!(kind2, 1);
        let out2 = CStr::from_ptr(buf.as_ptr() as *const c_char)
            .to_str()
            .unwrap();
        assert_eq!(out2, "я не знаю");

        // Pure typo returns kind = 2
        let input3 = CString::new("привте").unwrap();
        let mut rep3 = 0usize;
        let mut kind3 = 0u32;
        let ok3 = cs_correct_phrase(
            input3.as_ptr(),
            3,
            &mut rep3,
            &mut kind3,
            buf.as_mut_ptr(),
            buf.len(),
        );
        assert!(ok3);
        assert_eq!(rep3, "привте".len());
        assert_eq!(kind3, 2);
        let out3 = CStr::from_ptr(buf.as_ptr() as *const c_char)
            .to_str()
            .unwrap();
        assert_eq!(out3, "привет");

        // Layout + typo returns kind = 3
        let input4 = CString::new("ghbdnt").unwrap();
        let mut rep4 = 0usize;
        let mut kind4 = 0u32;
        let ok4 = cs_correct_phrase(
            input4.as_ptr(),
            3,
            &mut rep4,
            &mut kind4,
            buf.as_mut_ptr(),
            buf.len(),
        );
        assert!(ok4);
        assert_eq!(rep4, "ghbdnt".len());
        assert_eq!(kind4, 3);
        let out4 = CStr::from_ptr(buf.as_ptr() as *const c_char)
            .to_str()
            .unwrap();
        assert_eq!(out4, "привет");

        // Standalone short word returns false
        let input5 = CString::new("yt").unwrap();
        let ok5 = cs_correct_phrase(
            input5.as_ptr(),
            3,
            &mut rep4,
            &mut kind4,
            buf.as_mut_ptr(),
            buf.len(),
        );
        assert!(!ok5);

        // One-shot RU->EN phrase lookback: "шт еру цщкдв" -> "in the world"
        let input6 = CString::new("шт еру цщкдв").unwrap();
        let mut rep6 = 0usize;
        let mut kind6 = 0u32;
        let ok6 = cs_correct_phrase(
            input6.as_ptr(),
            3,
            &mut rep6,
            &mut kind6,
            buf.as_mut_ptr(),
            buf.len(),
        );
        assert!(ok6);
        assert_eq!(rep6, "шт еру цщкдв".len());
        assert_eq!(kind6, 1);
        let out6 = CStr::from_ptr(buf.as_ptr() as *const c_char)
            .to_str()
            .unwrap();
        assert_eq!(out6, "in the world");

        // Dynamic pair switching via C ABI: US <-> DE
        let p_us = CString::new("us").unwrap();
        let p_de = CString::new("de").unwrap();
        let p_ru = CString::new("ru").unwrap();
        cs_set_pair(p_us.as_ptr(), p_de.as_ptr());

        let mut tgt = [0u8; 16];
        let in_de = CString::new("k;nnen").unwrap();
        let mut rep_de = 0usize;
        let mut kind_de = 0u32;
        assert!(cs_correct_phrase_ex(
            in_de.as_ptr(),
            3,
            0,
            &mut rep_de,
            &mut kind_de,
            tgt.as_mut_ptr(),
            tgt.len(),
            buf.as_mut_ptr(),
            buf.len(),
        ));
        assert_eq!(
            CStr::from_ptr(buf.as_ptr() as *const c_char)
                .to_str()
                .unwrap(),
            "können"
        );
        assert_eq!(
            CStr::from_ptr(tgt.as_ptr() as *const c_char)
                .to_str()
                .unwrap(),
            "de"
        );

        let in_conv = CString::new("yeit").unwrap();
        assert!(cs_convert_ex(
            in_conv.as_ptr(),
            0,
            tgt.as_mut_ptr(),
            tgt.len(),
            buf.as_mut_ptr(),
            buf.len(),
        ));
        assert_eq!(
            CStr::from_ptr(buf.as_ptr() as *const c_char)
                .to_str()
                .unwrap(),
            "zeit"
        );
        assert_eq!(
            CStr::from_ptr(tgt.as_ptr() as *const c_char)
                .to_str()
                .unwrap(),
            "de"
        );

        // Restore default US <-> RU pair
        cs_set_pair(p_us.as_ptr(), p_ru.as_ptr());
    }
}

#[test]
fn multilingual_pairs_work_without_false_positives() {
    // 1. US <-> DE (English <-> German)
    let de_eng = Engine::new(Options {
        primary: Lang::Us,
        secondary: Lang::De,
        ..Options::default()
    });
    for (bad, good) in [
        ("k;nnen", "können"),
        ("[ber", "über"),
        ("stra-e", "straße"),
        ("yeit", "zeit"),
        ("m'dchen", "mädchen"),
        ("f[r", "für"),
        ("sch;n", "schön"),
        ("yur[ck", "zurück"),
        ("zou", "you"),
        ("zes", "yes"),
        ("szstem", "system"),
        ("pzthon", "python"),
    ] {
        assert_eq!(de_eng.correct(bad), good, "US<->DE failed for {bad}");
    }
    for ok in [
        "hello", "world", "hallo", "danke", "zeit", "können", "über", "straße", "you", "system",
    ] {
        assert_eq!(de_eng.correct(ok), ok, "US<->DE false positive for {ok}");
    }

    // 2. US <-> FR (English <-> French)
    let fr_eng = Engine::new(Options {
        primary: Lang::Us,
        secondary: Lang::Fr,
        ..Options::default()
    });
    for (bad, good) in [
        (";erci", "merci"),
        ("qvec", "avec"),
        (";qison", "maison"),
        ("frqn9qis", "français"),
        ("d2j0", "déjà"),
        ("2cole", "école"),
        ("tr7s", "très"),
        ("zorld", "world"),
        (",qke", "make"),
        ("zqter", "water"),
    ] {
        assert_eq!(fr_eng.correct(bad), good, "US<->FR failed for {bad}");
    }
    for ok in [
        "hello",
        "world",
        "bonjour",
        "merci",
        "avec",
        "français",
        "déjà",
        "v2",
        "mp3",
    ] {
        assert_eq!(fr_eng.correct(ok), ok, "US<->FR false positive for {ok}");
    }

    // 3. US <-> ES (English <-> Spanish)
    let es_eng = Engine::new(Options {
        primary: Lang::Us,
        secondary: Lang::Es,
        ..Options::default()
    });
    for (bad, good) in [
        ("espa;ol", "español"),
        ("ma;ana", "mañana"),
        ("ni;o", "niño"),
        ("se;or", "señor"),
        ("peque;o", "pequeño"),
        ("a;o", "año"),
    ] {
        assert_eq!(es_eng.correct(bad), good, "US<->ES failed for {bad}");
    }
    for ok in [
        "hello", "world", "hola", "gracias", "español", "mañana", "niño",
    ] {
        assert_eq!(es_eng.correct(ok), ok, "US<->ES false positive for {ok}");
    }

    // 4. DE <-> RU and FR <-> RU and FR <-> DE
    let de_ru = Engine::new(Options {
        primary: Lang::De,
        secondary: Lang::Ru,
        ..Options::default()
    });
    assert_eq!(de_ru.correct("ghbdtn"), "привет");
    assert_eq!(de_ru.correct("рфддщ"), "hallo");

    let fr_ru = Engine::new(Options {
        primary: Lang::Fr,
        secondary: Lang::Ru,
        ..Options::default()
    });
    assert_eq!(fr_ru.correct("ghbdtn"), "привет");
    assert_eq!(fr_ru.correct("ищтощгк"), "bonjour");

    let fr_de = Engine::new(Options {
        primary: Lang::Fr,
        secondary: Lang::De,
        ..Options::default()
    });
    assert_eq!(fr_de.correct("hqllo"), "hallo");
    assert_eq!(fr_de.correct("dqnke"), "danke");
}

#[test]
fn utf8_boundary_prefixes_never_panic() {
    let e = Engine::new(Options::default());
    let samples = [
        "Пло[j",
        "'как",
        ",привет",
        "!привет",
        "(кто",
        "-почему",
        "«привет»",
        "—привет",
        "😀привет",
    ];
    let mut buf = [0u8; 256];
    for s in samples {
        let _ = e.correct(s);
        let _ = e.correct_phrase(s, Options::default());
        let cstr = CString::new(s).unwrap();
        let mut rb = 0usize;
        let mut kind = 0u32;
        unsafe {
            let _ = cs_correct_phrase(
                cstr.as_ptr(),
                3,
                &mut rb,
                &mut kind,
                buf.as_mut_ptr(),
                buf.len(),
            );
        }
    }
}

#[test]
fn ai_morphology_endings_and_formulations() {
    let e = Engine::new(Options::default());

    // Borrowed-stem neologisms with productive Russian endings in wrong layout.
    for (bad, good) in [
        ("pfltgkjbkb", "задеплоили"),
        ("crhbyijnbnm", "скриншотить"),
        ("gjabrcbim", "пофиксишь"),
    ] {
        assert_eq!(
            e.correct(bad),
            good,
            "AI morphology switch failed for {bad}"
        );
    }

    // Ending & vowel-confusion typos in longer Russian words.
    for (bad, good) in [
        ("оканчания", "окончания"),
        ("пожалуста", "пожалуйста"),
        ("приветсвую", "приветствую"),
    ] {
        assert_eq!(
            e.correct(bad),
            good,
            "AI ending/typo repair failed for {bad}"
        );
    }

    // Valid Russian neologisms & inflections must NEVER be broken.
    for valid in [
        "задеплоили",
        "скриншотить",
        "пофиксишь",
        "вайбишь",
        "рефакторим",
        "окончаниями",
    ] {
        assert_eq!(e.correct(valid), valid, "AI false positive on {valid}");
    }
}

#[test]
fn user_dictionary_overrides_and_keeps() {
    let mut e = Engine::new(Options::default());
    e.exclude("ghbdtn");
    e.add_replacement("спс", "спасибо");
    e.add_replacement("myalias", "привет");

    assert_eq!(e.correct("ghbdtn"), "ghbdtn");
    assert_eq!(e.correct("спс"), "спасибо");
    assert_eq!(e.correct("Спс!"), "Спасибо!");
    assert_eq!(e.correct("myalias"), "привет");
}

#[test]
fn keyboard_geometry_phonetics_and_combined_layout_typo() {
    let e = Engine::new(Options::default());
    for (bad, good) in [
        ("ghtdtn", "привет"),
        ("ghbdn", "привет"),
        ("рудщ", "hello"),
        ("прмвте", "привет"),
        ("програмирование", "программирование"),
    ] {
        assert_eq!(e.correct(bad), good, "geometry/typo failed for {bad}");
    }
}

#[test]
fn mixed_layout_and_caps_slips_without_breaking_brands() {
    let e = Engine::new(Options::default());
    for (bad, good) in [
        ("поlтвердите", "подтвердите"),
        ("Cовместимость", "Совместимость"),
        ("приdtn", "привет"),
        ("приvtn", "примет"),
        ("ПРивет", "Привет"),
        ("пРИВЕТ", "Привет"),
    ] {
        assert_eq!(e.correct(bad), good, "mixed/caps failed for {bad}");
    }

    // Ambiguous homoglyph/physical ("Pабота" -> Работа vs Забота) and brands must stay untouched.
    for keep in ["Pабота", "iPhone", "iPad", "macOS", "СПб", "PCs"] {
        assert_eq!(e.correct(keep), keep, "false positive on {keep}");
    }

    // Toggle off mixed_caps disables both mixed layout and caps fixes.
    let no_mc = Engine::new(Options {
        mixed_caps: false,
        ..Options::default()
    });
    assert_eq!(no_mc.correct("поlтвердите"), "поlтвердите");
    assert_eq!(no_mc.correct("ПРивет"), "ПРивет");
}

#[test]
fn productive_stem_orthography_preserves_endings() {
    let e = Engine::new(Options::default());
    for (bad, good) in [
        ("расказывал", "рассказывал"),
        ("обьяснение", "объяснение"),
        ("зделали", "сделали"),
        ("бессоница", "бессонница"),
        ("интиресный", "интересный"),
        ("recieved", "received"),
        ("goverment", "government"),
        ("accomodation", "accommodation"),
    ] {
        assert_eq!(e.correct(bad), good, "stem fix failed for {bad}");
    }
}

#[test]
fn spacing_hyphens_duplicates_and_grammar() {
    let e = Engine::new(Options::default());
    for (bad, good) in [
        ("пр ивет", "привет"),
        ("какдела", "как дела"),
        ("незнаю", "не знаю"),
        ("он он", "он"),
        ("кто то", "кто-то"),
        ("что нибудь", "что-нибудь"),
        ("всё таки", "всё-таки"),
        ("хочем", "хотим"),
        ("ложить", "класть"),
        ("одеть куртку", "надеть куртку"),
        ("не разу", "ни разу"),
        ("иметь ввиду", "иметь в виду"),
    ] {
        assert_eq!(e.correct(bad), good, "phrase/grammar failed for {bad}");
    }

    // Disabling spacing or grammar respects the settings cleanly.
    let no_sp = Engine::new(Options {
        spacing: false,
        grammar: false,
        ..Options::default()
    });
    assert_eq!(no_sp.correct("кто то"), "кто то");
    assert_eq!(no_sp.correct("он он"), "он он");
    assert_eq!(no_sp.correct("одеть куртку"), "одеть куртку");
    assert_eq!(no_sp.correct("хочем"), "хочем");
}

#[test]
fn secrets_and_passwords_are_never_touched() {
    let e = Engine::new(Options {
        engine_mode: EngineMode::Lm,
        commas: true,
        ..Options::default()
    });
    for secret in [
        "sk-ant-api03-abcdef1234",
        "ghp_1234567890abcdef",
        "Tr0ub4dor&3",
        "4111111111111111",
        "deadbeef99",
        "Passw0rd1",
        "getUserById",
    ] {
        assert_eq!(e.correct(secret), secret, "secret was modified: {secret}");
    }
}

#[test]
fn lite_vs_lm_engine_modes() {
    let lite = Engine::new(Options {
        engine_mode: EngineMode::Lite,
        commas: true,
        ..Options::default()
    });
    let lm = Engine::new(Options {
        engine_mode: EngineMode::Lm,
        commas: true,
        ..Options::default()
    });

    // Context LM runs second-look retrospective fixes and optional high-precision commas.
    assert_eq!(lm.correct("я е знаю"), "я не знаю");
    assert_eq!(lm.correct("я пошел потому что"), "я пошел, потому что");
    assert_eq!(lm.correct("Кстати я дома"), "Кстати, я дома");
    assert_eq!(lm.correct("Привет Саша"), "Привет, Саша");

    // Lite engine does NOT run second-look or insert commas.
    assert_eq!(lite.correct("я е знаю"), "я е знаю");
    assert_eq!(lite.correct("я пошел потому что"), "я пошел потому что");
    assert_eq!(lite.correct("Кстати я дома"), "Кстати я дома");
    assert_eq!(lite.correct("Привет Саша"), "Привет Саша");

    // LM mode with commas=false still does second-look but skips commas.
    let lm_no_commas = Engine::new(Options {
        engine_mode: EngineMode::Lm,
        commas: false,
        ..Options::default()
    });
    assert_eq!(lm_no_commas.correct("я е знаю"), "я не знаю");
    assert_eq!(
        lm_no_commas.correct("я пошел потому что"),
        "я пошел потому что"
    );
}
