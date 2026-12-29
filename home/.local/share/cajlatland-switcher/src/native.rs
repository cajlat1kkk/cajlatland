// Fixed buffers belong to the caller. No allocator crosses the C ABI.
use super::layout::{self, Lang};
use super::neural;
use super::user_dict;
use super::{Engine, EngineMode, Options};
use std::ffi::{c_char, CStr};
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::sync::atomic::{AtomicU8, Ordering};
use std::sync::LazyLock;

static ENGINE: LazyLock<Engine> = LazyLock::new(|| Engine::new(Options::default()));
static PRIMARY: AtomicU8 = AtomicU8::new(Lang::Us as u8);
static SECONDARY: AtomicU8 = AtomicU8::new(Lang::Ru as u8);

fn current_pair() -> (Lang, Lang) {
    let p = Lang::from_u8(PRIMARY.load(Ordering::Relaxed)).unwrap_or(Lang::Us);
    let mut s = Lang::from_u8(SECONDARY.load(Ordering::Relaxed)).unwrap_or(Lang::Ru);
    if p == s {
        s = if p == Lang::Ru { Lang::Us } else { Lang::Ru };
    }
    (p, s)
}

unsafe fn write_cstr(src: &str, dest: *mut u8, cap: usize) -> bool {
    if dest.is_null() || cap == 0 || src.len() >= cap {
        return false;
    }
    std::ptr::copy_nonoverlapping(src.as_ptr(), dest, src.len());
    *dest.add(src.len()) = 0;
    true
}

#[no_mangle]
pub extern "C" fn cs_warmup() {
    let _ = catch_unwind(|| {
        LazyLock::force(&ENGINE);
        neural::warmup();
        user_dict::warmup();
    });
}

#[no_mangle]
pub unsafe extern "C" fn cs_set_pair(primary: *const c_char, secondary: *const c_char) {
    let _ = catch_unwind(AssertUnwindSafe(|| {
        let p = (!primary.is_null())
            .then(|| CStr::from_ptr(primary).to_str().ok())
            .flatten()
            .and_then(Lang::parse)
            .unwrap_or(Lang::Us);
        let mut s = (!secondary.is_null())
            .then(|| CStr::from_ptr(secondary).to_str().ok())
            .flatten()
            .and_then(Lang::parse)
            .unwrap_or(Lang::Ru);
        if p == s {
            s = if p == Lang::Ru { Lang::Us } else { Lang::Ru };
        }
        PRIMARY.store(p as u8, Ordering::Relaxed);
        SECONDARY.store(s as u8, Ordering::Relaxed);
    }));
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
        let (primary, secondary) = current_pair();
        let opts = Options {
            layout: flags & 1 != 0,
            typos: flags & 2 != 0,
            primary,
            secondary,
            use_user_dict: true,
            ..ENGINE.options
        };
        let Some(result) = ENGINE.correct_word(word, opts) else {
            return false;
        };
        write_cstr(&result, dest, cap)
    }))
    .unwrap_or(false)
}

#[no_mangle]
pub unsafe extern "C" fn cs_correct_phrase_ai(
    phrase: *const c_char,
    flags: u32,
    active_slot: u32,
    app_class: *const c_char,
    replace_bytes: *mut usize,
    kind: *mut u32,
    target_layout: *mut u8,
    target_cap: usize,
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
        let app = (!app_class.is_null())
            .then(|| CStr::from_ptr(app_class).to_str().ok())
            .flatten()
            .unwrap_or("");
        let (primary, secondary) = current_pair();
        let opts = Options {
            layout: flags & 1 != 0,
            typos: flags & 2 != 0,
            ai: flags & 4 != 0,
            use_online: flags & 8 != 0,
            engine_mode: if flags & 16 != 0 {
                EngineMode::Lm
            } else {
                EngineMode::Lite
            },
            mixed_caps: flags & 32 != 0,
            spacing: flags & 64 != 0,
            grammar: flags & 128 != 0,
            commas: flags & 256 != 0,
            use_user_dict: true,
            primary,
            secondary,
            ..ENGINE.options
        };
        let slot = match active_slot {
            0 => Some(0),
            1 => Some(1),
            _ => None,
        };
        let Some((rep_bytes, result, k, target_lang)) =
            ENGINE.correct_phrase_ai(text, opts, slot, app)
        else {
            return false;
        };
        if !write_cstr(&result, dest, cap) {
            return false;
        }
        if !replace_bytes.is_null() {
            *replace_bytes = rep_bytes;
        }
        if !kind.is_null() {
            *kind = k;
        }
        if !target_layout.is_null() && target_cap > 0 {
            let code = target_lang.map_or("", Lang::code);
            let _ = write_cstr(code, target_layout, target_cap);
        }
        true
    }))
    .unwrap_or(false)
}

#[no_mangle]
pub unsafe extern "C" fn cs_correct_phrase_ex(
    phrase: *const c_char,
    flags: u32,
    active_slot: u32,
    replace_bytes: *mut usize,
    kind: *mut u32,
    target_layout: *mut u8,
    target_cap: usize,
    dest: *mut u8,
    cap: usize,
) -> bool {
    cs_correct_phrase_ai(
        phrase,
        flags | 4 | 32 | 64 | 128,
        active_slot,
        std::ptr::null(),
        replace_bytes,
        kind,
        target_layout,
        target_cap,
        dest,
        cap,
    )
}

#[no_mangle]
pub unsafe extern "C" fn cs_ai_feedback(
    signal: u32,
    orig: *const c_char,
    repl: *const c_char,
    kind: u32,
    app_class: *const c_char,
) {
    let _ = catch_unwind(AssertUnwindSafe(|| {
        if orig.is_null() || repl.is_null() {
            return;
        }
        let (Ok(orig_s), Ok(repl_s)) =
            (CStr::from_ptr(orig).to_str(), CStr::from_ptr(repl).to_str())
        else {
            return;
        };
        if orig_s.is_empty() || repl_s.is_empty() || orig_s.len() > 256 || repl_s.len() > 512 {
            return;
        }
        let app = (!app_class.is_null())
            .then(|| CStr::from_ptr(app_class).to_str().ok())
            .flatten()
            .unwrap_or("");
        let (primary, secondary) = current_pair();
        let (from, to) = infer_manual_direction(orig_s, primary, secondary, 0);
        let feats =
            Engine::build_decision_features(orig_s, repl_s, from, to, false, (kind & 2) != 0);
        let ctx = neural::FeedbackCtx {
            orig: orig_s,
            repl: repl_s,
            primary,
            secondary,
            app_class: app,
        };
        neural::online_learn(signal as u8, ctx, feats);
    }));
}

#[no_mangle]
pub extern "C" fn cs_ai_reset() {
    let _ = catch_unwind(|| {
        let _ = neural::online_reset();
    });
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
    cs_correct_phrase_ex(
        phrase,
        flags,
        2,
        replace_bytes,
        kind,
        std::ptr::null_mut(),
        0,
        dest,
        cap,
    )
}

fn infer_manual_direction(
    text: &str,
    primary: Lang,
    secondary: Lang,
    active_slot: u32,
) -> (Lang, Lang) {
    if primary.is_cyrillic() != secondary.is_cyrillic() {
        let ru = Lang::Ru;
        let other = if primary == Lang::Ru {
            secondary
        } else {
            primary
        };
        let mut cyr = 0i32;
        let mut lat = 0i32;
        for c in text.chars() {
            if layout::is_cyrillic_letter(c) {
                cyr += 1;
            } else if layout::is_latin_letter(c) {
                lat += 1;
            }
        }
        if cyr > lat {
            return (ru, other);
        }
        if lat > cyr {
            return (other, ru);
        }
        return if active_slot == 1 {
            (secondary, primary)
        } else {
            (primary, secondary)
        };
    }

    // Both layouts are Latin: check language-exclusive accented characters first.
    let mut p_only = 0i32;
    let mut s_only = 0i32;
    for c in text.chars() {
        let in_p = primary.is_letter(c);
        let in_s = secondary.is_letter(c);
        if in_p && !in_s {
            p_only += 1;
        } else if in_s && !in_p {
            s_only += 1;
        }
    }
    if p_only > s_only {
        return (primary, secondary);
    }
    if s_only > p_only {
        return (secondary, primary);
    }

    // Check punctuation-letters unique to one conversion direction.
    let p_to_s_punct = text
        .chars()
        .filter(|&c| layout::is_punct_letter(c, primary, secondary))
        .count();
    let s_to_p_punct = text
        .chars()
        .filter(|&c| layout::is_punct_letter(c, secondary, primary))
        .count();
    if p_to_s_punct > s_to_p_punct {
        return (primary, secondary);
    }
    if s_to_p_punct > p_to_s_punct {
        return (secondary, primary);
    }

    if active_slot == 1 {
        (secondary, primary)
    } else {
        (primary, secondary)
    }
}

#[no_mangle]
pub unsafe extern "C" fn cs_convert_ex(
    input: *const c_char,
    active_slot: u32,
    target_layout: *mut u8,
    target_cap: usize,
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
        let (primary, secondary) = current_pair();
        let (from, to) = infer_manual_direction(text, primary, secondary, active_slot);
        let result = layout::convert_text_lossy(text, from, to);
        if result == text || !write_cstr(&result, dest, cap) {
            return false;
        }
        if !target_layout.is_null() && target_cap > 0 {
            let _ = write_cstr(to.code(), target_layout, target_cap);
        }
        true
    }))
    .unwrap_or(false)
}

#[no_mangle]
pub unsafe extern "C" fn cs_convert(
    input: *const c_char,
    from_secondary: bool,
    dest: *mut u8,
    cap: usize,
) -> bool {
    cs_convert_ex(
        input,
        u32::from(from_secondary),
        std::ptr::null_mut(),
        0,
        dest,
        cap,
    )
}
