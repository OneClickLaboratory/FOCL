// FOCL Fake Cheat (Rust, без зависимостей) - учебный наивный чит.
// Правит число Focls в профилях прямо в JSON-тексте ("хирургия строки"),
// подпись НЕ пересчитывает - античит ловит такое по подписи.
//
// Сборка и запуск:
//   cd cheats && cargo build --release
//   ./target/release/focl-cheat 999999
//
// Полный аналог (наивный + смарт-режим с пересчётом подписи) - в cheat.py.

use std::env;
use std::fs;

fn patch_money(text: &str, money: i64) -> (String, usize) {
    let key = "\"focls\":";
    let mut out = String::with_capacity(text.len() + 8);
    let mut count = 0;
    let mut rest = text;
    while let Some(pos) = rest.find(key) {
        let (before, after) = rest.split_at(pos + key.len());
        out.push_str(before);
        let digits: String = after.chars().take_while(|c| c.is_ascii_digit()).collect();
        if !digits.is_empty() {
            out.push_str(&money.to_string());
            rest = &after[digits.len()..];
            count += 1;
        } else {
            rest = after;
        }
    }
    out.push_str(rest);
    (out, count)
}

fn main() {
    let args: Vec<String> = env::args().collect();
    let money: i64 = if args.len() > 1 {
        args[1].parse().unwrap_or(999999)
    } else {
        999999
    };
    let base = env::var("APPDATA").unwrap_or_else(|_| {
        env::var("HOME").unwrap_or_else(|_| ".".into())
    });
    let dir = format!("{}\\Godot\\app_userdata\\Roblox Clone", base);
    let entries = match fs::read_dir(&dir) {
        Ok(e) => e,
        Err(_) => {
            println!("Папка профилей не найдена: {}", dir);
            return;
        }
    };
    for entry in entries.flatten() {
        let name = entry.file_name().to_string_lossy().to_string();
        if !(name.starts_with("profile_") && name.ends_with(".json")) {
            continue;
        }
        let path = entry.path();
        let text = match fs::read_to_string(&path) {
            Ok(t) => t,
            Err(_) => continue,
        };
        let (patched, count) = patch_money(&text, money);
        if count > 0 {
            fs::write(&path, patched).ok();
            println!("{}: заменено {} полей focls (подпись сломана - античит заметит)", name, count);
        }
    }
}
