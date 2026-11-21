#!/usr/bin/env python3
"""
FOCL Watchdog - внешний античит-процесс (работает в фоне рядом с игрой).

Задача - не искать читы "по системе", а следить за процессом ИГРЫ:
  1. перечисляет загруженные в игру DLL и ищет инжекты (модули не из
     системных папок и не из папки игры);
  2. пишет heartbeat, чтобы игра знала, что защита жива (если watchdog
     убили во время игры - игра увидит, что защита молчит);
  3. при находке пишет отчёт user://ac_report.json - игра банит игрока.

Запуск - игра сама запускает этот файл при старте (нужен python).
Тест: python watchdog.py --simulate evilhack.dll  (фейковый отчёт)
"""
import argparse
import ctypes
import ctypes.wintypes as wt
import json
import os
import sys
import time

SCAN_INTERVAL = 5.0
HB_INTERVAL = 5.0

# DLL, которые легитимно попадают в процесс от драйверов/оверлеев
EXTRA_WHITELIST_NAMES = [
    "gameoverlayrenderer.dll",  # Steam overlay
    "nv_", "nvidia", "amdih", "atiadl", "rivatuner", "rtss",
    "discord", "rtcore", "vcruntime", "msvcp", "ucrtbase",
    "dxgi", "d3d", "opengl32", "glu32", "winmm", "windowscodecs",
]


def user_dir_from_arg(args):
    for i, a in enumerate(args):
        if a == "--user-dir" and i + 1 < len(args):
            return args[i + 1]
    base = os.environ.get("APPDATA", os.path.expanduser("~"))
    return os.path.join(base, "Godot", "app_userdata", "Roblox Clone")


def is_windows():
    return sys.platform == "win32"


def get_windows_dirs():
    dirs = []
    buf = ctypes.create_unicode_buffer(512)
    ctypes.windll.kernel32.GetWindowsDirectoryW(buf, 512)
    dirs.append(buf.value.lower())
    ctypes.windll.kernel32.GetSystemDirectoryW(buf, 512)
    dirs.append(buf.value.lower())
    dirs.append(os.path.join(buf.value.lower(), "downlevel"))
    dirs.append(os.path.join(buf.value.lower().replace("\\system32", ""), "syswow64"))
    return dirs


def list_game_modules(pid):
    """Имена + пути всех DLL, загруженных в процесс игры (Windows)."""
    PROCESS_QUERY_INFORMATION = 0x0400
    PROCESS_VM_READ = 0x0010
    k32 = ctypes.windll.kernel32
    psapi = ctypes.windll.psapi
    handle = k32.OpenProcess(PROCESS_QUERY_INFORMATION | PROCESS_VM_READ, False, pid)
    if not handle:
        return None  # процесс не открывается (уже закрыт / нет прав)
    try:
        LIST_MODULES_ALL = 0x03
        count = 500
        arr = (ctypes.wintypes.HMODULE * count)()
        needed = wt.DWORD()
        if not psapi.EnumProcessModulesEx(handle, arr, ctypes.sizeof(arr), ctypes.byref(needed), LIST_MODULES_ALL):
            return []
        real = min(count, needed.value // ctypes.sizeof(ctypes.wintypes.HMODULE))
        mods = []
        name_buf = ctypes.create_unicode_buffer(512)
        for i in range(real):
            size = psapi.GetModuleFileNameExW(handle, arr[i], name_buf, 512)
            if size:
                mods.append(name_buf.value[:size])
        return mods
    finally:
        k32.CloseHandle(handle)


def module_suspect(path, exe_dir, win_dirs):
    low = path.lower()
    name = os.path.basename(low)
    for good in EXTRA_WHITELIST_NAMES:
        if good in name or good in low:
            return False
    for d in win_dirs:
        if d and low.startswith(d):
            return False
    if exe_dir and low.startswith(exe_dir.lower()):
        return False
    return True


def write(path, data):
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--pid", type=int, required=True, help="процесс игры")
    parser.add_argument("--user-dir", required=True, help="user:// игры")
    parser.add_argument("--simulate", default=None, help="фейковая находка для теста")
    args = parser.parse_args()

    report_path = os.path.join(args.user_dir, "ac_report.json")
    hb_path = os.path.join(args.user_dir, "ac_watchdog.json")

    exe_dir = ""
    win_dirs = []
    if is_windows():
        k32 = ctypes.windll.kernel32
        buf = ctypes.create_unicode_buffer(512)
        k32.GetModuleFileNameW(None, buf, 512)
        exe_dir = os.path.dirname(buf.value)

    if args.simulate:
        write(report_path, {"type": "injection", "modules": [args.simulate], "at": time.ctime()})
        print("фейковый отчёт инъекции записан:", args.simulate)
        return

    print("Watchdog запущен: следит за процессом", args.pid)
    while True:
        hb = {"hb": time.time(), "pid": os.getpid(), "game_pid": args.pid}
        write(hb_path, hb)

        if is_windows():
            mods = list_game_modules(args.pid)
            if mods is None and not is_windows_process_alive(args.pid):
                print("Процесс игры закрыт - watchdog завершается")
                return
            if mods:
                sus = [m for m in mods if module_suspect(m, exe_dir, win_dirs)]
                if sus:
                    print("ИНЪЕКЦИЯ:", sus)
                    write(report_path, {
                        "type": "injection",
                        "modules": [os.path.basename(m) for m in sus],
                        "paths": sus,
                        "at": time.ctime(),
                    })
        else:
            # вне Windows watchdog ведёт только heartbeat (демо)
            pass

        time.sleep(SCAN_INTERVAL)


def is_windows_process_alive(pid):
    k32 = ctypes.windll.kernel32
    SYNCHRONIZE = 0x00100000
    handle = k32.OpenProcess(SYNCHRONIZE, False, pid)
    if not handle:
        return False
    k32.CloseHandle(handle)
    return True


if __name__ == "__main__":
    main()
