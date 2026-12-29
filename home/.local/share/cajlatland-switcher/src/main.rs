use cajlatland_switcher::{neural, Engine, EngineMode, Lang, Options};
use std::{
    env, fs,
    io::{self, Read, Write},
};
fn run() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = env::args().skip(1);
    match args.next().as_deref() {
        None | Some("--help") => {
            println!("cajlatland-switcher correct [--primary us|ru|fr|de|es] [--secondary ru|us|fr|de|es] [--engine lite|lm] [--commas] [--no-layout] [--no-typos] [--no-ai] [--no-mixed-caps] [--no-spacing] [--no-grammar] [--threshold 0..1] [--min-length N] [--exclude-file PATH]\ncajlatland-switcher ai-stats | ai-reset | ai-inspect <word> | ai-teach <0|1|2> <orig> <repl> [primary] [secondary]\nUTF-8: stdin → stdout");
            return Ok(());
        }
        Some("--version") => {
            println!("cajlatland-switcher {}", env!("CARGO_PKG_VERSION"));
            return Ok(());
        }
        Some("ai-stats") => {
            let (params, bytes) = neural::model_info();
            let st = neural::online_stats();
            let decided = st.accepted + st.undone;
            let accuracy = if decided > 0 {
                (st.accepted as f64 / decided as f64) * 100.0
            } else {
                100.0
            };
            println!(
                "{{\"model\":\"MorphMLP-5L\",\"params\":{params},\"static_bytes\":{bytes},\"updates\":{},\"accepted\":{},\"undone\":{},\"manual\":{},\"active_weights\":{},\"online_bytes\":{},\"accuracy\":{accuracy:.1}}}",
                st.updates, st.accepted, st.undone, st.manual, st.active_weights, st.file_bytes
            );
            return Ok(());
        }
        Some("ai-reset") => {
            neural::online_reset()?;
            println!("ok");
            return Ok(());
        }
        Some("ai-inspect") => {
            let word = args.next().ok_or("missing word for ai-inspect")?;
            let p = neural::morph_probs(&word);
            println!(
                "{{\"word\":\"{}\",\"us\":{:.4},\"ru\":{:.4},\"fr\":{:.4},\"de\":{:.4},\"es\":{:.4},\"gibberish\":{:.4}}}",
                word.replace('"', "\\\""),
                p[0],
                p[1],
                p[2],
                p[3],
                p[4],
                p[5]
            );
            return Ok(());
        }
        Some("ai-teach") => {
            let sig: u8 = args.next().ok_or("missing signal")?.parse()?;
            let orig = args.next().ok_or("missing orig word")?;
            let repl = args.next().ok_or("missing repl word")?;
            let primary = args
                .next()
                .and_then(|s| Lang::parse(&s))
                .unwrap_or(Lang::Us);
            let secondary = args
                .next()
                .and_then(|s| Lang::parse(&s))
                .unwrap_or(Lang::Ru);
            let p_orig = neural::morph_probs(&orig);
            let p_repl = neural::morph_probs(&repl);
            let feats = neural::DecisionFeatures {
                p_tgt_morph: p_repl[secondary.idx()].max(p_repl[primary.idx()]),
                p_src_morph: p_orig[primary.idx()].max(p_orig[secondary.idx()]),
                p_gib_src: p_orig[5],
                p_gib_tgt: p_repl[5],
                ngram_margin: 0.4,
                has_punct_letter: false,
                in_lexicon: false,
                is_typo: sig != 0 && orig != repl,
                len_norm: (repl.chars().count().min(16) as f32) / 16.0,
            };
            let ctx = neural::FeedbackCtx {
                orig: &orig,
                repl: &repl,
                primary,
                secondary,
                app_class: "",
            };
            neural::online_learn(sig, ctx, feats);
            println!("ok");
            return Ok(());
        }
        Some("correct") => (),
        _ => return Err("unknown command; see --help".into()),
    }
    let mut options = Options {
        use_user_dict: true,
        ..Options::default()
    };
    let mut file = None;
    while let Some(flag) = args.next() {
        match flag.as_str() {
            "--primary" => {
                let code = args.next().ok_or("missing primary language")?;
                options.primary = Lang::parse(&code).ok_or("unknown primary language")?;
            }
            "--secondary" => {
                let code = args.next().ok_or("missing secondary language")?;
                options.secondary = Lang::parse(&code).ok_or("unknown secondary language")?;
            }
            "--no-layout" => options.layout = false,
            "--no-typos" => options.typos = false,
            "--no-ai" => options.ai = false,
            "--engine" => {
                let mode = args.next().ok_or("missing engine mode")?;
                options.engine_mode =
                    EngineMode::parse(&mode).ok_or("unknown engine mode (use lite or lm)")?;
            }
            "--commas" => options.commas = true,
            "--no-mixed-caps" => options.mixed_caps = false,
            "--no-spacing" => options.spacing = false,
            "--no-grammar" => options.grammar = false,
            "--threshold" => {
                options.threshold = args.next().ok_or("missing threshold")?.parse()?;
                if !(0.0..=1.0).contains(&options.threshold) {
                    return Err("threshold outside 0..1".into());
                }
            }
            "--min-length" => options.min_length = args.next().ok_or("missing length")?.parse()?,
            "--exclude-file" => file = Some(args.next().ok_or("missing path")?),
            _ => return Err("unknown option".into()),
        }
    }
    if options.primary == options.secondary {
        options.secondary = if options.primary == Lang::Ru {
            Lang::Us
        } else {
            Lang::Ru
        };
    }
    let mut engine = Engine::new(options);
    if let Some(path) = file {
        for word in fs::read_to_string(path)?.split_whitespace() {
            engine.exclude(word);
        }
    }
    let mut input = String::new();
    io::stdin()
        .take(1024 * 1024 + 1)
        .read_to_string(&mut input)?;
    if input.len() > 1024 * 1024 {
        return Err("input exceeds 1 MiB".into());
    }
    io::stdout().write_all(engine.correct(&input).as_bytes())?;
    Ok(())
}
fn main() {
    if let Err(e) = run() {
        eprintln!("cajlatland-switcher: {e}");
        std::process::exit(1);
    }
}
