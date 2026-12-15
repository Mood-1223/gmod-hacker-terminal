from pathlib import Path
import pytest
from lupa.lua51 import LuaRuntime

ROOT = Path(__file__).resolve().parents[1]
LUA = ROOT / "addon/lua"


@pytest.fixture
def game():
    vm = LuaRuntime()
    vm.globals().include = lambda name: vm.execute((LUA / name).read_text(encoding="utf-8"))
    vm.execute((ROOT / "tests/game.lua").read_text(encoding="utf-8"))
    vm.execute('include("hacker/server.lua"); tick()')
    return vm


def test_syntax():
    for file in LUA.rglob("*.lua"):
        LuaRuntime().compile(file.read_text(encoding="utf-8"), name=str(file))


def test_relative_gravity_and_history(game):
    game.execute('''
        request("重力十分之一")
        assert(outgoing.world.gravity==800)
        local id=outgoing.id
        respond({{op="set",stat="gravity",mode="scale",value=0.1}})
        respond({{op="set",stat="gravity",value=400}},id)
        tick()
        assert(status()=="progress" and gravity==800)
        tick()
        assert(gravity==80 and status()=="done",logs())
        request("恢复")
        assert(outgoing.world.gravity==80 and outgoing.history[1].status=="done")
        respond({{op="undo",stat="gravity"}})
        tick() tick()
        assert(gravity==800 and status()=="done",logs())
        request("/gravity 100") tick() tick()
        native() tick() tick()
        assert(gravity==800 and status()=="done",logs())
    ''')


def test_readback_and_conflict(game):
    game.execute('''
        block=true request("/gravity 90") tick() tick()
        assert(gravity==800 and status()=="error",logs())
        block=false request("/gravity 200") tick() tick()
        gravity=550 request("/undo") tick() tick()
        assert(gravity==550 and status()=="error",logs())
    ''')


def test_identity_and_batch(game):
    game.execute('''
        single=false
        request("/speed 500 @all") tick()
        assert(a.speed==350 and status()=="error")
        config.private=true config.allow={"steam1"}
        request("/speed 500 @all",b) tick()
        assert(a.speed==350 and status()=="error")
        request("/speed 420 @Alice") tick()
        assert(status()=="error" and b.speed==350)
        request("/speed 421 @#2") tick()
        assert(b.speed==421 and c.speed==350)
        request("/speed 550 @all") tick()
        assert(a.speed==550 and b.speed==550 and c.speed==550)
        request("/undo") tick()
        assert(a.speed==350 and b.speed==421 and c.speed==350)
        request("/health 200 @#2") b.valid=false tick()
        assert(status()=="error" and b.hp==100)
    ''')


def test_cancel_and_late_events(game):
    game.execute('''
        request("慢一点") local id=outgoing.id
        request("/cancel") assert(outgoing.cancel)
        respond({{op="set",stat="time",value=0.5}},id) tick()
        assert(timescale==1)
        request("慢一点") id=outgoing.id
        ws:onDisconnected()
        assert(status()=="error")
        tick(7) respond({{op="set",stat="time",value=0.5}},id) tick()
        assert(timescale==1)
        request("/spawn zombie 2 3") tick() tick()
        assert(#created==2 and events[#events][4]==6,logs())
        request("/cancel") tick(12)
        assert(#created==2 and status()=="cancel")
        local external=ents.Create("prop_physics")
        request("/undo") tick()
        assert(not created[1].valid and not created[2].valid and external.valid)
    ''')


def test_preflight_no_arbitrary_code(game):
    game.execute('''
        for _,step in ipairs({
            {op="run_command"}, {op="set",stat="time",value="nan"},
            {op="spawn",kind="arbitrary"}, {op="spawn",kind="zombie",count=8,waves=5},
            {op="inspect",lua="bad"}, {op="spawn",kind="crate",count=-1}
        }) do
            request("无效") respond({{op="set",stat="health",value=222},step})
            tick() tick()
            assert(status()=="error" and a.hp==100 and #created==0,logs())
        end
    ''')


def test_combination_and_targeted_npc(game):
    game.execute('''
        request("组合")
        respond({{op="set",stat="time",value=0.55},{op="set",stat="gravity",value=55},
            {op="spawn",kind="zombie",attitude="hostile",target="#2,#3",count=2}})
        for i=1,6 do tick() end
        assert(status()=="done" and gravity==55 and timescale==0.55 and #created==2,logs())
        assert(created[1][b]==D_HT and created[1][c]==D_HT)
        request("/undo") tick() tick()
        assert(gravity==800 and timescale==1 and not created[1].valid and status()=="done",logs())
    ''')


def test_catalog_and_dependency_graph(game):
    game.execute('''
        request("/local dragon") tick()
        assert(logs():find("folder_dragon") and not callback)
        config.npcs={visitor="npc_example"}
        request("/spawn visitor") tick()
        assert(created[1].class=="npc_example")
        items={
            ["11"]={id=11,title="Dragon flight",total=55,score=.95,size=2048,children={"88","77"}},
            ["22"]={id=22,title="Dragon banned",banned=true},
            ["88"]={id=88,title="Base",children={"11"}},
            ["77"]={id=77,title="Birds",children={}}}
        request("/find dragon") tick()
        assert(keyword=="dragon")
        callback({results={11,22}})
        assert(status()=="done" and logs():find("Dragon flight") and not logs():find("Dragon banned"),logs())
        assert(logs():find("待补 88") and logs():find("循环") and not logs():find("待补 77"))
    ''')


def test_search_timeout_and_no_late_delivery(game):
    game.execute('''
        request("/find dragon") tick()
        request("/status",b) tick() assert(status()=="done")
        tick(16) assert(status()=="error")
        local n=#events callback({results={}}) assert(#events==n)
        request("/find dragon") tick() callback({results={}})
        assert(status()=="done" and logs():find("未找到匹配项"))
    ''')


def test_cloud_mentions_cannot_expand_targets(game):
    game.execute('''
        request("让 @Alice 跑速翻倍")
        assert(status()=="error" and not outgoing,logs())
        request("让 @#2 跑速翻倍")
        respond({{op="set",stat="speed",value=2,mode="scale",target="all"}})
        tick()
        assert(status()=="error" and a.speed==350 and b.speed==350)
        request("让 @#2 跑速翻倍")
        respond({{op="set",stat="speed",value=2,mode="scale",target="#2"}})
        tick()
        assert(status()=="done" and b.speed==700 and a.speed==350)
    ''')


def test_cancel_in_flight_gravity(game):
    game.execute('''
        request("调整")
        respond({{op="set",stat="gravity",value=80},{op="spawn",kind="crow"}})
        tick() request("/cancel") tick() tick()
        assert(status()=="cancel" and gravity==80 and #created==0)
        request("/undo") tick() tick()
        assert(gravity==800 and status()=="done")
    ''')


def test_terminal_focus_history_completion_and_background(game):
    game.execute('''
        -- UI calls that depend on rendering are stubbed. Exercise the actual input handlers.
        local panel={}
        local methods={}
        panel.__index=function(_,key) return methods[key] or function() end end
        function methods:Add(kind)
            local item=setmetatable({valid=true},panel)
            if kind=="DTextEntry" then box=item end
            return item
        end
        function methods:GetVBar() return {btnGrip={},SetWide=function() end,SetHideButtons=function() end} end
        function methods:SetText(str) self.value=str if rawget(self,"OnChange") then self:OnChange() end end
        function methods:GetValue() return self.value end
        function methods:Close() self.valid=false end
        function methods:RequestFocus() focus=self end
        system={IsWindows=function() return true end}
        surface={CreateFont=function() end}
        Color=function(...) return {...} end
        gui={IsGameUIVisible=function() return false end}
        concommand={Add=function() end}
        timer={Simple=function() end}
        input={IsKeyDown=function() return keydown end}
        KEY_TAB=1 KEY_UP=2 KEY_DOWN=3 KEY_F8=4
        utf8.len=string.len
        math.Clamp=function(v,l,h) return math.min(math.max(v,l),h) end
        vgui={Create=function() frame=setmetatable({valid=true},panel) return frame end}
        ScrW=function() return 1200 end ScrH=function() return 780 end
        net.SendToServer=function() sent=event[1] end
        util.NetworkStringToID=function() return 1 end
        include("hacker/terminal.lua")
        keydown=true hook.Think() hook.Think()
        assert(frame.valid and focus==box)
        box:SetText("/sta") box:OnKeyCodeTyped(KEY_TAB)
        assert(box.value=="/status")
        box:SetText("Hi @Alice") box:OnKeyCodeTyped(KEY_DOWN) box:OnKeyCodeTyped(KEY_TAB)
        assert(box.value=="Hi @#3 ")
        box:OnEnter()
        assert(sent=="Hi @#3")
        keydown=false hook.Think() keydown=true hook.Think()
        assert(not frame.valid)
        local data={"done","OK",0,0}
        net.ReadString=function() return table.remove(data,1) end
        net.ReadUInt=net.ReadString
        receive()
        keydown=false hook.Think() keydown=true hook.Think()
        box:OnKeyCodeTyped(KEY_UP)
        assert(box.value=="Hi @#3")
    ''')


def test_workshop_real_lua_pipeline(game):
    game.execute('''
        items={
            ["10"]={id=10,title="Root",size=99,owner=22,updated=42,children={20}},
            ["20"]={id=20,title="Child",size=123,owner=22,updated=10,children={}}}
        local function work(response)
            ws:onMessage({id=outgoing.id,work=response})
        end
        local function reply(data)
            data.serial=event[2].serial
            local packet={"result",data}
            net.ReadString=function() return table.remove(packet,1) end
            net.handlers.hacker_control(200,a)
            net.ReadString=function() return input end
        end
        game.MountGMA=function(path) return true,{"models/test.mdl"} end
        file.Exists=function() return true end
        util.IsValidProp=function() return true end
        request("/install 10")
        assert(outgoing.work.graph["10"].deps[1]=="20")
        work({need={"20","10"}})
        assert(event[1]=="download" and event[2].key=="20")
        reply({path="cache/workshop/20.gma"})
        assert(event[2].key=="10")
        reply({path="cache/workshop/10.gma"})
        assert(outgoing.work.op=="install" and outgoing.work.paths["10"]=="cache/workshop/10.gma")
        work({count=2,order={"20","10"},mounts={
            {name="20-abc.dat",probe="materials/child.vtf",key="20"},
            {name="10-def.dat",probe="models/test.mdl",key="10"}}})
        assert(event[1]=="mount" and event[2].key=="20")
        reply({ok=true})
        assert(event[1]=="mount" and event[2].key=="10")
        reply({ok=true})
        assert(outgoing.work.op=="verify")
        work({message="ok"})
        assert(status()=="done")
        request("/spawn ws10") tick()
        assert(#created==1 and outgoing.work.op=="touch")
        request("/install 10")
        work({need={"10"}})
        request("/cancel")
        local id=outgoing.id
        reply({path="cache/workshop/10.gma"})
        assert(outgoing.id==id and status()=="cancel")
    ''')


def test_workshop_permissions_and_failed_probe(game):
    game.execute('''
        single=false config.private=true config.allow={"steam1"}
        request("/pin 10") assert(status()=="error" and not outgoing)
        config.managers={"steam1"}
        request("/pin 10") assert(outgoing.work.op=="pin")
        local packet={"save",{api_key="fake"}}
        net.ReadString=function() return table.remove(packet,1) end
        net.handlers.hacker_control(100,a)
        assert(not outgoing.settings)
        local mount=include("hacker/mount.lua")
        game.MountGMA=function() return true,{"models/other.mdl"} end
        file.Exists=function() return false end
        assert(not mount({name="10-abc.dat",probe="models/foo.mdl"},{}))
        assert(not mount({name="../../a.dat",probe="models/foo.mdl"},{}))
    ''')


def test_single_player_settings_bypass_chat(game):
    game.execute('''
        local form={model="test",api_key="dummy"}
        local packet={"save",form}
        net.ReadString=function() return table.remove(packet,1) end
        net.handlers.hacker_control(200,a)
        assert(outgoing.settings==form and not outgoing.request and not outgoing.history)
        ws:onMessage({id=outgoing.id,settings={has_key=true,model="test"}})
        assert(event[1]=="api" and event[2].saved and not event[2].settings.api_key)
    ''')


def test_install_by_keyword_distinct_from_find(game):
    game.execute('''
        items={["10"]={id=10,title="Dragon",size=99,owner=22,updated=42,children={}}}
        request("/find dragon") tick() callback({results={10}})
        assert(status()=="done" and not outgoing)
        request("/install dragon") callback({results={10}})
        assert(outgoing.work.op=="prepare" and outgoing.work.key=="10")
        ws:onMessage({id=outgoing.id,work={need={"10"}}})
        assert(event[1]=="download")
    ''')
