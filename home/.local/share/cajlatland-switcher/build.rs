use std::{collections::BTreeSet, env, fs, io::Write, path::PathBuf};

fn main() {
    let out = PathBuf::from(env::var_os("OUT_DIR").unwrap());
    let mut words = BTreeSet::new();
    println!("cargo:rerun-if-env-changed=CAJLATLAND_DICT_DIR");
    let system = PathBuf::from("/usr/share/hunspell");
    let local =
        PathBuf::from(env::var_os("HOME").unwrap()).join(".local/share/cajlatland-switcher/dicts");
    let dir = env::var_os("CAJLATLAND_DICT_DIR")
        .map(PathBuf::from)
        .unwrap_or_else(|| {
            if system.join("ru_RU.dic").is_file() {
                system
            } else {
                local
            }
        });
    for lang in ["ru_RU", "en_US"] {
        let dict = dir.join(format!("{lang}.dic"));
        println!("cargo:rerun-if-changed={}", dict.display());
        let key = if lang == "ru_RU" {
            "CS_DICT_RU"
        } else {
            "CS_DICT_EN"
        };
        println!("cargo:rustc-env={key}={}", dict.display());
        if let Ok(text) = fs::read_to_string(dict) {
            for entry in text.lines().skip(1) {
                let word = entry.split(['/', ' ', '\t']).next().unwrap_or("");
                if word.chars().count() >= 3 && word.chars().all(char::is_lowercase) {
                    words.insert(word.to_owned());
                }
            }
        }
    }
    let mut data = fs::File::create(out.join("words")).unwrap();
    let mut index = fs::File::create(out.join("offsets")).unwrap();
    let mut data_size = 0u32;
    let mut previous = String::new();
    for (i, word) in words.into_iter().enumerate() {
        let shared = if i % 16 == 0 {
            index.write_all(&data_size.to_le_bytes()).unwrap();
            0
        } else {
            let n = previous
                .bytes()
                .zip(word.bytes())
                .take(255)
                .take_while(|(a, b)| a == b)
                .count();
            data.write_all(&[n as u8]).unwrap();
            data_size += 1;
            n
        };
        let suffix = &word.as_bytes()[shared..];
        data.write_all(suffix).unwrap();
        data.write_all(&[0]).unwrap();
        data_size += suffix.len() as u32 + 1;
        previous = word;
    }
    index.write_all(&data_size.to_le_bytes()).unwrap();
}
