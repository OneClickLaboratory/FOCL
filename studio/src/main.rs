// FOCL Studio - редактор игр платформы FOCL.
//
// Игры публикуются в каталог игр платформы (user://games - "сервер"),
// а не в код самой платформы: FOCL - это хаб/движок, игры приходят извне.
// Игра при запуске перепроверяет хеш и политику безопасности каждой игры.
//
// Команды:
//   focl-studio new <id> <название> [автор]   - создать проект
//   focl-studio validate <id>                 - проверить политику безопасности
//   focl-studio register <id>                 - опубликовать в каталоге
//   focl-studio remove <id>                   - убрать из каталога
//   focl-studio list                          - список опубликованных игр
//   focl-studio where                         - показать каталог игр
// Опция: --games-dir <путь>  - другой каталог (по умолчанию user://games)
//
// Без внешних крейтов - только std.

use std::env;
use std::fs;
use std::path::{Path, PathBuf};
use std::process;

// === Политика безопасности. Должна совпадать со scripts/custom_guard.gd ===
const FORBIDDEN: &[&str] = &[
    "FileAccess", "DirAccess", "OS.", "Engine", "ProjectSettings",
    "ResourceLoader", "Resource", "ClassDB", "GDScript", "Script",
    "Object", "PackedScene", "SceneTree", "Viewport",
    "add_focls", "Anticheat", "Game.",
    "focls",
    "get_tree(", "get_parent(", "get_node(", "get_child(", "add_child(",
    "queue_free", ".free(", "set_script", "load(", "preload(", ".new(",
    "change_scene", "call(", "callv(", "set(", "get(", "connect(",
    "await ", "Input.", "static var",
];
const MAX_LINES: usize = 400;
const MAX_BYTES: usize = 30000;
const GAME_BASE: &str = "extends \"res://scripts/custom_game.gd\"";

// === Хеш FNV-1a (32 бита) - совпадает со scripts/custom_guard.gd ===
fn fnv32(bytes: &[u8]) -> u32 {
    let mut h: u32 = 2166136261;
    for &b in bytes {
        h ^= b as u32;
        h = h.wrapping_mul(16777619);
    }
    h
}

fn main() {
    let args: Vec<String> = env::args().collect();
    if args.len() < 2 {
        print_help();
        process::exit(0);
    }
    let cmd = args[1].as_str();
    let code = match cmd {
        "new" if args.len() >= 4 => {
            let author = if args.len() > 4 { args[4].as_str() } else { "неизвестный автор" };
            cmd_new(&args[2], &args[3], author)
        }
        "validate" if args.len() >= 3 => cmd_validate(&args[2]),
        "register" if args.len() >= 3 => cmd_register(&args[2]),
        "remove" if args.len() >= 3 => cmd_remove(&args[2]),
        "cosmetic" if args.len() >= 6 => {
            let price: i64 = if args.len() > 6 {
                args[6].parse().unwrap_or(0)
            } else {
                0
            };
            let author = if args.len() > 7 { args[7].as_str() } else { "студия" };
            cmd_cosmetic(&args[2], &args[3], &args[4], &args[5], price, author)
        }
        "wallet" if args.len() >= 3 => cmd_wallet(&args[2]),
        "withdraw" if args.len() >= 4 => {
            let amount: i64 = args[3].parse().unwrap_or(0);
            cmd_withdraw(&args[2], amount)
        }
        "list" => cmd_list(),
        "where" => {
            println!("Каталог игр: {}", games_dir().display());
            0
        }
        "help" | "--help" | "-h" => {
            print_help();
            0
        }
        _ => {
            println!("Неизвестная команда. focl-studio help - справка.");
            1
        }
    };
    process::exit(code);
}

fn print_help() {
    println!("FOCL Studio v1.1 - создание игр для платформы FOCL (хаб/движок)");
    println!("Игры публикуются в каталог игр платформы (user://games).");
    println!();
    println!("  focl-studio new <id> <название> [автор]   создать проект (id: a-z0-9_)");
    println!("  focl-studio validate <id>                 проверка политики безопасности");
    println!("  focl-studio register <id>                 опубликовать в каталоге");
    println!("  focl-studio remove <id>                   убрать из каталога");
    println!("  focl-studio list                          список опубликованных игр");
    println!("  focl-studio where                         путь каталога игр");
    println!("  focl-studio cosmetic <id> <название> <slot> <#цвет> [цена] [автор]");
    println!("        создать шмот: slot = body/hat/cape/glasses");
    println!("  focl-studio wallet <автор>                кошелёк автора (роялти 60%)");
    println!("  focl-studio withdraw <автор> <сумма>      заявка на вывод (от 100)");
    println!("Опция: --games-dir <путь>");
}

// ---------- каталог игр (эмуляция сервера) ----------
fn user_data_dir() -> PathBuf {
    #[cfg(target_os = "windows")]
    {
        let base = env::var("APPDATA").unwrap_or_else(|_| ".".into());
        PathBuf::from(base).join("Godot").join("app_userdata").join("Roblox Clone")
    }
    #[cfg(target_os = "macos")]
    {
        let home = env::var("HOME").unwrap_or_else(|_| ".".into());
        PathBuf::from(home).join("Library/Application Support/Godot/app_userdata/Roblox Clone")
    }
    #[cfg(not(any(target_os = "windows", target_os = "macos")))]
    {
        let home = env::var("HOME").unwrap_or_else(|_| ".".into());
        PathBuf::from(home).join(".local/share/Godot/app_userdata/Roblox Clone")
    }
}

fn games_dir() -> PathBuf {
    let args: Vec<String> = env::args().collect();
    if let Some(pos) = args.iter().position(|a| a == "--games-dir") {
        if pos + 1 < args.len() {
            return PathBuf::from(&args[pos + 1]);
        }
    }
    user_data_dir().join("games")
}

fn dir(id: &str) -> PathBuf {
    games_dir().join(id)
}
fn manifest_path(id: &str) -> PathBuf {
    dir(id).join("manifest.json")
}
fn script_path(id: &str) -> PathBuf {
    dir(id).join("place.gd")
}
fn registry_path() -> PathBuf {
    games_dir().join("registry.jsonl")
}
fn res_script_path(id: &str) -> String {
    format!("user://games/{}/place.gd", id)
}

// ---------- валидация имени/строк ----------
fn id_ok(id: &str) -> bool {
    id.len() >= 3
        && id.len() <= 24
        && id.chars().all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == '_')
}

fn sanitize(s: &str, max: usize) -> Option<String> {
    let trimmed = s.trim();
    if trimmed.is_empty()
        || trimmed.chars().count() > max
        || trimmed.contains('"')
        || trimmed.contains('\\')
        || trimmed.contains('\n')
        || trimmed.to_lowercase().contains("focls")
    {
        return None;
    }
    Some(trimmed.to_string())
}

// ---------- манифест ----------
struct Manifest {
    id: String,
    name: String,
    author: String,
    desc: String,
}

fn read_manifest(id: &str) -> Result<Manifest, String> {
    if !id_ok(id) {
        return Err("id должен быть a-z0-9_ и длиной 3-24".into());
    }
    let path = manifest_path(id);
    let text = fs::read_to_string(&path)
        .map_err(|_| format!("manifest.json не найден: {}", path.display()))?;
    let field = |key: &str| -> Option<String> {
        let pat = format!("\"{}\": \"", key);
        let start = text.find(&pat)? + pat.len();
        let end = text[start..].find('"')? + start;
        Some(text[start..end].to_string())
    };
    Ok(Manifest {
        id: id.to_string(),
        name: field("name").ok_or("в манифесте нет name")?,
        author: field("author").ok_or("в манифесте нет author")?,
        desc: field("desc").unwrap_or_default(),
    })
}

// ---------- политика безопасности ----------
fn validate_script(text: &str) -> Vec<String> {
    let mut errs: Vec<String> = Vec::new();
    if text.len() > MAX_BYTES {
        errs.push(format!("файл больше {} КБ", MAX_BYTES / 1024));
    }
    let lines: Vec<&str> = text.split('\n').collect();
    if lines.len() > MAX_LINES {
        errs.push(format!("файл длиннее {} строк", MAX_LINES));
    }
    let mut first = String::new();
    for (i, l) in lines.iter().enumerate() {
        let stripped = l.trim();
        if stripped.is_empty() || stripped.starts_with('#') {
            continue; // комментарии не исполняются
        }
        if first.is_empty() {
            first = stripped.to_string();
        }
        let lower = l.to_lowercase();
        for tok in FORBIDDEN {
            if *tok == "focls" {
                if lower.contains("focls") {
                    errs.push(format!(
                        "строка {}: запрещено упоминание focls (донат-валюта)",
                        i + 1
                    ));
                }
            } else if l.contains(tok) {
                errs.push(format!("строка {}: запрещено {}", i + 1, tok));
            }
        }
    }
    if first != GAME_BASE {
        errs.push(format!("первая строка кода должна быть: {}", GAME_BASE));
    }
    errs
}

// ---------- реестр ----------
fn read_registry(root: &Path) -> Vec<(String, String)> {
    let mut res: Vec<(String, String)> = Vec::new();
    if let Ok(text) = fs::read_to_string(registry_path(root)) {
        for line in text.lines() {
            let l = line.trim();
            if l.is_empty() {
                continue;
            }
            let id = extract_str(l, "id").unwrap_or_default();
            res.push((id, l.to_string()));
        }
    }
    res
}

fn extract_str(text: &str, key: &str) -> Option<String> {
    let pat = format!("\"{}\": \"", key);
    let start = text.find(&pat)? + pat.len();
    let end = text[start..].find('"')? + start;
    Some(text[start..end].to_string())
}

fn extract_num(text: &str, key: &str) -> Option<i64> {
    let pat = format!("\"{}\": ", key);
    let start = text.find(&pat)? + pat.len();
    let digits: String = text[start..].chars().take_while(|c| c.is_ascii_digit()).collect();
    if digits.is_empty() {
        None
    } else {
        digits.parse().ok()
    }
}

// ---------- кошелёк автора (роялти 60%) ----------
fn payouts_path() -> PathBuf {
    user_data_dir().join("payouts.json")
}

fn author_balance(author: &str) -> i64 {
    let text = match fs::read_to_string(payouts_path()) {
        Ok(t) => t,
        Err(_) => return 0,
    };
    let b = match text.find("\"balances\":") {
        Some(p) => p + "\"balances\":".len(),
        None => return 0,
    };
    let seg = &text[b..];
    let pat = format!("\"{}\": ", author);
    let start = match seg.find(&pat) {
        Some(p) => p + pat.len(),
        None => return 0,
    };
    let digits: String = seg[start..].chars().take_while(|c| c.is_ascii_digit()).collect();
    digits.parse().unwrap_or(0)
}

fn cmd_wallet(author: &str) -> i32 {
    println!("Кошелёк автора '{}':", author);
    println!("  Доступно к выводу: {} Focls", author_balance(author));
    println!("  Вывод: от 100 Focls, после подтверждения админом платформы");
    println!("  focl-studio withdraw {} <сумма>", author);
    0
}

fn cmd_withdraw(author: &str, amount: i64) -> i32 {
    if amount < 100 {
        eprintln!("Ошибка: минимальная сумма вывода - 100 Focls");
        return 1;
    }
    if amount > author_balance(author) {
        eprintln!("Ошибка: на кошельке только {} Focls", author_balance(author));
        return 1;
    }
    let path = games_dir().join("withdraw_requests.jsonl");
    let line = format!("{{\"author\": \"{}\", \"amount\": {}, \"at\": \"studio\"}}", author, amount);
    let mut out = match fs::read_to_string(&path) {
        Ok(t) => t,
        Err(_) => String::new(),
    };
    out.push_str(&line);
    out.push('\n');
    fs::write(&path, out).ok();
    println!("✔ Заявка на вывод {} Focls отправлена. Ждёт подтверждения админа платформы.", amount);
    0
}

fn write_registry(registry: &[(String, String)]) {
    let mut out = String::new();
    for (_, line) in registry {
        out.push_str(line);
        out.push('\n');
    }
    fs::write(registry_path(), out).ok();
}

// ---------- команды ----------
fn cosmetics_path() -> PathBuf {
    games_dir().join("cosmetics.jsonl")
}

fn cmd_cosmetic(id: &str, name: &str, slot: &str, hex: &str, price: i64, author: &str) -> i32 {
    if !id_ok(id) {
        eprintln!("Ошибка: id должен быть a-z0-9_ и длиной 3-24");
        return 1;
    }
    let name = match sanitize(name, 32) {
        Some(n) => n,
        None => return eprintln_err("название содержит запрещённые символы"),
    };
    let author = match sanitize(author, 24) {
        Some(a) => a,
        None => return eprintln_err("автор содержит запрещённые символы"),
    };
    if !["body", "hat", "cape", "glasses"].contains(&slot) {
        eprintln!("Ошибка: slot должен быть body / hat / cape / glasses");
        return 1;
    }
    let c = hex.trim().to_lowercase();
    if !(c.starts_with('#') && c.len() == 7 && c[1..].chars().all(|ch| ch.is_ascii_hexdigit())) {
        eprintln!("Ошибка: цвет в формате #rrggbb, например #ff8800");
        return 1;
    }
    if !(0..=10000).contains(&price) {
        eprintln!("Ошибка: цена 0..10000");
        return 1;
    }
    let entry = format!(
        "{{\"id\": \"{}\", \"name\": \"{}\", \"slot\": \"{}\", \"color\": \"{}\", \"price\": {}, \"author\": \"{}\"}}",
        id, name, slot, c, price, author
    );
    let mut registry = read_registry_generic(&cosmetics_path(), "id");
    registry.retain(|(rid, _)| rid != id);
    registry.push((id.to_string(), entry));
    write_registry_generic(&cosmetics_path(), &registry);
    println!("✔ Косметика '{}' ({}, {}) опубликована за {} Focls", name, slot, c, price);
    println!("  Перезапусти FOCL - она появится в магазине.");
    0
}

fn eprintln_err(msg: &str) -> i32 {
    eprintln!("Ошибка: {}", msg);
    1
}

fn read_registry_generic(path: &Path, key: &str) -> Vec<(String, String)> {
    let mut res: Vec<(String, String)> = Vec::new();
    if let Ok(text) = fs::read_to_string(path) {
        for line in text.lines() {
            let l = line.trim();
            if l.is_empty() {
                continue;
            }
            let id = extract_str(l, key).unwrap_or_default();
            res.push((id, l.to_string()));
        }
    }
    res
}

fn write_registry_generic(path: &Path, registry: &[(String, String)]) {
    let mut out = String::new();
    for (_, line) in registry {
        out.push_str(line);
        out.push('\n');
    }
    fs::write(path, out).ok();
}

fn cmd_new(id: &str, name: &str, author: &str) -> i32 {
    if !id_ok(id) {
        eprintln!("Ошибка: id должен быть a-z0-9_ и длиной 3-24");
        return 1;
    }
    let (name, author) = match (sanitize(name, 32), sanitize(author, 24)) {
        (Some(n), Some(a)) => (n, a),
        _ => {
            eprintln!("Ошибка: название/автор содержат запрещённые символы (кавычки, слэши, слово focls)");
            return 1;
        }
    };
    let d = dir(id);
    if d.exists() {
        eprintln!("Ошибка: проект {} уже существует", id);
        return 1;
    }
    if fs::create_dir_all(&d).is_err() {
        eprintln!("Ошибка: не удалось создать папку проекта");
        return 1;
    }
    let manifest = format!(
        "{{\n  \"id\": \"{}\",\n  \"name\": \"{}\",\n  \"author\": \"{}\",\n  \"desc\": \"Новая игра. Опиши её в манифесте.\"\n}}\n",
        id, name, author
    );
    fs::write(manifest_path(id), manifest).ok();
    let template = format!(
        "extends \"res://scripts/custom_game.gd\"\n## {}\n## Автор: {}. Создано в FOCL Studio.\n\nfunc _ready() -> void:\n\tapi.set_spawn(Vector3(0, 1.5, 0))\n\tapi.add_sign(\"Добро пожаловать в {}!\", Vector3(0, 4, 0))\n\tapi.show_toast(\"Игра запущена!\")\n\tapi.add_visual_box(Vector3(0, 0.5, -6), Vector3(1, 1, 1), Color(1.0, 0.8, 0.2))\n",
        name, author, name
    );
    fs::write(script_path(id), template).ok();
    println!("Проект '{}' создан: {}", name, d.display());
    println!("  place.gd       - твой код (api.* - безопасный доступ)");
    println!("  manifest.json  - название, автор, описание");
    println!("Дальше: focl-studio validate {} -> focl-studio register {}", id, id);
    0
}

fn cmd_validate(id: &str) -> i32 {
    let manifest = match read_manifest(id) {
        Ok(m) => m,
        Err(e) => {
            eprintln!("Ошибка: {}", e);
            return 1;
        }
    };
    let text = match fs::read_to_string(script_path(id)) {
        Ok(t) => t,
        Err(_) => {
            eprintln!("Ошибка: place.gd не найден");
            return 1;
        }
    };
    let errs = validate_script(&text);
    if errs.is_empty() {
        println!(
            "\u{2714} {} («{}» от {}) прошёл политику безопасности",
            manifest.id, manifest.name, manifest.author
        );
        println!("  Хеш для реестра: {}", fnv32(text.as_bytes()));
        0
    } else {
        println!("✖ Нарушения политики ({}):", errs.len());
        for e in errs {
            println!("  - {}", e);
        }
        1
    }
}

fn cmd_register(id: &str) -> i32 {
    let manifest = match read_manifest(id) {
        Ok(m) => m,
        Err(e) => {
            eprintln!("Ошибка: {}", e);
            return 1;
        }
    };
    let text = match fs::read_to_string(script_path(id)) {
        Ok(t) => t,
        Err(_) => {
            eprintln!("Ошибка: place.gd не найден");
            return 1;
        }
    };
    let errs = validate_script(&text);
    if !errs.is_empty() {
        println!("✖ Регистрация отклонена - нарушена политика безопасности:");
        for e in errs {
            println!("  - {}", e);
        }
        return 1;
    }
    let hash = fnv32(text.as_bytes());
    let mut registry = read_registry();
    registry.retain(|(rid, _)| rid != id);
    let entry = format!(
        "{{\"id\": \"{}\", \"name\": \"{}\", \"author\": \"{}\", \"desc\": \"{}\", \"script\": \"{}\", \"hash\": {}}}",
        manifest.id, manifest.name, manifest.author, manifest.desc, res_script_path(id), hash
    );
    registry.push((id.to_string(), entry));
    write_registry(&registry);
    println!("✔ Игра '{}' опубликована в каталоге платформы!", manifest.name);
    println!("  id: {} | хеш: {} | политика: пройдена", id, hash);
    println!("  Перезапусти FOCL - игра появится в витрине главного меню.");
    0
}

fn cmd_remove(id: &str) -> i32 {
    let mut registry = read_registry();
    let before = registry.len();
    registry.retain(|(rid, _)| rid != id);
    if registry.len() == before {
        println!("Игра {} не найдена в каталоге", id);
        return 1;
    }
    write_registry(&registry);
    println!("Игра {} убрана из каталога (файлы проекта остались)", id);
    0
}

fn cmd_list() -> i32 {
    let registry = read_registry();
    if registry.is_empty() {
        println!("Каталог пуст. Создай: focl-studio new <id> <название>");
        return 0;
    }
    println!("Опубликованные игры ({}):", registry.len());
    for (_, line) in &registry {
        let name = extract_str(line, "name").unwrap_or_default();
        let author = extract_str(line, "author").unwrap_or_default();
        let hash = extract_num(line, "hash").unwrap_or(0);
        println!("  {} - от {} [хеш {}]", name, author, hash);
    }
    0
}
