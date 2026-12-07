// Fixed buffers belong to the caller. No allocator crosses the C ABI.
use super::{layout::LatinLayout, Engine, Options};
use std::ffi::{c_char, CStr};
use std::path::PathBuf;
use std::sync::LazyLock;

static ENGINE: LazyLock<Engine> = LazyLock::new(|| {
    let mut opts = Options::default();
    if let Some(dir) = std::env::var_os("XDG_CONFIG_HOME")
        .map(PathBuf::from)
        .or_else(|| std::env::var_os("HOME").map(|h| PathBuf::from(h).join(".config")))
    {
        if let Ok(ini) = std::fs::read_to_string(dir.join("cajlatland-switcher/switcher.ini")) {
            for line in ini.lines() {
                if let Some((k, v)) = line.split_once('=') {
                    if k.trim().eq_ignore_ascii_case("latin") {
                        opts.latin = LatinLayout::from_code(v);
                    }
                }
            }
        }
    }
    let mut engine = Engine::new(opts);
    engine.load_user_files();
    engine
});

#[no_mangle]
extern "C" fn cs_warmup() {
    LazyLock::force(&ENGINE);
}

#[no_mangle]
unsafe extern "C" fn cs_correct(
    input: *const c_char,
    flags: u32,
    dest: *mut u8,
    cap: usize,
) -> bool {
    let Ok(word) = CStr::from_ptr(input).to_str() else {
        return false;
    };
    if word.is_empty() || word.len() > 256 || flags & 3 == 0 {
        return false;
    }
    let opts = Options {
        layout: flags & 1 != 0,
        typos: flags & 2 != 0,
        ..ENGINE.options
    };
    let Some(result) = ENGINE.change(word, false, opts) else {
        return false;
    };
    if result.len() >= cap {
        return false;
    }
    std::ptr::copy_nonoverlapping(result.as_ptr(), dest, result.len());
    *dest.add(result.len()) = 0;
    true
}

#[no_mangle]
unsafe extern "C" fn cs_convert(
    input: *const c_char,
    from_ru: bool,
    dest: *mut u8,
    cap: usize,
) -> bool {
    let Ok(text) = CStr::from_ptr(input).to_str() else {
        return false;
    };
    const US: &str =
        r#"`qwertyuiop[]\asdfghjkl;'zxcvbnm,./~QWERTYUIOP{}|ASDFGHJKL:"ZXCVBNM<>?!@#$%^&*()_+"#;
    const RU: &str =
        r#"ёйцукенгшщзхъ\фывапролджэячсмитьбю.ЁЙЦУКЕНГШЩЗХЪ/ФЫВАПРОЛДЖЭЯЧСМИТЬБЮ,!"№;%:?*()_+"#;
    let mut letters = 0i32;
    let mut signs = 0i32;
    for c in text.chars() {
        let vote = RU.contains(c) as i32 - US.contains(c) as i32;
        if c.is_alphabetic() {
            letters += vote
        } else {
            signs += vote
        }
    }
    let score = if letters != 0 { letters } else { signs };
    let (a, b) = if score > 0 || (score == 0 && from_ru) {
        (RU, US)
    } else {
        (US, RU)
    };
    let result: String = text
        .chars()
        .map(|c| {
            a.chars()
                .zip(b.chars())
                .find_map(|(k, v)| (k == c).then_some(v))
                .unwrap_or(c)
        })
        .collect();
    if result == text || result.len() >= cap {
        return false;
    }
    std::ptr::copy_nonoverlapping(result.as_ptr(), dest, result.len());
    *dest.add(result.len()) = 0;
    true
}
