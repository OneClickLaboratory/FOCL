#!/usr/bin/env python3
"""
FOCL Fake Cheat - учебный чит для проверки античита.

Запуск (из папки проекта):
    python cheats/cheat.py --status              # показать профили
    python cheats/cheat.py --money 999999        # накрутка Focls (наивно)
    python cheats/cheat.py --money 999999 --smart   # накрутка с пересчётом подписи
    python cheats/cheat.py --unlock              # разблокировать все скины/товары
    python cheats/cheat.py --money 999999 --unlock --smart

Что поймает античит:
  --money (наивно)      -> подпись не совпадает -> БАН
  --money --smart       -> подпись сходится, но сумма невероятная -> БАН
  --unlock (наивно)     -> подпись не совпадает -> БАН
  --unlock --smart      -> правдоподобно и подпись сходится -> ПРОЙДЁТ (так и задумано:
                           учебный античит ловит деньги и скорость, а не всё на свете)

Бан снимается в консоли игры (Ё/F1): unban
"""
import argparse
import hashlib
import json
import os

SALT = "FOCL::anti-cheat::v1::7f3a"  # да, он лежит в исходниках игры - как и в реальных играх
APP_DIR = os.path.join(
    os.environ.get("APPDATA", os.path.expanduser("~")),
    "Godot", "app_userdata", "Roblox Clone",
)

UNLOCK_ITEMS = [
    "skin_red", "skin_green", "skin_purple", "skin_black", "skin_gold",
    "carpet", "wpn_smg", "wpn_shotgun", "wpn_sniper",
    "up_armor", "up_regen", "up_x2",
    "pass_damage", "pass_reload", "pass_skulls", "pass_crit", "pass_armor",
    "vip",
]


def sign_payload(data):
    items = ",".join(data.get("items", []))
    owned = ",".join(data.get("owned", []))
    cos_pairs = sorted("%s:%s" % (k, v) for k, v in data.get("cos", {}).items())
    raw = "%s|%d|%s|%s|%s|%d|%s|%s" % (
        SALT, int(data.get("focls", 0)), data.get("equipped", ""),
        items, owned, len(data.get("place_data", {})),
        "|".join(cos_pairs), data.get("pin_hash", ""),
    )
    return hashlib.sha256(raw.encode("utf-8")).hexdigest()[:32]


def profiles():
    if not os.path.isdir(APP_DIR):
        return []
    return sorted(
        f for f in os.listdir(APP_DIR)
        if f.startswith("profile_") and f.endswith(".json")
    )


def load(name):
    path = os.path.join(APP_DIR, name)
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save(name, raw):
    path = os.path.join(APP_DIR, name)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(raw, f, ensure_ascii=False)


def edit(name, args):
    raw = load(name)
    if "data" in raw:
        data = raw["data"]
    elif "focls" in raw:
        data = raw  # старый формат
    else:
        print("  %s: неизвестный формат, пропущен" % name)
        return

    if args.money is not None:
        data["focls"] = args.money
    if args.unlock:
        data["owned"] = list(UNLOCK_ITEMS)
        data["items"] = list(UNLOCK_ITEMS)
        data["equipped"] = "skin_gold"

    if data is raw:
        raw = dict(raw)
    # наивный чит ломает подпись; --smart имитирует чит, который нашёл соль в исходниках
    raw["data"] = data
    raw["sig"] = sign_payload(data) if args.smart else "0" * 32
    save(name, raw)
    print("  %s: focls=%s unlock=%s smart=%s" % (name, data.get("focls"), args.unlock, args.smart))


def status():
    print("Папка профилей:", APP_DIR)
    for name in profiles():
        raw = load(name)
        data = raw.get("data", raw)
        ok = raw.get("sig") == sign_payload(data) if "sig" in raw else "старый формат"
        print("  %-32s focls=%-8s подпись=%s" % (name, data.get("focls"), "OK" if ok is True else ("БИТАЯ" if ok is False else ok)))


def main():
    parser = argparse.ArgumentParser(description="FOCL Fake Cheat")
    parser.add_argument("--money", type=int, default=None, help="сколько Focls поставить")
    parser.add_argument("--unlock", action="store_true", help="разблокировать скины и товары")
    parser.add_argument("--smart", action="store_true", help="пересчитать подпись (чит знал соль)")
    parser.add_argument("--status", action="store_true", help="показать профили и подписи")
    args = parser.parse_args()

    if args.status:
        status()
        return
    names = profiles()
    if not names:
        print("Профили не найдены в", APP_DIR)
        return
    print("Найдено профилей:", len(names))
    for name in names:
        edit(name, args)
    print("Готово. Запусти игру - античит проверит подпись и значения.")


if __name__ == "__main__":
    main()
