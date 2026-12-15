"""Install only our game addon and shared connection token. No Python packages required."""
import argparse
import json
import os
from pathlib import Path
import shutil

from bridge import settings as local_settings
from bridge.settings import get_config


def install(game: Path):
    if not (game / "addons").is_dir() or not (game / "lua").is_dir():
        raise SystemExit("请选择包含 addons 和 lua 的 garrysmod 目录")
    cfg = get_config()
    folder = game / "addons" / "hacker_terminal"
    source = Path(__file__).resolve().parent / "addon"
    settings = game / "data" / "hacker" / "config.json"
    if settings.exists():
        current = json.loads(settings.read_text(encoding="utf-8-sig"))
        if current.get("token") != cfg["token"]:
            raise SystemExit("游戏已有不同的连接令牌，请核对配置。没有写入文件。")
    if folder.exists() and not (folder / "lua/autorun/hacker.lua").is_file():
        raise SystemExit(f"目标目录已存在且并非 Hacker Terminal，跳过 {folder}")
    shutil.copytree(source, folder, dirs_exist_ok=True)
    if not settings.exists():
        settings.parent.mkdir(exist_ok=True, parents=True)
        with open(settings, "x", encoding="utf8", opener=lambda p,f: os.open(p,f,0o600)) as handle:
            json.dump(dict(token=cfg["token"], private=False, allow=[], managers=[], auto_install=False, use_steamcmd=False, npcs={}), handle, indent=2)
    local_settings.save(local_settings.CONFIG, {**local_settings.read_settings(), "game_dir": str(game.resolve())})
    print(f"Addon 已复制到 {folder}，私服权限由 {settings} 控制")
    if not list((game / "lua/bin").glob("gmsv_gwsockets_*.dll")):
        print("未检测到服务端 GWSockets 模块，请按 README 安装。")
    print("请运行桥接程序并重启游戏，单机按 F8 → API 设置模型。")


if __name__ == "__main__":
    args = argparse.ArgumentParser()
    args.add_argument("garrysmod", type=Path)
    install(args.parse_args().garrysmod)
