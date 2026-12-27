use cajlatland_switcher::{neural, Engine, Lang, Options};
use std::{
    env, fs,
    io::{self, Read, Write},
};
fn run() -> Result<(), Box<dyn std::error::Error>> {
    let mut args = env::args().skip(1);
    match args.next().as_deref() {
        None | Some("--help") => {
            println!("cajlatland-switcher correct [--primary us|ru|fr|de|es] [--secondary ru|us|fr|de|es] [--no-layout] [--no-typos] [--no-ai] [--threshold 0..1] [--min-length N] [--exclude-file PATH]\ncajlatland-switcher ai-stats | ai-reset | ai-inspect <word>\nUTF-8: stdin → stdout");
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
        Some("correct") => (),
        _ => return Err("unknown command; see --help".into()),
    }
    let mut options = Options::default();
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
