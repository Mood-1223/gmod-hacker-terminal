import asyncio
import json
import struct
import zlib

import pytest
from aiohttp.test_utils import TestClient, TestServer

from bridge import gma, server, settings
from bridge.workshop import Store, DAY


def package(name="models/sample.mdl", data=b"model"):
    # GMAD v3 layout from Facepunch/gmad. Synthetic data, never loaded in a game.
    body = b"GMAD\x03" + bytes(17) + b"Sample\0desc\0author\0" + struct.pack("<II", 1, 1)
    body += name.encode() + bytes(1) + struct.pack("<qII", len(data), zlib.crc32(data), 0) + data
    return body + struct.pack("<I", zlib.crc32(body))


def node(key, *deps, size=256):
    return dict(title="Demo " + key, owner="steam-user", updated=5, size=size, deps=list(deps))


@pytest.fixture
def store(tmp_path):
    game = tmp_path / "steamapps/common/GarrysMod/garrysmod"
    (game / "cache/workshop").mkdir(parents=True)
    manager = Store(dict(game_dir=game), lambda: 1600000000)
    manager.session = "session-test"
    return manager


def call(store, op, key="1", **kwargs):
    return store.handle(dict(session=store.session, op=op, key=key, **kwargs))


def install(store, graph=None, key="1", files=None, external=(), update=False):
    graph = graph or {key: node(key)}
    opts = dict(graph=graph, external=external, update=update)
    plan = call(store, "prepare", key, **opts)
    paths = {}
    for k in plan["need"]:
        path = store.game / "cache/workshop" / f"{k}.gma"
        path.write_bytes((files or {}).get(k, package(f"models/test{k}.mdl")))
        paths[k] = str(path)
    return call(store, "install", key, paths=paths, **opts)


@pytest.mark.parametrize("name", ["lua/autorun/silent.lua", "bin/bad.dll", "models/../test.mdl",
                                  "models/a.lua", "/models/path.mdl", "materials/a.cfg"])
def test_unsafe_content(store, name):
    with pytest.raises(ValueError):
        install(store, files={"1": package(name)})
    assert not store.load() and not list(store.folder.glob("*.dat"))


def test_gma_checksum_and_truncation(tmp_path):
    file = tmp_path / "a.gma"
    p = package()
    for bad in (p[:-1], p[:20], p+b"x", p[:-5]+b"y"+p[-4:]):
        file.write_bytes(bad)
        with pytest.raises(ValueError):
            gma.inspect(file)


def test_diamond_graph_and_external_subscription(store):
    graph = {"1":node("1","2","3",size=0),"2":node("2","4"),"3":node("3","4"),"4":node("4")}
    result = install(store, graph, external=["3"])
    assert result["order"] == ["4","2","3","1"] and result["count"] == 2
    assert [m["key"] for m in result["mounts"]] == ["4","2"]
    assert "3" not in store.load()
    assert all(not r["verified"] for r in store.load().values())
    call(store, "verify", order=result["order"], external=["3"])
    assert all(r["uses"] == 1 and r["verified"] for r in store.load().values())
    assert install(store, graph, external=["3"])["count"] == 0


@pytest.mark.parametrize("graph", [
    {"1":node("1","2")}, {"1":node("1","2"),"2":node("2","1")},
    {"1":node("1"),"2":node("2")}, {"1":dict(node("1"),banned=True)},
    {"1":node("1",size=600*1024*1024)},
])
def test_invalid_graph_prevents_download(store, graph):
    with pytest.raises(ValueError):
        call(store,"prepare",graph=graph)


def test_pin_shared_dependency_idle_and_use(store):
    install(store, {"1":node("1","2"), "2":node("2")})
    install(store, {"3":node("3","2"), "2":node("2")}, key="3")
    call(store,"pin",key="3")
    store.clock = lambda: 1600000000 + DAY*31
    assert all(row["idle"] for row in call(store,"list")["rows"])
    store.clock = lambda: 1600000000 + DAY*61
    assert not call(store,"cleanup")["removed"]
    store.session="session-2"
    assert call(store,"cleanup")["removed"] == ["1"]
    with pytest.raises(ValueError):
        call(store,"remove",key="2")
    call(store,"unpin",key="3")
    assert set(call(store,"cleanup")["removed"]) == {"2","3"}
    assert not store.load()
    assert len(list((store.game/"cache/workshop").glob("*.gma"))) == 3


def test_conflict_rolls_back_all_managed_files(store):
    with pytest.raises(ValueError,match="冲突"):
        install(store,{"1":node("1","2"),"2":node("2")},files={"1":package(),"2":package()})
    assert not store.load() and not list(store.folder.glob("*.dat"))


def test_no_cleanup_modified_unknown_or_external(store):
    install(store)
    src = store.path("1",store.load()["1"])
    other = store.folder/"other.dat"
    other.write_bytes(b"unknown")
    store.session="session-2"
    store.clock=lambda: 1600000000 + 70*DAY
    assert not call(store,"cleanup",external=["1"])["removed"]
    src.write_bytes(b"modified")
    assert not call(store,"cleanup")["removed"]
    assert src.read_bytes()==b"modified" and other.exists()


def test_updates_and_expected_hash(store):
    install(store)
    newer = {"1":dict(node("1"),updated=10)}
    with pytest.raises(ValueError,match="重启"):
        install(store,newer,update=True)
    store.session="session-2"
    with pytest.raises(ValueError,match="版本"):
        install(store, newer)
    store.cfg["trusted_hashes"]={"1":"x"*64}
    with pytest.raises(ValueError,match="摘要"):
        install(store,newer,update=True)
    assert store.load()["1"]["updated"]==5
    store.cfg["trusted_hashes"]={}
    install(store,newer,files={"1":package("models/updated.mdl")},update=True)
    assert store.load()["1"]["updated"]==10 and len(list(store.folder.glob("*.dat")))==1


def test_paths_and_budget(store,tmp_path):
    f=tmp_path/"outside.gma"
    f.write_bytes(package())
    with pytest.raises(ValueError,match="路径"):
        call(store,"install",graph={"1":node("1")},paths={"1":str(f)})
    store.limit=8
    with pytest.raises(ValueError,match="配额"):
        install(store)


def test_settings_and_workshop_over_authenticated_socket(store,tmp_path,monkeypatch):
    monkeypatch.setattr(settings,"CONFIG",tmp_path/"config.json")
    cfg=settings.get_config()
    cfg["game_dir"]=str(store.game)
    async def scenario():
        async with TestClient(TestServer(server.make_app(cfg))) as client:
            ws=await client.ws_connect("/plan",headers={"X-Hacker-Token":cfg["token"]})
            async def send(**kwargs):
                await ws.send_json({"id":"m1",**kwargs})
                msg=await ws.receive_json()
                assert "api-secret" not in str(msg) and cfg["token"] not in str(msg)
                return msg
            assert not (await send(settings=False))["settings"]["has_key"]
            fields=dict(base_url="https://example.test/v1",model="cloud",strong_model="",api_key="api-secret")
            assert (await send(settings=fields))["settings"]["has_key"]
            fields.update(base_url="https://other.test/v1",api_key="")
            assert "error" in await send(settings=fields)
            assert settings.get_config()["api_key"]=="api-secret"
            response=await send(work=dict(op="list",session="session-test"))
            assert response["work"]["rows"]==[]
            await ws.close()
    asyncio.run(scenario())


def test_legacy_steamcmd_and_unpack_limit(tmp_path):
    import lzma
    raw=package()
    zipped=lzma.compress(raw,format=lzma.FORMAT_ALONE)
    source=tmp_path/"item_legacy.bin"
    source.write_bytes(zipped+struct.pack("<II",len(raw),0xBEEFCACE))
    output=tmp_path/"item.dat"
    assert gma.materialize(source,output,len(raw))==len(raw)
    assert gma.inspect(output)[1]==["models/sample.mdl"]
    with pytest.raises(ValueError):
        gma.materialize(source,tmp_path/"blocked.dat",len(raw)-1)


def test_cancel_while_reading_stops_commit(store,monkeypatch):
    import threading
    stop=threading.Event()
    inspect=gma.inspect
    def cancel(path):
        stop.set()
        return inspect(path)
    monkeypatch.setattr(gma,"inspect",cancel)
    f=store.game/"cache/workshop/1.gma"
    f.write_bytes(package())
    with pytest.raises(ValueError,match="取消"):
        store.handle(dict(op="install",session=store.session,key="1",graph={"1":node("1")},paths={"1":str(f)}),stop)
    assert not store.load() and not list(store.folder.glob("*.dat"))


def test_required_approval_touch_and_visible_protection(store):
    import hashlib
    store.cfg["trusted_only"]=True
    with pytest.raises(ValueError,match="预审"):
        install(store)
    store.cfg["trusted_hashes"]={k:hashlib.sha256(package(f"models/test{k}.mdl")).hexdigest() for k in ("1","2")}
    result=install(store,{"1":node("1","2"),"2":node("2")})
    call(store,"verify",order=result["order"])
    store.clock=lambda:1600000000+25*DAY
    call(store,"touch")
    assert all(r["uses"]==2 and r["last"]==store.clock() for r in store.load().values())
    store.session="new-session"
    store.clock=lambda:1600000000+90*DAY
    assert not call(store,"cleanup",protected=["1"])["removed"]
