"""Local Workshop copy manager. Source files always belong to Steam."""
from contextlib import ExitStack
import hashlib
import json
import re
import shutil
import subprocess
import tempfile
import threading
import time
from pathlib import Path

from . import gma, settings

DAY, MB = 86400, 1024**2


def require(ok, why):
    if not ok:
        raise ValueError(why)


def valid_id(key):
    return isinstance(key, str) and re.fullmatch("[1-9][0-9]{0,19}", key)


def ordered(root, graph):
    """Validate the complete reachable graph before requesting any bytes."""
    require(isinstance(graph, dict) and 0 < len(graph) <= 32, "依赖图为空或超过 32 项")
    result, visiting = [], set()

    def visit(key):
        require(valid_id(key) and key in graph, "依赖缺失或 ID 无效")
        require(key not in visiting, "循环依赖，未安装")
        if key in result:
            return
        node = graph[key]
        require(isinstance(node, dict) and not node.get("banned"), "条目不可用")
        deps = node.get("deps")
        if deps == {}:  # GMod serializes an empty Lua table as an object
            deps = node["deps"] = []
        require(isinstance(deps, list) and len(deps) <= 32, "依赖不明或超限")
        visiting.add(key)
        for child in deps:
            visit(child)
        visiting.remove(key)
        result.append(key)

    visit(root)
    require(len(result) == len(graph), "存在不相关的额外条目")
    return result


def file_hash(path):
    digest = hashlib.sha256()
    with path.open("rb") as src:
        for block in iter(lambda: src.read(MB), b""):
            digest.update(block)
    return digest.hexdigest()


class Store:
    def __init__(self, cfg, clock=time.time):
        self.cfg, self.clock = cfg, clock
        self.lock = threading.Lock()
        self.idle = int(cfg.get("idle_days", 30))
        self.expire = int(cfg.get("cleanup_days", 60))
        self.limit = int(cfg.get("budget_mb", 2048)) * MB
        self.item_limit = int(cfg.get("item_mb", 512)) * MB
        require(1 <= self.idle < self.expire and self.limit > 0 and self.item_limit > 0, "资源管理配置无效")
        self.game = Path(cfg["game_dir"]).resolve()
        self.folder = self.game / "data/hacker/packages"
        require(self.game.is_dir() and self.folder.resolve() == self.folder, "资源目录无效")
        self.folder.mkdir(parents=True, exist_ok=True)
        self.index = self.folder / "manifest.json"

    def path(self, key, record):
        digest = record["sha256"]
        require(valid_id(key) and re.fullmatch("[0-9a-f]{64}", digest), "清单内容无效")
        return self.folder / f"{key}-{digest}.dat"

    def owned(self, key, row):
        path = self.path(key, row)
        return path.is_file() and not path.is_symlink() and file_hash(path) == row["sha256"]

    def load(self):
        if not self.index.exists():
            return {}
        require(not self.index.is_symlink(), "拒绝读取链接清单")
        data = json.loads(self.index.read_text(encoding="utf8"))
        require(data.get("format") == 1 and isinstance(data.get("items"), dict), "无法识别清单")
        return data["items"]

    def persist(self, items):
        settings.save(self.index, {"format": 1, "items": items})

    def source(self, key, supplied, temp):
        # SteamCMD is opt-in on dedicated servers. Never accept an executable from the socket.
        if supplied == "steamcmd":
            command = self.cfg.get("steamcmd")
            require(command and Path(command).is_absolute(), "私服须先在桥接配置 steamcmd 绝对路径")
            staging = self.cfg.get("steamcmd_library")
            require(staging and Path(staging).is_absolute(), "请配置独立的 steamcmd_library 目录")
            staging = Path(staging).resolve()
            require(not (staging / "steamapps/common").exists(), "请为 SteamCMD 使用独立目录")
            # The temporary client library is owned exclusively by this operation.
            staging.mkdir(parents=True, exist_ok=True)
            staging = Path(temp.enter_context(tempfile.TemporaryDirectory(dir=staging, prefix="hacker-")))
            proc = subprocess.run([command, "+force_install_dir", str(staging), "+login", "anonymous",
                                   "+workshop_download_item", "4000", key, "validate", "+quit"],
                                  cwd=Path(command).parent, capture_output=True, timeout=180)
            require(proc.returncode == 0 and b"Success. Downloaded item" in proc.stdout, "SteamCMD 下载未确认")
            roots = [staging / "steamapps/workshop/content/4000" / key]
            files = [*roots[0].glob("*.gma"), *roots[0].glob("*_legacy.bin")]
            require(len(files) == 1, "SteamCMD 未返回唯一的 GMA，请检查库目录")
            path = files[0]
        else:
            require(isinstance(supplied, str) and supplied, "Steam 未返回有效下载路径")
            library = self.game.parent.parent.parent
            roots = [self.game / "cache/workshop", library / "workshop/content/4000" / key]
            path = self.game / supplied
            if not path.is_file():
                copies = list(roots[1].glob("*.gma"))
                require(len(copies) == 1, "无法定位 Steam 下载文件，请检查安装路径")
                path = copies[0]
        require(not path.is_symlink() and path.is_file() and
                any(root.resolve() == root and path.resolve().is_relative_to(root) for root in roots),
                "下载路径不属于该 Steam 资源")
        return path

    def install(self, op, root, graph, items, session, paths, external, update, stop):
        order = ordered(root, graph)
        need, mounts, total = [], [], 0
        old_bytes = sum(r["bytes"] for r in items.values())
        for key in order:
            row, old = graph[key], items.get(key)
            if key in external:
                require(not old, "原有订阅与管理副本重叠，停止覆盖")
                continue
            size = int(row["size"])
            if size and self.cfg.get("trusted_only"):
                require(key in self.cfg.get("trusted_hashes", {}), f"{key} 没有预审摘要，未下载")
            require(0 <= size <= self.item_limit and (size or row["deps"]), "资源大小未知或超过单项限制")
            if old:
                changed = (old["updated"] != row["updated"] or old["deps"] != row["deps"]
                           or old["owner"] != row["owner"])
                if changed:
                    require(update, f"{key} 版本或依赖变化，请核对后用 /update {root}")
                    require(old.get("session") != session, "正在挂载，重启游戏后再更新")
                    require(not old["pinned"] and old["owner"] == row["owner"], "已固定或作者发生变化")
                    require(not any(key in r["deps"] and parent not in order for parent,r in items.items()),
                            "有其他已安装资源依赖此版本")
                elif (not size and not old["sha256"]) or (size and old["sha256"] and self.owned(key, old)):
                    trusted = self.cfg.get("trusted_hashes", {}).get(key)
                    require(not trusted or trusted == old["sha256"], "缓存与预审摘要不符")
                    continue
                elif old.get("sha256"):
                    require(not self.path(key, old).exists(), "副本已被修改，拒绝覆盖")
            if size:
                need.append(key)
                total += size
        require(total + old_bytes <= self.limit and shutil.disk_usage(self.folder).free > total*2 + 32*MB,
                "磁盘空间或管理配额不足，先检查 /cleanup")
        if op == "prepare":
            return {"need": need, "order": order, "bytes": total}
        require(set(need) == set(paths), "资源清单已变化，请重试")
        names = {p for key,r in items.items() if key not in order for p in r["files"]}
        replaced, created = [], []
        staged = items.copy()
        try:
            with tempfile.TemporaryDirectory(dir=self.folder) as temp:
                for key in order:
                    if key in external:
                        continue
                    require(not stop.is_set(), "已取消下载")
                    old, node = items.get(key, {}), graph[key]
                    entry = {k: node[k] for k in ("title","updated","deps","owner")}
                    entry.update(installed=old.get("installed", int(self.clock())), last=old.get("last",0),
                                 uses=old.get("uses",0), pinned=old.get("pinned",False),
                                 bytes=0, files=[], sha256="", session=session, verified=False)
                    if key in need:
                        with ExitStack() as staging:
                            source = self.source(key, paths[key], staging)
                            size = source.stat().st_size
                            require(0 < size <= self.item_limit and size + old_bytes <= self.limit, "实际大小超限")
                            candidate = Path(temp)/key
                            size = gma.materialize(source, candidate, min(self.item_limit, self.limit-old_bytes,
                                                   shutil.disk_usage(self.folder).free - 32*MB))
                        old_bytes += size
                        sha, files = gma.inspect(candidate)
                        expected = self.cfg.get("trusted_hashes", {}).get(key)
                        require(not expected or sha == expected, "与预审摘要不符")
                        if old and old["updated"] == node["updated"] and old["sha256"]:
                            require(sha == old["sha256"], "相同版本内容变化，停止安装")
                        entry.update(sha256=sha, files=files, bytes=size)
                        dst = self.path(key, entry)
                        if not dst.exists() and not dst.is_symlink():
                            candidate.rename(dst)
                            created.append(dst)
                        else:
                            require(old.get("sha256")==sha and self.owned(key,old), "已有未知同名文件")
                    elif node["size"]:
                        entry.update({k: old[k] for k in ("files","bytes","sha256")})
                    if old.get("sha256") and old["sha256"] != entry["sha256"]:
                        require(self.owned(key,old), "旧副本归属无法核验")
                        replaced.append(self.path(key,old))
                    require(not names.intersection(entry["files"]), "检测到包间文件路径冲突")
                    names.update(entry["files"])
                    if entry["files"]:
                        probe = next((p for p in entry["files"] if p.endswith(".mdl")),entry["files"][0])
                        mounts.append(dict(key=key, name=self.path(key,entry).name, probe=probe))
                    staged[key] = entry
                require(not stop.is_set(), "已取消安装")
                self.persist(staged)
        except Exception:
            for path in created:
                path.unlink(missing_ok=True)
            raise
        for path in replaced:
            path.unlink(missing_ok=True)
        return {"mounts": mounts, "order": order, "count": len(need)}

    def cleanup(self, items, session, external, manual=None):
        removed, freed = [], 0
        now = int(self.clock())
        while True:
            count = len(removed)
            referenced = {dep for r in items.values() for dep in r["deps"]}
            for key,row in sorted(items.items(), key=lambda kv: kv[1]["last"] or kv[1]["installed"]):
                if manual and key != manual:
                    continue
                if not manual and now-(row["last"] or row["installed"]) < self.expire*DAY:
                    continue
                if row["pinned"] or key in referenced or key in external or row.get("session")==session:
                    continue
                if row["sha256"]:
                    if not self.owned(key,row):
                        continue
                    self.path(key,row).unlink()
                freed += row["bytes"]
                del items[key]
                removed.append(key)
                self.persist(items)
            if len(removed)==count or manual:
                break
        require(not manual or removed, "受保护，可能已固定、仍被依赖、当前会话在用或副本归属不明")
        return {"message":f"已移除 {len(removed)} 项管理副本，释放 {freed/MB:.2f} MB", "removed":removed}

    def handle(self, req, stop=None):
        stop = stop or threading.Event()
        with self.lock:
            require(not stop.is_set(), "已取消操作")
            require(self.folder.resolve() == self.folder, "管理目录发生变化")
            items, op, session = self.load(), req["op"], req["session"]
            require(isinstance(session,str) and len(session)>5, "会话无效")
            key = req.get("key")
            external = set(req.get("external", []))
            if op in ("prepare","install"):
                return self.install(op,key,req["graph"],items,session,req.get("paths",{}),external,req.get("update"),stop)
            if op in ("cleanup","remove"):
                if op=="remove":
                    require(valid_id(key) and key in items,"没有该管理副本")
                return self.cleanup(items,session,external.union(req.get("protected",[])),key if op=="remove" else None)
            if op=="list":
                rows = []
                for k,row in items.items():
                    active = row.get("session")==session
                    state = "已验证" if active and row["verified"] else ("本会话待核验" if active else "未挂载")
                    if row["sha256"] and not self.path(k,row).is_file():
                        state = "副本缺失"
                    idle = self.clock()-(row["last"] or row["installed"]) >= self.idle*DAY
                    rows.append(dict(key=k,probe=row["files"][0] if row["files"] else "",title=row["title"],size=row["bytes"],updated=row["updated"],
                                     pinned=row["pinned"],uses=row["uses"],last=row["last"],deps=row["deps"],
                                     state=state,idle=idle))
                return {"rows":rows, "budget":self.limit}
            if op in ("touch", "verify"):
                if op=="touch":
                    used = set()
                    def include(k):
                        if k in used or k not in items:
                            return
                        used.add(k)
                        for child in items[k]["deps"]:
                            include(child)
                    include(key)
                    require(key in used and items[key]["verified"], "该资源没有通过核验")
                else:
                    used = req["order"]
                for k in used:
                    if k not in external:
                        row=items[k]
                        require(row["session"]==session, "挂载会话失效")
                        row.update(last=int(self.clock()),uses=row["uses"]+1,verified=True)
                self.persist(items)
                return {"message":"已通过资源可见性检查"}
            require(op in ("pin","unpin") and key in items,"没有该管理副本")
            items[key]["pinned"]=op=="pin"
            self.persist(items)
            return {"message":("已固定 " if op=="pin" else "已取消固定 ")+key}
