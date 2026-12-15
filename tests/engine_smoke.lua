-- Test fixture on a temporary local server only.
-- Copy this file ONLY to lua/autorun/server/ on an isolated sandbox test server.
-- Use gm_flatgrass, +maxplayers 3 and +sv_hibernate_think 1. It creates a bot and test NPC.
local function log(...) print("[HKTEST]",...) end
local function after(t,f)
    timer.Simple(t,function() local ok,err=xpcall(f,debug.traceback) if not ok then log("FAIL",err) end end)
end
hook.Add("InitPostEntity","hk_smoke",function()
    after(2,function()
        assert(net.Receivers.hacker_request and hook.GetTable().Move.hacker_flight,"autorun missing")
        local p=player.CreateNextBot("HackerTest")
        assert(IsValid(p),"no bot")
        log("BOT",p:SteamID64(),p:Alive(),p:GetModel())
        local H={config={},clean=function(s,l) return utf8.sub(utf8.force(tostring(s)),1,l) end}
        list.Set("NPC","hkfixture",{Name="Silver Wolf Fixture",Class="npc_citizen",Model="models/Humans/Group01/Female_04.mdl"})
        include("hacker/characters.lua")(H)
        include("hacker/actions.lua")(H)
        local function perform(step)
            local job={p=p,localInput=true,changes={},state={stack={}}}
            local action=H.prepare(job,{step})[1]
            local msg=H.execute(job,action)
            log(step.op,msg)
            return function()
                job.state.stack[1]=job.changes
                log("UNDO",H.execute(job,{op="undo"}))
            end
        end
        after(1,function()
            log("START",p:Alive(),p:GetPos(),p:GetMoveType(),p:Health(),p:GetModel())
            log("MODELS",table.Count(player_manager.AllValidModels()))
            local girls=H.characters("美少女")
            log("MATCH",#girls,girls[1] and girls[1].title)
            local undo=perform({op="character",kind=girls[1].id})
            after(0.3,function()
                local e=ents.FindByClass("npc_citizen")[1]
                assert(IsValid(e) and e:GetModel():lower()=="models/humans/group01/female_04.mdl","wrong model")
                undo()
                log("NPC PASS")
            end)
        end)
        after(2,function()
            local model=p:GetModel()
            local items=H.characters("alyx")
            for _,v in ipairs(items) do
                if v.player then
                    local undo=perform({op="wear",kind=v.id})
                    assert(p:GetModel():lower()==v.model:lower(),"model readback")
                    undo()
                    assert(p:GetModel()==model,"model undo")
                    log("WEAR PASS")
                    return
                end
            end
            error("no alyx")
        end)
        after(3,function()
            local z=p:GetPos().z
            local undo=perform({op="set",stat="flight",value=1})
            local up=true
            hook.Add("StartCommand","hk_start",function(person,cmd)
                if person~=p then return end
                cmd:ClearButtons()
                cmd:ClearMovement()
                if up then cmd:SetButtons(IN_JUMP) end
            end)
            after(0.5,function()
                up=false
                local high=p:GetPos().z
                log("ASCEND",z,high)
                after(0.6,function()
                    local stable=p:GetPos().z
                    log("HOVER",stable)
                    hook.Remove("StartCommand","hk_start")
                    undo()
                    assert(high>z+50 and math.abs(stable-high)<10,"motion mismatch")
                    assert(not p:GetNWBool("hacker_flying",false),"flag undo")
                    log("FLIGHT PASS")
                end)
            end)
        end)
        after(5,function() log("DONE") end)
    end)
end)
