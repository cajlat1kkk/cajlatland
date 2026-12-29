// Embedded pure-Rust morphological neural network (MorphMLP) + private online
// self-learning adaptation layer (salted SHA-256 feature hashing, zero plain text
// persisted on disk, zero external dependencies, <1 MB total, <0.1 ms inference).
use crate::layout::Lang;
use std::fs::{self, File};
use std::io::{Read, Write};
use std::path::PathBuf;
use std::sync::{LazyLock, Mutex};
use std::time::SystemTime;

mod feat {
    include!("neural_feat.rs");
}

use feat::*;

const MORPH_MLP_BIN: &[u8] = include_bytes!(concat!(env!("OUT_DIR"), "/morph_mlp.bin"));

const ADAPT_IN: usize = 10;
const ADAPT_HIDDEN: usize = 16;
const ONLINE_BUCKETS: usize = 4096;
const APP_BUCKETS: usize = 256;
const SLIP_BUCKETS: usize = 512;
const PAIR_BUCKETS: usize = 2048;
const ONLINE_MAGIC: [u8; 4] = *b"CSAI";
const ONLINE_VERSION: u32 = 2;

#[inline]
fn sigmoid(x: f32) -> f32 {
    1.0 / (1.0 + (-x.clamp(-14.0, 14.0)).exp())
}

#[inline]
fn logit(p: f32) -> f32 {
    let q = p.clamp(1e-4, 1.0 - 1e-4);
    (q / (1.0 - q)).ln()
}

struct MorphModel {
    emb_scale: f32,
    emb_q: Vec<i8>,
    w1: [f32; MORPH_HIDDEN * MORPH_IN_DIM],
    b1: [f32; MORPH_HIDDEN],
    w2: [f32; MORPH_OUT * MORPH_HIDDEN],
    b2: [f32; MORPH_OUT],
}

fn read_f32_le(bytes: &[u8], off: &mut usize) -> f32 {
    let v = f32::from_le_bytes([
        bytes[*off],
        bytes[*off + 1],
        bytes[*off + 2],
        bytes[*off + 3],
    ]);
    *off += 4;
    v
}

static MORPH_MODEL: LazyLock<MorphModel> = LazyLock::new(|| {
    let bytes = MORPH_MLP_BIN;
    assert!(bytes.len() >= 12 && &bytes[0..4] == b"CMML");
    let ver = u32::from_le_bytes([bytes[4], bytes[5], bytes[6], bytes[7]]);
    assert_eq!(ver, 1);
    let mut off = 8usize;
    let emb_scale = read_f32_le(bytes, &mut off);
    let emb_len = MORPH_BUCKETS * MORPH_EMB_DIM;
    let emb_q: Vec<i8> = bytes[off..off + emb_len].iter().map(|&b| b as i8).collect();
    off += emb_len;

    let mut w1 = [0.0f32; MORPH_HIDDEN * MORPH_IN_DIM];
    for v in &mut w1 {
        *v = read_f32_le(bytes, &mut off);
    }
    let mut b1 = [0.0f32; MORPH_HIDDEN];
    for v in &mut b1 {
        *v = read_f32_le(bytes, &mut off);
    }
    let mut w2 = [0.0f32; MORPH_OUT * MORPH_HIDDEN];
    for v in &mut w2 {
        *v = read_f32_le(bytes, &mut off);
    }
    let mut b2 = [0.0f32; MORPH_OUT];
    for v in &mut b2 {
        *v = read_f32_le(bytes, &mut off);
    }

    MorphModel {
        emb_scale,
        emb_q,
        w1,
        b1,
        w2,
        b2,
    }
});

/// Returns `(parameter_count, static_model_bytes)` for UI and diagnostics.
pub fn model_info() -> (usize, usize) {
    let params = MORPH_BUCKETS * MORPH_EMB_DIM
        + MORPH_HIDDEN * MORPH_IN_DIM
        + MORPH_HIDDEN
        + MORPH_OUT * MORPH_HIDDEN
        + MORPH_OUT;
    (params, MORPH_MLP_BIN.len())
}

/// Runs the pretrained morphological MLP on `word` and returns softmax
/// probabilities `[Us, Ru, Fr, De, Es, Gibberish]`.
pub fn morph_probs(word: &str) -> [f32; MORPH_OUT] {
    let mut active = [(0u16, 0.0f32); MORPH_MAX_ACTIVE];
    let mut dense = [0.0f32; MORPH_DENSE_DIM];
    let n = extract_morph_features(word, &mut active, &mut dense);
    if n == 0 {
        return [0.0, 0.0, 0.0, 0.0, 0.0, 1.0];
    }

    let m = &*MORPH_MODEL;
    let mut input = [0.0f32; MORPH_IN_DIM];
    let mut w_sum = 0.0f32;
    for &(bucket, wt) in &active[..n] {
        let base = bucket as usize * MORPH_EMB_DIM;
        let scaled = wt * m.emb_scale;
        for d in 0..MORPH_EMB_DIM {
            input[d] += m.emb_q[base + d] as f32 * scaled;
        }
        w_sum += wt;
    }
    if w_sum > 0.0 {
        let inv = 1.0 / w_sum;
        for x in input.iter_mut().take(MORPH_EMB_DIM) {
            *x *= inv;
        }
    }
    input[MORPH_EMB_DIM..MORPH_IN_DIM].copy_from_slice(&dense);

    let mut h1 = [0.0f32; MORPH_HIDDEN];
    for j in 0..MORPH_HIDDEN {
        let row = j * MORPH_IN_DIM;
        let mut acc = m.b1[j];
        for i in 0..MORPH_IN_DIM {
            acc += m.w1[row + i] * input[i];
        }
        h1[j] = acc * sigmoid(acc);
    }

    let mut logits = [0.0f32; MORPH_OUT];
    let mut max_l = f32::NEG_INFINITY;
    for o in 0..MORPH_OUT {
        let row = o * MORPH_HIDDEN;
        let mut acc = m.b2[o];
        for j in 0..MORPH_HIDDEN {
            acc += m.w2[row + j] * h1[j];
        }
        logits[o] = acc;
        if acc > max_l {
            max_l = acc;
        }
    }

    let mut probs = [0.0f32; MORPH_OUT];
    let mut sum = 0.0f32;
    for o in 0..MORPH_OUT {
        let e = (logits[o] - max_l).exp();
        probs[o] = e;
        sum += e;
    }
    let inv = 1.0 / sum;
    for p in &mut probs {
        *p *= inv;
    }
    probs
}

#[inline]
pub fn lang_prob(word: &str, lang: Lang) -> f32 {
    morph_probs(word)[lang.idx()]
}

#[inline]
pub fn gibberish_prob(word: &str) -> f32 {
    morph_probs(word)[5]
}

// --- Pure-Rust FIPS 180-4 SHA-256 for private salted feature hashing ---

const SHA256_K: [u32; 64] = [
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

fn sha256_compress(state: &mut [u32; 8], block: &[u8; 64]) {
    let mut w = [0u32; 64];
    for i in 0..16 {
        w[i] = u32::from_be_bytes([
            block[i * 4],
            block[i * 4 + 1],
            block[i * 4 + 2],
            block[i * 4 + 3],
        ]);
    }
    for i in 16..64 {
        let s0 = w[i - 15].rotate_right(7) ^ w[i - 15].rotate_right(18) ^ (w[i - 15] >> 3);
        let s1 = w[i - 2].rotate_right(17) ^ w[i - 2].rotate_right(19) ^ (w[i - 2] >> 10);
        w[i] = w[i - 16]
            .wrapping_add(s0)
            .wrapping_add(w[i - 7])
            .wrapping_add(s1);
    }
    let [mut a, mut b, mut c, mut d, mut e, mut f, mut g, mut h] = *state;
    for i in 0..64 {
        let s1 = e.rotate_right(6) ^ e.rotate_right(11) ^ e.rotate_right(25);
        let ch = (e & f) ^ ((!e) & g);
        let t1 = h
            .wrapping_add(s1)
            .wrapping_add(ch)
            .wrapping_add(SHA256_K[i])
            .wrapping_add(w[i]);
        let s0 = a.rotate_right(2) ^ a.rotate_right(13) ^ a.rotate_right(22);
        let maj = (a & b) ^ (a & c) ^ (b & c);
        let t2 = s0.wrapping_add(maj);
        h = g;
        g = f;
        f = e;
        e = d.wrapping_add(t1);
        d = c;
        c = b;
        b = a;
        a = t1.wrapping_add(t2);
    }
    let delta = [a, b, c, d, e, f, g, h];
    for i in 0..8 {
        state[i] = state[i].wrapping_add(delta[i]);
    }
}

fn sha256(parts: &[&[u8]]) -> [u8; 32] {
    let mut state: [u32; 8] = [
        0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab,
        0x5be0cd19,
    ];
    let mut buf = [0u8; 64];
    let mut pos = 0usize;
    let mut total_len = 0u64;
    for &chunk in parts {
        total_len += chunk.len() as u64;
        for &b in chunk {
            buf[pos] = b;
            pos += 1;
            if pos == 64 {
                sha256_compress(&mut state, &buf);
                pos = 0;
            }
        }
    }
    buf[pos] = 0x80;
    pos += 1;
    if pos > 56 {
        buf[pos..64].fill(0);
        sha256_compress(&mut state, &buf);
        pos = 0;
    }
    buf[pos..56].fill(0);
    buf[56..64].copy_from_slice(&(total_len * 8).to_be_bytes());
    sha256_compress(&mut state, &buf);

    let mut out = [0u8; 32];
    for i in 0..8 {
        out[i * 4..i * 4 + 4].copy_from_slice(&state[i].to_be_bytes());
    }
    out
}

#[inline]
fn keyed_bucket(salt: &[u8; 32], tag: &[u8], payload: &[u8], mask: usize) -> usize {
    let digest = sha256(&[salt, tag, payload]);
    let raw = u32::from_le_bytes([digest[0], digest[1], digest[2], digest[3]]) as usize;
    raw & mask
}

fn random_salt() -> [u8; 32] {
    let mut salt = [0u8; 32];
    if let Ok(mut f) = File::open("/dev/urandom") {
        if f.read_exact(&mut salt).is_ok() {
            return salt;
        }
    }
    let now = SystemTime::now()
        .duration_since(SystemTime::UNIX_EPOCH)
        .map_or(0, |d| d.as_nanos());
    sha256(&[&now.to_le_bytes(), b"cajlatland-switcher-salt"])
}

// --- Private Online Self-Learning Model ---

#[derive(Clone, Copy, Debug)]
pub struct FeedbackCtx<'a> {
    pub orig: &'a str,
    pub repl: &'a str,
    pub primary: Lang,
    pub secondary: Lang,
    pub app_class: &'a str,
}

#[derive(Clone, Copy, Debug, Default)]
pub struct DecisionFeatures {
    pub p_tgt_morph: f32,
    pub p_src_morph: f32,
    pub p_gib_src: f32,
    pub p_gib_tgt: f32,
    pub ngram_margin: f32,
    pub has_punct_letter: bool,
    pub in_lexicon: bool,
    pub is_typo: bool,
    pub len_norm: f32,
}

impl DecisionFeatures {
    fn to_array(self, hash_residual: f32) -> [f32; ADAPT_IN] {
        [
            self.p_tgt_morph,
            self.p_src_morph,
            self.p_gib_src,
            self.p_gib_tgt,
            self.ngram_margin.clamp(-1.0, 1.0),
            if self.has_punct_letter { 1.0 } else { 0.0 },
            if self.in_lexicon { 1.0 } else { 0.0 },
            if self.is_typo { 1.0 } else { 0.0 },
            self.len_norm.clamp(0.0, 1.0),
            (hash_residual * 0.5).tanh(),
        ]
    }
}

#[derive(Clone, Copy, Debug, Default)]
pub struct OnlineStats {
    pub updates: u64,
    pub accepted: u64,
    pub undone: u64,
    pub manual: u64,
    pub active_weights: usize,
    pub file_bytes: usize,
}

pub struct OnlineLearner {
    path: PathBuf,
    persist: bool,
    last_mtime: Option<SystemTime>,
    dirty_accepts: u32,
    salt: [u8; 32],
    updates: u64,
    accepted: u64,
    undone: u64,
    manual: u64,
    w1: [f32; ADAPT_HIDDEN * ADAPT_IN],
    b1: [f32; ADAPT_HIDDEN],
    w2: [f32; ADAPT_HIDDEN],
    b2: f32,
    buckets: Vec<f32>,
    app_bias: Vec<f32>,
    slip_counts: Vec<u16>,
    pair_counts: Vec<u16>,
}

fn default_model_path() -> PathBuf {
    let base = std::env::var_os("XDG_STATE_HOME")
        .filter(|v| !v.is_empty())
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            let home = std::env::var_os("HOME")
                .map(PathBuf::from)
                .unwrap_or_default();
            home.join(".local/state")
        });
    base.join("cajlatland-switcher").join("ai_model.bin")
}

impl OnlineLearner {
    pub fn open_default() -> Self {
        let mut learner = Self::blank(default_model_path(), true);
        let _ = learner.reload_if_changed();
        learner
    }

    pub fn in_memory() -> Self {
        Self::blank(PathBuf::new(), false)
    }

    fn blank(path: PathBuf, persist: bool) -> Self {
        // Initialize hidden layer with tiny deterministic symmetry-breaking weights
        // and output layer W2 = 0 so a fresh model produces EXACTLY 0.0 residual!
        let mut w1 = [0.0f32; ADAPT_HIDDEN * ADAPT_IN];
        let mut rng: u64 = 0xA1_1EAD_0001_5EED;
        for v in &mut w1 {
            rng ^= rng >> 12;
            rng ^= rng << 25;
            rng ^= rng >> 27;
            let r = ((rng.wrapping_mul(0x2545F4914F6CDD1D) >> 40) as f32) / ((1u32 << 24) as f32);
            *v = (r * 2.0 - 1.0) * 0.18;
        }
        Self {
            path,
            persist,
            last_mtime: None,
            dirty_accepts: 0,
            salt: random_salt(),
            updates: 0,
            accepted: 0,
            undone: 0,
            manual: 0,
            w1,
            b1: [0.0; ADAPT_HIDDEN],
            w2: [0.0; ADAPT_HIDDEN],
            b2: 0.0,
            buckets: vec![0.0; ONLINE_BUCKETS],
            app_bias: vec![0.0; APP_BUCKETS],
            slip_counts: vec![0; SLIP_BUCKETS],
            pair_counts: vec![0; PAIR_BUCKETS],
        }
    }

    fn slip_bucket(&self, kind: u8, want: char, got: char) -> usize {
        let mut buf = [0u8; 9];
        buf[0] = kind;
        let w = (want as u32).to_le_bytes();
        let g = (got as u32).to_le_bytes();
        buf[1..5].copy_from_slice(&w);
        buf[5..9].copy_from_slice(&g);
        keyed_bucket(&self.salt, b"SLP", &buf, SLIP_BUCKETS - 1)
    }

    fn pair_bucket(&self, prev: &str, word: &str) -> usize {
        let p = prev.to_lowercase();
        let w = word.to_lowercase();
        let mut payload = Vec::with_capacity(p.len() + 1 + w.len());
        payload.extend_from_slice(p.as_bytes());
        payload.push(0);
        payload.extend_from_slice(w.as_bytes());
        keyed_bucket(&self.salt, b"BGP", &payload, PAIR_BUCKETS - 1)
    }

    pub fn slip_discount(&mut self, kind: u8, want: char, got: char) -> f32 {
        let _ = self.reload_if_changed();
        if self.updates == 0 {
            return 0.0;
        }
        let c = self.slip_counts[self.slip_bucket(kind, want, got)];
        if c == 0 {
            return 0.0;
        }
        ((1.0 + c as f32).ln() * 0.09).clamp(0.0, 0.24)
    }

    pub fn pair_bonus(&mut self, prev: &str, word: &str) -> f32 {
        let _ = self.reload_if_changed();
        if self.updates == 0 || prev.is_empty() || word.is_empty() {
            return 0.0;
        }
        let c = self.pair_counts[self.pair_bucket(prev, word)];
        if c == 0 {
            return 0.0;
        }
        ((1.0 + c as f32).ln() * 0.45).clamp(0.0, 1.4)
    }

    pub fn observe_pair(&mut self, prev: &str, word: &str) {
        if prev.is_empty() || word.is_empty() {
            return;
        }
        let idx = self.pair_bucket(prev, word);
        self.pair_counts[idx] = self.pair_counts[idx].saturating_add(1);
    }

    fn extract_salted_buckets(
        &self,
        orig: &str,
        repl: &str,
        primary: Lang,
        secondary: Lang,
    ) -> [(usize, f32); 10] {
        let mask = ONLINE_BUCKETS - 1;
        let pair_tag = [b'P', primary as u8, secondary as u8];
        let lower_orig = orig.to_lowercase();
        let lower_repl = repl.to_lowercase();
        let orig_bytes = lower_orig.as_bytes();
        let repl_bytes = lower_repl.as_bytes();

        fn suffix_bytes(s: &str, k: usize) -> &[u8] {
            let mut count = 0usize;
            let mut start = s.len();
            for (idx, _) in s.char_indices().rev() {
                start = idx;
                count += 1;
                if count == k {
                    break;
                }
            }
            &s.as_bytes()[start..]
        }
        fn prefix_bytes(s: &str, k: usize) -> &[u8] {
            let mut end = s.len();
            for (i, (idx, ch)) in s.char_indices().enumerate() {
                if i + 1 == k {
                    end = idx + ch.len_utf8();
                    break;
                }
            }
            &s.as_bytes()[..end]
        }

        [
            (keyed_bucket(&self.salt, b"W", orig_bytes, mask), 1.0),
            (keyed_bucket(&self.salt, &pair_tag, orig_bytes, mask), 0.85),
            (
                keyed_bucket(&self.salt, b"E2", suffix_bytes(&lower_orig, 2), mask),
                0.45,
            ),
            (
                keyed_bucket(&self.salt, b"E3", suffix_bytes(&lower_orig, 3), mask),
                0.60,
            ),
            (
                keyed_bucket(&self.salt, b"E4", suffix_bytes(&lower_orig, 4), mask),
                0.65,
            ),
            (
                keyed_bucket(&self.salt, b"P3", prefix_bytes(&lower_orig, 3), mask),
                0.35,
            ),
            (keyed_bucket(&self.salt, b"R", repl_bytes, mask), 0.70),
            (
                keyed_bucket(&self.salt, b"RE3", suffix_bytes(&lower_repl, 3), mask),
                0.50,
            ),
            (
                keyed_bucket(&self.salt, b"RE4", suffix_bytes(&lower_repl, 4), mask),
                0.55,
            ),
            (
                keyed_bucket(&self.salt, b"RP3", prefix_bytes(&lower_repl, 3), mask),
                0.30,
            ),
        ]
    }

    fn app_bucket(&self, app_class: &str) -> Option<usize> {
        let trimmed = app_class.trim();
        if trimmed.is_empty() {
            return None;
        }
        let lower = trimmed.to_ascii_lowercase();
        Some(keyed_bucket(
            &self.salt,
            b"APP",
            lower.as_bytes(),
            APP_BUCKETS - 1,
        ))
    }

    fn hash_residual(
        &self,
        orig: &str,
        repl: &str,
        primary: Lang,
        secondary: Lang,
        app_class: &str,
    ) -> f32 {
        let items = self.extract_salted_buckets(orig, repl, primary, secondary);
        let mut sum = 0.0f32;
        for (idx, wt) in items {
            sum += self.buckets[idx] * wt;
        }
        if let Some(ab) = self.app_bucket(app_class) {
            sum += self.app_bias[ab];
        }
        sum.clamp(-2.8, 2.2)
    }

    fn forward_mlp(&self, x: &[f32; ADAPT_IN]) -> ([f32; ADAPT_HIDDEN], [f32; ADAPT_HIDDEN], f32) {
        let mut z1 = [0.0f32; ADAPT_HIDDEN];
        let mut h1 = [0.0f32; ADAPT_HIDDEN];
        for j in 0..ADAPT_HIDDEN {
            let row = j * ADAPT_IN;
            let mut acc = self.b1[j];
            for i in 0..ADAPT_IN {
                acc += self.w1[row + i] * x[i];
            }
            z1[j] = acc;
            h1[j] = acc * sigmoid(acc);
        }
        let mut out = self.b2;
        for j in 0..ADAPT_HIDDEN {
            out += self.w2[j] * h1[j];
        }
        (z1, h1, out)
    }

    pub fn score_residual(&mut self, ctx: FeedbackCtx<'_>, feats: DecisionFeatures) -> f32 {
        let _ = self.reload_if_changed();
        if self.updates == 0 {
            return 0.0;
        }
        let h_res = self.hash_residual(
            ctx.orig,
            ctx.repl,
            ctx.primary,
            ctx.secondary,
            ctx.app_class,
        );
        let x = feats.to_array(h_res);
        let (_, _, mlp_out) = self.forward_mlp(&x);
        (h_res + mlp_out).clamp(-3.0, 2.2)
    }

    pub fn adjusted_confidence(
        &mut self,
        base_confidence: f32,
        ctx: FeedbackCtx<'_>,
        feats: DecisionFeatures,
    ) -> f32 {
        let residual = self.score_residual(ctx, feats);
        if residual == 0.0 {
            return base_confidence;
        }
        sigmoid(logit(base_confidence) + residual)
    }

    /// Applies one private online SGD step from a user signal:
    /// - `signal = 0` (undo / rejection): strong negative update (`y = 0.0`)
    /// - `signal = 1` (accepted auto-correction): gentle positive update (`y = 1.0`)
    /// - `signal = 2` (manual Shift×2 conversion): strong positive update (`y = 1.0`)
    pub fn learn(&mut self, signal: u8, ctx: FeedbackCtx<'_>, feats: DecisionFeatures) {
        let _ = self.reload_if_changed();
        if ctx.orig.is_empty() || ctx.repl.is_empty() {
            return;
        }
        let (target, lr, bucket_lr, app_lr) = match signal {
            0 => (0.0f32, 0.14f32, 0.36f32, 0.07f32), // Undo: learn quickly not to repeat
            2 => (1.0f32, 0.12f32, 0.28f32, 0.05f32), // Manual Shift×2: boost this pattern
            _ => (1.0f32, 0.03f32, 0.045f32, 0.015f32), // Accepted: gentle reinforcement
        };

        let h_res = self.hash_residual(
            ctx.orig,
            ctx.repl,
            ctx.primary,
            ctx.secondary,
            ctx.app_class,
        );
        let x = feats.to_array(h_res);
        let (z1, h1, mlp_out) = self.forward_mlp(&x);

        let pred = sigmoid(h_res + mlp_out);
        let err = (pred - target).clamp(-1.0, 1.0);

        // Update 2-layer adaptation MLP with L2 decay & weight clamping.
        self.b2 = (self.b2 * 0.999 - lr * 0.35 * err).clamp(-1.0, 1.0);
        let mut d_h1 = [0.0f32; ADAPT_HIDDEN];
        for j in 0..ADAPT_HIDDEN {
            let w_old = self.w2[j];
            d_h1[j] = w_old * err;
            self.w2[j] = (w_old * 0.998 - lr * err * h1[j]).clamp(-1.2, 1.2);
        }
        for j in 0..ADAPT_HIDDEN {
            let s = sigmoid(z1[j]);
            let dsilu = s * (1.0 + z1[j] * (1.0 - s));
            let gz = (d_h1[j] * dsilu).clamp(-1.0, 1.0);
            self.b1[j] = (self.b1[j] * 0.999 - lr * gz).clamp(-1.2, 1.2);
            let row = j * ADAPT_IN;
            for i in 0..ADAPT_IN {
                self.w1[row + i] = (self.w1[row + i] * 0.998 - lr * gz * x[i]).clamp(-1.5, 1.5);
            }
        }

        // Update salted morphological ending/stem/word buckets.
        let items = self.extract_salted_buckets(ctx.orig, ctx.repl, ctx.primary, ctx.secondary);
        for (idx, wt) in items {
            let w = self.buckets[idx] * 0.999 - bucket_lr * err * wt;
            self.buckets[idx] = w.clamp(-1.8, 1.4);
        }

        // Update salted per-app conservatism/boldness bias.
        if let Some(ab) = self.app_bucket(ctx.app_class) {
            let w = self.app_bias[ab] * 0.999 - app_lr * err;
            self.app_bias[ab] = w.clamp(-0.9, 0.5);
        }

        // Update personal key-slip matrix privately when a typo fix was accepted or applied.
        if signal != 0 {
            for (kind, want, got) in crate::keyboard_geo::extract_key_slips(ctx.repl, ctx.orig) {
                let idx = self.slip_bucket(kind, want, got);
                self.slip_counts[idx] = self.slip_counts[idx].saturating_add(1);
            }
        }

        self.updates += 1;
        match signal {
            0 => self.undone += 1,
            2 => self.manual += 1,
            _ => self.accepted += 1,
        }

        if self.persist {
            if signal == 1 {
                self.dirty_accepts += 1;
                if self.accepted <= 5 || self.dirty_accepts >= 4 {
                    self.dirty_accepts = 0;
                    let _ = self.save();
                }
            } else {
                self.dirty_accepts = 0;
                let _ = self.save();
            }
        }
    }

    pub fn stats(&mut self) -> OnlineStats {
        let _ = self.reload_if_changed();
        let active_weights = self.buckets.iter().filter(|&&w| w.abs() > 0.01).count()
            + self.app_bias.iter().filter(|&&w| w.abs() > 0.01).count();
        let file_bytes = if self.persist {
            fs::metadata(&self.path).map_or(0, |m| m.len() as usize)
        } else {
            0
        };
        OnlineStats {
            updates: self.updates,
            accepted: self.accepted,
            undone: self.undone,
            manual: self.manual,
            active_weights,
            file_bytes,
        }
    }

    pub fn reset(&mut self) -> std::io::Result<()> {
        let fresh = Self::blank(self.path.clone(), self.persist);
        self.salt = fresh.salt;
        self.updates = 0;
        self.accepted = 0;
        self.undone = 0;
        self.manual = 0;
        self.dirty_accepts = 0;
        self.w1 = fresh.w1;
        self.b1 = fresh.b1;
        self.w2 = fresh.w2;
        self.b2 = 0.0;
        self.buckets.fill(0.0);
        self.app_bias.fill(0.0);
        self.slip_counts.fill(0);
        self.pair_counts.fill(0);
        self.last_mtime = None;
        if self.persist && self.path.exists() {
            fs::remove_file(&self.path)?;
        }
        Ok(())
    }

    fn reload_if_changed(&mut self) -> std::io::Result<()> {
        if !self.persist || self.path.as_os_str().is_empty() {
            return Ok(());
        }
        let Ok(meta) = fs::metadata(&self.path) else {
            if self.last_mtime.is_some() {
                // Model file was reset/deleted externally (e.g. from UI).
                let fresh = Self::blank(self.path.clone(), true);
                *self = fresh;
            }
            return Ok(());
        };
        let mtime = meta.modified().ok();
        if mtime.is_some() && mtime == self.last_mtime {
            return Ok(());
        }
        let bytes = fs::read(&self.path)?;
        let base_len = 4
            + 4
            + 32
            + 32
            + (ADAPT_HIDDEN * ADAPT_IN
                + ADAPT_HIDDEN
                + ADAPT_HIDDEN
                + 1
                + ONLINE_BUCKETS
                + APP_BUCKETS)
                * 4;
        let v2_len = base_len + (SLIP_BUCKETS + PAIR_BUCKETS) * 2;
        if bytes.len() < base_len || bytes[0..4] != ONLINE_MAGIC {
            return Ok(());
        }
        let ver = u32::from_le_bytes([bytes[4], bytes[5], bytes[6], bytes[7]]);
        if ver != 1 && ver != ONLINE_VERSION {
            return Ok(());
        }
        if (ver == 1 && bytes.len() != base_len) || (ver == ONLINE_VERSION && bytes.len() != v2_len)
        {
            return Ok(());
        }
        self.salt.copy_from_slice(&bytes[8..40]);
        let mut off = 40usize;
        let read_u64 = |b: &[u8], o: &mut usize| -> u64 {
            let v = u64::from_le_bytes([
                b[*o],
                b[*o + 1],
                b[*o + 2],
                b[*o + 3],
                b[*o + 4],
                b[*o + 5],
                b[*o + 6],
                b[*o + 7],
            ]);
            *o += 8;
            v
        };
        self.updates = read_u64(&bytes, &mut off);
        self.accepted = read_u64(&bytes, &mut off);
        self.undone = read_u64(&bytes, &mut off);
        self.manual = read_u64(&bytes, &mut off);
        for v in &mut self.w1 {
            *v = read_f32_le(&bytes, &mut off);
        }
        for v in &mut self.b1 {
            *v = read_f32_le(&bytes, &mut off);
        }
        for v in &mut self.w2 {
            *v = read_f32_le(&bytes, &mut off);
        }
        self.b2 = read_f32_le(&bytes, &mut off);
        for v in &mut self.buckets {
            *v = read_f32_le(&bytes, &mut off);
        }
        for v in &mut self.app_bias {
            *v = read_f32_le(&bytes, &mut off);
        }
        if ver == ONLINE_VERSION {
            for v in &mut self.slip_counts {
                *v = u16::from_le_bytes([bytes[off], bytes[off + 1]]);
                off += 2;
            }
            for v in &mut self.pair_counts {
                *v = u16::from_le_bytes([bytes[off], bytes[off + 1]]);
                off += 2;
            }
        } else {
            self.slip_counts.fill(0);
            self.pair_counts.fill(0);
        }
        self.last_mtime = mtime;
        Ok(())
    }

    fn save(&mut self) -> std::io::Result<()> {
        if !self.persist || self.path.as_os_str().is_empty() {
            return Ok(());
        }
        if let Some(parent) = self.path.parent() {
            fs::create_dir_all(parent)?;
        }
        let tmp = self.path.with_extension("bin.tmp");
        {
            let mut f = File::create(&tmp)?;
            #[cfg(unix)]
            {
                use std::os::unix::fs::PermissionsExt;
                let _ = f.set_permissions(fs::Permissions::from_mode(0o600));
            }
            f.write_all(&ONLINE_MAGIC)?;
            f.write_all(&ONLINE_VERSION.to_le_bytes())?;
            f.write_all(&self.salt)?;
            f.write_all(&self.updates.to_le_bytes())?;
            f.write_all(&self.accepted.to_le_bytes())?;
            f.write_all(&self.undone.to_le_bytes())?;
            f.write_all(&self.manual.to_le_bytes())?;
            for &v in &self.w1 {
                f.write_all(&v.to_le_bytes())?;
            }
            for &v in &self.b1 {
                f.write_all(&v.to_le_bytes())?;
            }
            for &v in &self.w2 {
                f.write_all(&v.to_le_bytes())?;
            }
            f.write_all(&self.b2.to_le_bytes())?;
            for &v in &self.buckets {
                f.write_all(&v.to_le_bytes())?;
            }
            for &v in &self.app_bias {
                f.write_all(&v.to_le_bytes())?;
            }
            for &v in &self.slip_counts {
                f.write_all(&v.to_le_bytes())?;
            }
            for &v in &self.pair_counts {
                f.write_all(&v.to_le_bytes())?;
            }
            f.flush()?;
        }
        fs::rename(&tmp, &self.path)?;
        self.last_mtime = fs::metadata(&self.path).and_then(|m| m.modified()).ok();
        Ok(())
    }
}

static ONLINE: LazyLock<Mutex<OnlineLearner>> =
    LazyLock::new(|| Mutex::new(OnlineLearner::open_default()));

pub fn warmup() {
    LazyLock::force(&MORPH_MODEL);
    LazyLock::force(&ONLINE);
}

pub fn online_adjust(base_confidence: f32, ctx: FeedbackCtx<'_>, feats: DecisionFeatures) -> f32 {
    ONLINE
        .lock()
        .map(|mut m| m.adjusted_confidence(base_confidence, ctx, feats))
        .unwrap_or(base_confidence)
}

pub fn online_learn(signal: u8, ctx: FeedbackCtx<'_>, feats: DecisionFeatures) {
    if let Ok(mut m) = ONLINE.lock() {
        m.learn(signal, ctx, feats);
    }
}

pub fn online_stats() -> OnlineStats {
    ONLINE.lock().map(|mut m| m.stats()).unwrap_or_default()
}

pub fn online_reset() -> std::io::Result<()> {
    if let Ok(mut m) = ONLINE.lock() {
        m.reset()?;
    }
    Ok(())
}

pub fn personal_slip_discount(kind: u8, want: char, got: char) -> f32 {
    ONLINE
        .lock()
        .map(|mut m| m.slip_discount(kind, want, got))
        .unwrap_or(0.0)
}

pub fn personal_pair_bonus(prev: &str, word: &str) -> f32 {
    ONLINE
        .lock()
        .map(|mut m| m.pair_bonus(prev, word))
        .unwrap_or(0.0)
}

pub fn observe_personal_pair(prev: &str, word: &str) {
    if let Ok(mut m) = ONLINE.lock() {
        m.observe_pair(prev, word);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn pretrained_mlp_recognizes_morphology_and_wrong_layout() {
        let (params, bytes) = model_info();
        assert!(params > 60_000);
        assert!(
            bytes < 100_000,
            "model should stay compact (<100KB), got {bytes}"
        );

        // Valid words & Russian neologisms with productive endings.
        for word in [
            "привет",
            "окончания",
            "задеплоили",
            "пофиксишь",
            "скриншотить",
            "рефакторим",
        ] {
            let p = morph_probs(word);
            assert!(
                p[Lang::Ru.idx()] > 0.70,
                "expected RU for {word}, got probs {p:?}"
            );
        }
        for word in ["working", "beautiful", "development", "refactoring"] {
            let p = morph_probs(word);
            assert!(
                p[Lang::Us.idx()] > 0.50,
                "expected US for {word}, got probs {p:?}"
            );
        }
        for word in ["français", "bonjour", "développement", "aujourd"] {
            let p = morph_probs(word);
            assert!(
                p[Lang::Fr.idx()] > 0.45,
                "expected FR for {word}, got probs {p:?}"
            );
        }
        for word in ["können", "entwicklung", "möglichkeit", "straße"] {
            let p = morph_probs(word);
            assert!(
                p[Lang::De.idx()] > 0.45,
                "expected DE for {word}, got probs {p:?}"
            );
        }
        for word in ["español", "mañana", "desarrollo", "trabajando"] {
            let p = morph_probs(word);
            assert!(
                p[Lang::Es.idx()] > 0.45,
                "expected ES for {word}, got probs {p:?}"
            );
        }
        // Wrong-layout strings should be classified as gibberish/wrong-layout.
        for bad in [
            "ghbdtn",
            "xnj,s",
            "hf,jnf.",
            "pfdtgkjbkb",
            "руддщ",
            "k;nnen",
            "frqn9qis",
        ] {
            let p = morph_probs(bad);
            assert!(
                p[5] > 0.50,
                "expected gibberish/wrong-layout for {bad}, got probs {p:?}"
            );
        }
    }

    #[test]
    fn online_learner_adapts_privately_on_undo_and_manual() {
        let mut learner = OnlineLearner::in_memory();
        let feats = DecisionFeatures {
            p_tgt_morph: 0.92,
            p_src_morph: 0.04,
            p_gib_src: 0.88,
            p_gib_tgt: 0.03,
            ngram_margin: 0.6,
            has_punct_letter: false,
            in_lexicon: false,
            is_typo: false,
            len_norm: 0.5,
        };
        let undo_ctx = FeedbackCtx {
            orig: "myword",
            repl: "ьнцщкв",
            primary: Lang::Us,
            secondary: Lang::Ru,
            app_class: "telegram",
        };
        let base = 0.91;
        assert!(
            (learner.adjusted_confidence(base, undo_ctx, feats) - base).abs() < 1e-6,
            "fresh model must be neutral"
        );

        // Two undos should push confidence well below base for that word/ending & app.
        learner.learn(0, undo_ctx, feats);
        learner.learn(0, undo_ctx, feats);
        let after_undo = learner.adjusted_confidence(base, undo_ctx, feats);
        assert!(
            after_undo < 0.78,
            "confidence should drop after undos, got {after_undo}"
        );

        // Manual Shift×2 on a different pattern boosts its confidence!
        let manual_ctx = FeedbackCtx {
            orig: "pfdtgkjbkb",
            repl: "задеплоили",
            primary: Lang::Us,
            secondary: Lang::Ru,
            app_class: "firefox",
        };
        let low_base = 0.84;
        learner.learn(2, manual_ctx, feats);
        learner.learn(2, manual_ctx, feats);
        let after_manual = learner.adjusted_confidence(low_base, manual_ctx, feats);
        assert!(
            after_manual > low_base + 0.05,
            "confidence should rise after manual Shift×2, got {after_manual}"
        );
    }
}
