import asyncio
import json

import aiohttp
import pytest
from aiohttp import web
from aiohttp.test_utils import TestClient, TestServer

from bridge import server, settings


def message(steps):
    return {"choices": [{"message": {"tool_calls": [{"type": "function", "function": {
        "name": "submit_plan", "arguments": json.dumps({"steps": steps})}}]}}]}


def exercise(handler, checks):
    async def main():
        cloud = web.Application()
        cloud.router.add_post("/v1/chat/completions", handler)
        async with TestServer(cloud) as cloud_api:
            cfg = dict(base_url=str(cloud_api.make_url("/v1")), model="fast",
                       strong_model="strong", api_key="fake-key", token="t" * 64)
            async with TestClient(TestServer(server.make_app(cfg))) as client:
                with pytest.raises(aiohttp.WSServerHandshakeError) as err:
                    await client.ws_connect("/plan")
                assert err.value.status == 403
                ws = await client.ws_connect("/plan", headers={"X-Hacker-Token": cfg["token"]})
                try:
                    await asyncio.wait_for(checks(ws), 3)
                finally:
                    await ws.close()
    asyncio.run(main())


def test_cloud_retry_and_auth():
    models = []
    valid = [{"op": "set", "stat": "gravity", "mode": "scale", "value": 0.1}]

    async def handler(req):
        body = await req.json()
        assert req.headers["Authorization"] == "Bearer fake-key"
        assert body["tools"][0]["function"]["name"] == "submit_plan"
        assert "token" not in str(body)
        models.append(body["model"])
        return web.json_response(message(valid if len(models) > 1 else [{"op": "run_command"}]))

    async def checks(ws):
        await ws.send_json(dict(id="h1", request="重力降到十分之一", world={"gravity": 800}, history=[]))
        assert await ws.receive_json() == {"id": "h1", "steps": valid}
        assert models == ["fast", "strong"]

    exercise(handler, checks)


def test_cancel_and_http_failure():
    started, release = asyncio.Event(), asyncio.Event()

    async def handler(req):
        body = await req.json()
        if body["model"] == "strong":
            started.set()
            await release.wait()
            return web.json_response(message([{"op": "inspect"}]))
        return web.Response(status=401, text="cannot expose private upstream text")

    async def checks(ws):
        await ws.send_json(dict(id="slow", request="同时", world={}, history=[]))
        await started.wait()
        await ws.send_json(dict(id="slow", cancel=True))
        await ws.send_json(dict(id="fast", request="快速", world={}, history=[]))
        release.set()
        response = await ws.receive_json()
        assert response["id"] == "fast" and "401" in response["error"]
        assert "private" not in str(response)
        with pytest.raises(asyncio.TimeoutError):
            await asyncio.wait_for(ws.receive_json(), 0.1)

    exercise(handler, checks)


@pytest.mark.parametrize("steps", [
    [], [{"op": "run_command"}], [{"op": "set", "stat": "time", "value": True}],
    [{"op": "spawn", "kind": "zombie", "waves": 5, "count": 8}],
    [{"op": "inspect", "lua": "text"}], [{"op": "set", "stat": "time", "value": float("nan")}],
    [{"op": "undo"}, {"op": "inspect"}],
])
def test_invalid(steps):
    with pytest.raises(ValueError):
        server.validate(steps)


def test_private_config_and_transport(tmp_path, monkeypatch):
    monkeypatch.setattr(settings, "CONFIG", tmp_path / "config.json")
    monkeypatch.setenv("HACKER_API_KEY", "ok")
    monkeypatch.setenv("HACKER_MODEL", "fast")
    monkeypatch.setenv("HACKER_BASE_URL", "http://untrusted.example/v1")
    with pytest.raises(SystemExit):
        server.load_config()
    monkeypatch.setenv("HACKER_BASE_URL", "https://cloud.example/v1")
    assert len(server.load_config()["token"]) == 64
    assert "fast" not in settings.CONFIG.read_text(encoding="utf-8")


def test_install_isolated(tmp_path, monkeypatch):
    import install
    monkeypatch.setattr(settings, "CONFIG", tmp_path / "config.json")
    monkeypatch.setenv("HACKER_API_KEY", "PRIVATE_API_KEY")
    game = tmp_path / "garrysmod"
    (game / "addons").mkdir(parents=True)
    (game / "lua").mkdir()
    install.install(game)
    cfg = game / "data/hacker/config.json"
    assert json.loads(cfg.read_text(encoding="utf-8"))["token"] == settings.get_config()["token"]
    assert not json.loads(cfg.read_text(encoding="utf-8"))["private"]
    assert (game / "addons/hacker_terminal/lua/autorun/hacker.lua").is_file()
    assert all("PRIVATE_API_KEY" not in p.read_text(encoding="utf-8") for p in game.rglob("*") if p.is_file())
    cfg.write_text('{"token": "different"}')
    with pytest.raises(SystemExit):
        install.install(game)
    assert json.loads(cfg.read_text(encoding="utf-8"))["token"] == "different"


def test_simulated_world_to_cloud_and_back():
    from pathlib import Path
    from lupa.lua51 import LuaRuntime, lua_type

    root = Path(__file__).resolve().parents[1]
    vm = LuaRuntime()
    vm.globals().include = lambda name: vm.execute((root / "addon/lua" / name).read_text(encoding="utf-8"))
    vm.execute((root / "tests/game.lua").read_text(encoding="utf-8"))
    vm.execute('include("hacker/server.lua"); tick()')

    def convert(value):
        if lua_type(value) != "table":
            return value
        if len(value):
            return [convert(value[i]) for i in range(1, len(value) + 1)]
        return {k: convert(v) for k, v in value.items()}

    async def handler(req):
        body = await req.json()
        data = json.loads(body["messages"][1]["content"])
        if data["request"] == "重力变为十分之一":
            assert data["world"]["gravity"] == 800
            action = dict(op="set", stat="gravity", mode="scale", value=0.1)
        elif data["request"] == "恢复刚才的重力":
            assert data["world"]["gravity"] == 80 and data["history"][-1]["status"] == "done"
            action = dict(op="undo", stat="gravity")
        else:
            action = dict(op="spawn", kind="flying_dragon")
        return web.json_response(message([action]))

    async def checks(ws):
        for text, expected in [("重力变为十分之一", 80), ("恢复刚才的重力", 800), ("来条龙", 800)]:
            vm.globals().request(text)
            await ws.send_json(convert(vm.globals().outgoing))
            response = await ws.receive_json()
            vm.globals().ws.onMessage(vm.globals().ws, vm.table_from(response, recursive=True))
            vm.execute("tick();tick()")
            assert vm.globals().gravity == expected
        assert vm.globals().keyword == "flying dragon" and not len(vm.globals().created)

    exercise(handler, checks)
