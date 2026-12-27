// Fixed buffers belong to the caller. No allocator crosses the C ABI.
use super::{Engine, Options};
use std::ffi::{c_char, CStr};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::LazyLock;

static ENGINE: LazyLock<Engine> = LazyLock::new(|| Engine::new(Options::default()));

#[no_mangle]
pub extern "C" fn cs_warmup() {
    let _ = catch_unwind(|| {
        LazyLock::force(&ENGINE);
    });
}

#[no_mangle]
pub unsafe extern "C" fn cs_correct(
    input: *const c_char,
    flags: u32,
    dest: *mut u8,
    cap: usize,
) -> bool {
    catch_unwind(AssertUnwindSafe(|| {
        if input.is_null() || dest.is_null() || cap == 0 || flags & 3 == 0 {
            return false;
        }
        let Ok(word) = CStr::from_ptr(input).to_str() else {
            return false;
        };
        if word.is_empty() || word.len() > 256 {
            return false;
        }
        let opts = Options {
            layout: flags & 1 != 0,
            typos: flags & 2 != 0,
            ..ENGINE.options
        };
        let Some(result) = ENGINE.correct_word(word, opts) else {
            return false;
        };
        if result.len() >= cap {
            return false;
        }
        std::ptr::copy_nonoverlapping(result.as_ptr(), dest, result.len());
        *dest.add(result.len()) = 0;
        true
    }))
    .unwrap_or(false)
}

#[no_mangle]
pub unsafe extern "C" fn cs_correct_phrase(
    phrase: *const c_char,
    flags: u32,
    replace_bytes: *mut usize,
    kind: *mut u32,
    dest: *mut u8,
    cap: usize,
) -> bool {
    catch_unwind(AssertUnwindSafe(|| {
        if phrase.is_null() || dest.is_null() || cap == 0 || flags & 3 == 0 {
            return false;
        }
        let Ok(text) = CStr::from_ptr(phrase).to_str() else {
            return false;
        };
        if text.is_empty() || text.len() > 2048 {
            return false;
        }
        let opts = Options {
            layout: flags & 1 != 0,
            typos: flags & 2 != 0,
            ..ENGINE.options
        };
        let Some((rep_bytes, result, k)) = ENGINE.correct_phrase(text, opts) else {
            return false;
        };
        if result.len() >= cap {
            return false;
        }
        if !replace_bytes.is_null() {
            *replace_bytes = rep_bytes;
        }
        if !kind.is_null() {
            *kind = k;
        }
        std::ptr::copy_nonoverlapping(result.as_ptr(), dest, result.len());
        *dest.add(result.len()) = 0;
        true
    }))
    .unwrap_or(false)
}

#[no_mangle]
pub unsafe extern "C" fn cs_convert(
    input: *const c_char,
    from_ru: bool,
    dest: *mut u8,
    cap: usize,
) -> bool {
    catch_unwind(AssertUnwindSafe(|| {
        if input.is_null() || dest.is_null() || cap == 0 {
            return false;
        }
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
    }))
    .unwrap_or(false)
}
