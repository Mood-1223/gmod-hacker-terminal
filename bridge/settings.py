import json
import os
import re
import secrets
import tempfile
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parent
CONFIG = ROOT / "config.json"
FIELDS = ("base_url", "model", "strong_model", "api_key")


def save(path, data):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf8", dir=path.parent, delete=False) as handle:
        temp = Path(handle.name)
        json.dump(data, handle, ensure_ascii=False, indent=2)
    try:
        os.replace(temp, path)
    finally:
        temp.unlink(missing_ok=True)


def read_settings():
    if not CONFIG.exists():
        cfg = json.loads((ROOT / "config.example.json").read_text())
        cfg["token"] = secrets.token_hex(32)
        save(CONFIG, cfg)
    return json.loads(CONFIG.read_text(encoding="utf-8-sig"))


def validate(cfg, require_model):
    url = urlsplit(cfg["base_url"])
    local = url.hostname in ("127.0.0.1", "localhost", "::1")
    if not url.hostname or url.scheme not in (["http", "https"] if local else ["https"]):
        raise ValueError("远程模型必须使用 HTTPS")
    if url.username is not None or url.query or url.fragment or any(c.isspace() for c in cfg["base_url"]):
        raise ValueError("API 地址不能包含凭据、参数、空格或片段")
    if not re.fullmatch("[a-zA-Z0-9_-]{32,128}", cfg["token"]):
        raise ValueError("请配置长度 32-128 的随机 token")
    if require_model and (not cfg["model"] or (not local and not cfg["api_key"])):
        raise ValueError("请在单机 F8 → API 或 bridge/config.json 设置模型和密钥")


def get_config(require_model=False):
    cfg = read_settings()
    for key in (*FIELDS, "token"):
        cfg[key] = os.getenv("HACKER_" + key.upper(), cfg.get(key, "")).strip()
    try:
        validate(cfg, require_model)
    except ValueError as exc:
        raise SystemExit(str(exc)) from None
    return cfg


def panel(cfg, values=None):
    if values is not None:
        if any("HACKER_" + key.upper() in os.environ for key in FIELDS):
            raise ValueError("当前使用环境变量，请在桥接端修改")
        if not isinstance(values, dict) or set(values) != set(FIELDS):
            raise ValueError("表单参数不完整")
        if any(not isinstance(v, str) or len(v) > 1024 or not v.isprintable() for v in values.values()):
            raise ValueError("字段无效")
        updates = {k: v.strip() for k, v in values.items()}
        updates["base_url"] = updates["base_url"].rstrip("/")
        if not updates["api_key"]:
            if updates["base_url"] != cfg["base_url"].rstrip("/") and cfg.get("api_key"):
                raise ValueError("切换服务地址时必须重新输入密钥，旧密钥不会转发")
            updates["api_key"] = cfg.get("api_key", "")
        validate({**cfg, **updates}, True)
        save(CONFIG, {**read_settings(), **updates})
        cfg.update(updates)
    return {**{k: cfg.get(k, "") for k in FIELDS if k != "api_key"}, "has_key": bool(cfg.get("api_key"))}
