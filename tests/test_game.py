import json
from pathlib import Path
import pytest
from lupa.lua51 import LuaRuntime, lua_type

ROOT = Path(__file__).resolve().parents[1]
LUA = ROOT / "addon/lua"


def convert(value):
    if lua_type(value) != "table":
        return value
    if len(value):
        return [convert(value[i]) for i in range(1, len(value) + 1)]
    return {k: convert(v) for k, v in value.items()}


def new_game(configured=True, setup=""):
    vm = LuaRuntime()
    vm.globals().include = lambda name: vm.execute((LUA / name).read_text(encoding="utf-8"))
    vm.execute((ROOT / "tests/game.lua").read_text(encoding="utf-8"))
    vm.globals().tojson = lambda v: json.dumps(convert(v), ensure_ascii=False)
    vm.globals().fromjson = lambda raw: vm.table_from(json.loads(raw), recursive=True)
    if configured:
        vm.execute('''
            disks["hacker_workshop/cloud.json"]=tojson({
                base_url="https://cloud.test/v1",model="fast",api_key="test-secret"})
        ''')
    vm.execute(setup)
    vm.execute('include("hacker/server.lua"); tick()')
    return vm


@pytest.fixture
def game():
    return new_game()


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
        request("/cancel") assert(status()=="cancel")
        respond({{op="set",stat="time",value=0.5}},id) tick()
        assert(timescale==1)
        request("慢一点") id=outgoing.id
        tick(44)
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
        assert(hook.OnPauseMenuShow()==false and not frame.valid)
        local paused=true
        gui.IsGameUIVisible=function() return paused end
        gui.HideGameUI=function() paused=false end
        timer.Simple=function(delay,fn) if delay==0 then fn() end end
        Material=function() return {IsError=function() return false end} end
        setmetatable(surface,{__index=function() return function() end end})
        draw={SimpleText=function() end}
        LocalPlayer=function() return a end
        local pressed=false
        input.GetCursorPos=function() return 1130,388 end
        input.IsMouseDown=function() return pressed end
        hook.DrawOverlay() pressed=true hook.DrawOverlay()
        assert(paused and not frame.valid)
        a.hacker_access=true
        hook.DrawOverlay() assert(paused)
        pressed=false hook.DrawOverlay() pressed=true hook.DrawOverlay()
        assert(not paused and frame.valid)
    ''')


def test_no_key_out_of_box():
    new_game(False).execute('''
        request("当前状态") tick() assert(logs():find("本地模式"))
        request("重力变成十分之一") tick() tick() assert(gravity==80)
        request("恢复重力") tick() tick() assert(gravity==800)
        request("生成三只僵尸") tick() tick() tick() assert(#created==3)
        request("撤销") tick() assert(not created[1].valid)
        request("随便写一句话") assert(status()=="error" and result():find("API"))
        request("/check") assert(status()=="error" and #requests==0)
    ''')


def test_listen_host_settings_and_private_server():
    new_game(False, 'single=false config.resources={"77","77",88,"0","123a","99"}').execute('''
        assert(#resources==2 and resources[1]=="77" and resources[2]=="99")
        config.private=true config.allow={"steam2"}
        request("/health 180 @all",b) tick() assert(a.hp==180 and b.hp==180)
        request("/health 100 @all",c) tick() assert(status()=="error" and b.hp==180)
        assert(not control(b,"get") and not control(b,"save",{model="bad"}))
        a.host=true
        assert(not control(a,"get").has_key)
        local form={base_url="https://test.example/v1/chat/completions",model="mini",
            strong_model="big",api_key="private-credential"}
        local res=control(a,"save",form)
        assert(res.saved and res.has_key and res.base_url=="https://test.example/v1")
        assert(not event[1]:find("credential") and not next(disks))
        assert(not control(b,"get"))
        request("同时调整跳跃和速度",b)
        local req=requests[1]
        assert(req.url=="https://test.example/v1/chat/completions" and req.method=="POST")
        assert(req.headers.Authorization=="Bearer private-credential" and not req.body:find("credential"))
        local body=fromjson(req.body)
        assert(body.model=="big" and body.tools[1]["function"].name=="submit_plan")
        config.allow={}
        respond({{op="set",stat="health",value=300}}) tick()
        assert(b.hp==180 and status()=="cancel")
    ''')


def test_settings_secret_lifecycle(game):
    game.execute('''
        local path="hacker_workshop/cloud.json"
        local info=control(a,"get")
        assert(info.has_key and info.remember and not event[1]:find("test-secret",1,true))
        local form={base_url="https://elsewhere.test/v1",model="mini"}
        assert(control(a,"save",form).error)
        form.api_key="another-secret"
        for _,url in ipairs({"http://bad.test","https://127.0.0.1","https://a:b@host.test",
                             "https://host.test/v1?key=abc","https://host.test:","https://..foo"}) do
            form.base_url=url
            assert(control(a,"save",form).error,url)
        end
        form.base_url="https://test.example:8443/v1/"
        form.remember=true
        assert(control(a,"save",form).saved and fromjson(disks[path]).api_key==form.api_key)
        assert(not event[1]:find("another-secret",1,true))
        form.api_key="" form.remember=false
        assert(control(a,"save",form).saved and not disks[path])
        request("随便一句话")
        assert(requests[1].headers.Authorization=="Bearer another-secret")
        form.model="updated"
        assert(control(a,"save",form).saved)
        respond({{op="set",stat="health",value=219}}) tick()
        assert(status()=="error" and a.hp==100)
    ''')


def test_check_synthetic_dry_run_and_json_fallback(game):
    game.execute('''
        gravity=500
        request("/check")
        assert(outgoing.world.gravity==800 and not outgoing.history and not outgoing.world.players)
        requests[1].success(400,"tool unsupported")
        assert(#requests==2 and not fromjson(requests[2].body).tools)
        local message={content=tojson({steps={{op="set",stat="gravity",value=80}}})}
        requests[2].success(200,tojson({choices={{message=message}}}))
        tick() tick() assert(status()=="done" and gravity==500)
        request("/check") respond({{op="spawn",kind="zombie"}}) tick()
        assert(status()=="error" and #created==0)
        request("/check") respond({{op="set",stat="gravity",value=0.1,mode="scale"}})
        tick() assert(status()=="done" and gravity==500)
    ''')


def test_transport_failures_and_untrusted_output(game):
    game.execute('''
        request("修改生命")
        requests[1].success(401,"test-secret")
        assert(#requests==1 and status()=="error" and not logs():find("test-secret",1,true))
        request("修改生命")
        requests[2].failed("test-secret") assert(status()=="error")
        request("修改生命")
        requests[3].success(200,"invalid")
        requests[4].success(200,"invalid")
        assert(status()=="error" and #requests==4)
        respond({{op="set",stat="health",value=219}},3)
        tick() assert(a.hp==100)
        HTTP=function() return false end
        request("修改生命") assert(status()=="error")
        HTTP=function() error("test-secret") end
        request("修改生命") assert(status()=="error" and not logs():find("test-secret",1,true))
        request("/health 150") tick() assert(a.hp==150)
    ''')


def test_api_form_is_owner_only_and_clears_secret(game):
    game.execute('''
        local methods,entries={},{}
        local panel={__index=function(_,k) return methods[k] or function() end end}
        local function make() return setmetatable({valid=true},panel) end
        function methods:Add(kind)
            local item=make()
            if kind=="DTextEntry" then entries[#entries+1]=item end
            if kind=="DCheckBoxLabel" then remember=item end
            if kind=="DButton" then apply=item end
            return item
        end
        function methods:GetTall() return 660 end
        function methods:SetText(s) self.value=s end
        function methods:GetText() return self.value end
        function methods:SetChecked(b) self.checked=b end
        function methods:GetChecked() return self.checked end
        function methods:SetEnabled(b) self.enabled=b end
        single=false
        LocalPlayer=function() return a end
        ScrW=function() return 1080 end
        Color=function(...) return {...} end
        vgui={Create=make}
        net.SendToServer=function() sent=event end
        include("hacker/client.lua")
        hook.HackerSettings(make()) assert(not sent)
        a.host=true
        hook.HackerSettings(make()) assert(sent[1]=="get" and not apply.enabled)
        input=tojson({model="fast",base_url="https://test.example/v1",has_key=true,remember=false})
        net.handlers.hacker_control()
        assert(apply.enabled and entries[4]:GetText()=="" and not remember:GetChecked())
        entries[4]:SetText("fake-key")
        apply.DoClick()
        local form=fromjson(sent[2])
        assert(sent[1]=="save" and form.api_key=="fake-key" and form.model=="fast" and not form.remember)
        assert(not apply.enabled and entries[4]:GetText()=="")
    ''')


CATALOG = """
util.CRC=function(path)
    local crc=0
    for i=1,#path do crc=(crc*31+path:byte(i))%4294967296 end
    return tostring(crc)
end
player_manager={GetAllPlayerModels=function() return {
    silver={title="Silver Wolf",model="models/hsr/silverwolf.mdl",category="HSR"},
    other={title="Visitor",model="models/test/other.mdl"},
    broken={title="Silver Wolf",model="models/../secret.mdl"}
} end}
list.Get=function() return {
    mod_a={Name="Silver Wolf Friendly",Class="npc_citizen",Model="models/hsr/silverwolf.mdl"},
    mod_b={Name="Admin Silver Wolf",Class="npc_citizen",Model="models/mod/private.mdl",AdminOnly=true},
    mod_c={Name="Silver Wolf",Class="custom_code",Model="models/mod/custom.mdl"}
} end
"""


def test_role_lookup_observation_then_execute():
    new_game(setup=CATALOG).execute("""
        request("召唤银狼并让我飞起来")
        assert(not outgoing.observation)
        respond({{op="lookup",query="银狼"}})
        assert(#requests==2 and #created==0 and not a.hacker_flying)
        local obs=outgoing.observation
        assert(obs.count==1 and obs.candidates[1].npc and obs.candidates[1].player)
        local id=obs.candidates[1].id
        respond({{op="character",kind=id},{op="set",stat="flight",value=1}})
        tick() tick()
        assert(status()=="done" and a.hacker_flying and a.jump==180,logs())
        assert(created[1].model=="models/hsr/silverwolf.mdl")
        request("/undo") tick()
        assert(not a.hacker_flying and not created[1].valid)
    """)


def test_role_guard_and_capability_mismatch():
    new_game(setup=CATALOG).execute("""
        request("给我一个美少女")
        assert(outgoing.observation.count==1)
        respond({{op="spawn",kind="citizen"}}) tick()
        assert(status()=="error" and #created==0)
        request("给我一个美少女")
        respond({{op="set",stat="health",value=333},{op="character",kind="not_a_candidate"}})
        tick() assert(status()=="error" and a.hp==100)
        request("给我一个美少女")
        local id=outgoing.observation.candidates[1].id
        badanim=true
        respond({{op="character",kind=id}})
        tick() assert(status()=="error" and not created[1].valid)
        request("我想获得自由飞行的能力")
        respond({{op="set",stat="jump",value=600}})
        tick() assert(status()=="error" and a.jump==180)
    """)


def test_role_lookup_limits_cancellation_and_empty_results(game):
    game.execute("""
        request("召唤银狼")
        respond({{op="lookup",query="银狼"}})
        assert(outgoing.observation.count==0)
        respond({{op="lookup",query="银狼"}})
        assert(status()=="error" and #requests==2 and #created==0)
        request("召唤银狼")
        respond({{op="lookup",query="银狼"}})
        request("/cancel")
        respond({{op="set",stat="speed",value=333}})
        tick() assert(status()=="cancel" and a.speed==350)
        request("角色")
        respond({{op="lookup",query="silver"},{op="spawn",kind="zombie"}})
        tick() assert(status()=="error" and #created==0)
    """)


def test_local_role_commands_undo_and_tags():
    new_game(False, CATALOG).execute("""
        config.character_tags={["models/test/other.mdl"]="测试角色"}
        request("/characters 测试角色") tick()
        local id=logs():match("(c%d+) · Visitor")
        assert(id,logs())
        request("/wear "..id) tick()
        assert(a.model=="models/test/other.mdl")
        request("/undo") tick() assert(a.model=="models/test.mdl")
        request("给我一个美少女") tick()
        assert(created[1].model=="models/hsr/silverwolf.mdl" and #requests==0)
        request("/character models/hsr/silverwolf.mdl") tick()
        assert(status()=="error" and #created==1)
    """)


def test_flight_permission_and_lifecycle():
    new_game(False).execute("""
        SERVER=true MOVETYPE_WALK=2
        include("hacker/flight.lua")
        single=false a.host=true
        request("/fly on @all",b) tick()
        assert(status()=="error" and not a.hacker_flying)
        request("让我获得飞行能力") tick()
        assert(a.hacker_flying and not b.hacker_flying and a.jump==180)
        hook.PlayerDeath(a) assert(not a.hacker_flying)
        request("/fly on @#2") tick() assert(b.hacker_flying)
        hook.PlayerEnteredVehicle(b) assert(not b.hacker_flying)
        request("/fly 2") tick() assert(status()=="error")
        request("/fly on") tick() request("/fly off") tick()
        assert(not a.hacker_flying and #requests==0)
    """)
