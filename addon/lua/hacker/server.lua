local config=util.JSONToTable(file.Read("hacker_workshop/access.json","DATA") or "{}",false,true) or {}
local H={config=config}
local states, jobs, queue = {},{},{}
local seq=0
util.AddNetworkString("hacker_request")
util.AddNetworkString("hacker_result")

function H.owner(p)
    return IsValid(p) and p:IsPlayer() and (game.SinglePlayer() or p:IsListenServerHost())
end

function H.allowed(p)
    if not IsValid(p) or not p:IsPlayer() then return false end
    if H.owner(p) then return true end
    if config.private~=true or type(config.allow)~="table" then return false end
    for _,id in ipairs(config.allow) do
        if id==p:SteamID64() then return true end
    end
    return false
end

hook.Add("PlayerInitialSpawn","hacker_access",function(p)
    p:SetNWBool("hacker_access",H.allowed(p))
end)

function H.clean(str,limit)
    return utf8.sub(utf8.force(tostring(str)),1,limit):gsub("[%c]"," ")
end

local function emit(p,event,text,n,total)
    if not IsValid(p) then return end
    net.Start("hacker_result")
    net.WriteString(event)
    net.WriteString(utf8.sub(utf8.force(tostring(text)),1,1200))
    net.WriteUInt(n or 0,16)
    net.WriteUInt(total or 0,16)
    net.Send(p)
end

function H.notice(p,msg) emit(p,"log",msg) end
function H.progress(job,msg,n,total) emit(job.p,"progress",msg,n,total) end
function H.live(job) return jobs[job.id]==job and H.allowed(job.p) end

include("hacker/characters.lua")(H)
include("hacker/actions.lua")(H)
include("hacker/workshop.lua")(H)
include("hacker/cloud.lua")(H)

-- Only the operator's explicit resource list, never an AI-selected download.
if not game.SinglePlayer() and type(config.resources)=="table" then
    local registered={}
    for _,id in ipairs(config.resources) do
        if type(id)=="string" and id:match("^[1-9]%d*$") and #id<=20 and not registered[id] then
            resource.AddWorkshop(id)
            registered[id]=true
        end
    end
end

local function finish(job,status,msg)
    if jobs[job.id]~=job then return end
    jobs[job.id]=nil
    job.state.job=nil
    if status~="done" and #job.changes>0 then
        msg=msg.." · 已发生 "..#job.changes.." 项变更，可尝试撤销"
    end
    if IsValid(job.p) then
        H.remember(job)
        local history=job.state.history
        history[#history+1]={request=job.text,result=job.results,status=status,summary=H.clean(msg,110)}
        if #history>6 then table.remove(history,1) end
        emit(job.p,status,msg)
        ServerLog(("[Hacker] #%s user=%d %s %s\n"):format(job.id,job.p:UserID(),status,H.clean(msg,140)))
    end
end

local function cancel(job)
    if job.verify then
        job.stopping=true -- an already issued command must still be read back
        return
    end
    finish(job,"cancel","已取消后续步骤")
end

local function enqueue(job,prepared)
    job.planning=false
    job.steps=prepared
    job.index=1
    queue[#queue+1]=job
    H.progress(job,"等待服务端执行",0,#prepared)
end

-- A few deterministic phrases are useful even before connecting a model.
local phrases={
    ["让我飞起来"]="/fly on",["让我获得飞行能力"]="/fly on",["开启飞行"]="/fly on",
    ["关闭飞行"]="/fly off",["停止飞行"]="/fly off",["让我飞"]="/fly on",
    ["当前状态"]="/status",["附近有什么"]="/nearby",["撤销"]="/undo",
    ["恢复刚才的重力"]="/undo gravity",["恢复重力"]="/undo gravity",
    ["生成三只僵尸"]="/spawn zombie 3",["开启丧尸末日"]="/spawn zombie 4 3"
}
local function manual(text)
    text=phrases[text] or text
    if text=="把重力降到现在的十分之一" or text=="重力变成十分之一" then
        return {{op="set",stat="gravity",mode="scale",value=0.1}}
    end
    local cmd,arg=string.match(text,"^/(%S+)%s*(.-)%s*$")
    if cmd=="fly" then
        local mode,target=arg:match("^(%S+)%s*(.-)$")
        return {{op="set",stat="flight",value=({on=1,off=0})[mode or "on"],target=target~="" and target or nil}}
    elseif cmd=="characters" then return {{op="characters",query=arg~="" and arg or nil}}
    elseif cmd=="character" or cmd=="wear" then return {{op=cmd,kind=arg}}
    elseif cmd=="status" or cmd=="players" or cmd=="nearby" then
        return {{op="inspect",query=cmd=="status" and "world" or cmd}}
    elseif cmd=="undo" then return {{op="undo",stat=arg~="" and arg or nil}}
    elseif cmd=="find" or cmd=="local" then
        return {{op="discover",query=arg,scope=cmd=="find" and "workshop" or "local"}}
    elseif cmd=="gravity" or cmd=="time" or cmd=="jump" or cmd=="armor" or cmd=="speed" or cmd=="health" then
        local num,target=arg:match("^(%S+)%s*(.-)$")
        return {{op="set",stat=cmd,value=tonumber(num),target=target~="" and target or nil}}
    elseif cmd=="spawn" then
        local alias,n,w=arg:match("^([%w_]+)%s*(%d*)%s*(%d*)$")
        return {{op="spawn",kind=alias,count=tonumber(n),waves=tonumber(w)}}
    end
end

local function start(p,text,entry)
    local state=states[p] or {stack={},history={},last=0}
    states[p]=state
    if text=="/cancel" then
        if state.job then cancel(state.job) else emit(p,"cancel","当前没有任务") end
        return
    end
    if state.job then return H.notice(p,"任务进行中，先取消或等待完成") end
    if text=="/clear" then
        state.history={}
        return emit(p,"done","已清空本次对话上下文，撤销记录保留")
    end
    if state.last>0 and SysTime()<state.last+0.6 and not entry then return emit(p,"error","操作过快，请稍后重试") end
    state.last=SysTime()
    seq=seq+1
    local job={p=p,state=state,text=text,id="h"..seq,changes={},results={},entry=entry}
    jobs[job.id],state.job=job,job
    local checkOnly=text=="/check"
    local steps=manual(text)
    if not steps and not H.configured() and (text=="给我一个美少女" or text=="生成一个美少女") then
        local choices=H.characters("美少女")
        if #choices>0 then steps={{op="character",kind=choices[1].id}}
        else return finish(job,"ask","未找到匹配的角色。用 /characters 检查已装角色或配置 character_tags。") end
    end
    if steps then
        job.localInput=true
        local ok,prepared=pcall(H.prepare,job,steps)
        if not ok then return finish(job,"error",prepared) end
        return enqueue(job,prepared)
    end
    if text:sub(1,1)=="/" and not checkOnly then
        return finish(job,"error","未知命令，输入 / 查看补全")
    end
    local ok,why=pcall(H.mentions,job)
    if not ok then return finish(job,"error",why) end
    if not H.configured() then
        local msg=H.owner(p) and "点击右上角 API 设置云端模型" or "服务器尚未配置模型"
        return finish(job,"error",msg.." · /status 或「生成三只僵尸」可直接使用")
    end
    job.planning=true
    job.deadline=SysTime()+43
    H.progress(job,checkOnly and "正在测试模型，不会修改游戏" or "云端正在规划")
    local sent=pcall(H.plan,job,checkOnly,function(plan,err)
        if not job.planning or not H.live(job) then return end
        if not plan then return finish(job,"error",err) end
        if checkOnly then
            local step=plan[1]
            if #plan==1 and step.op=="set" and step.stat=="gravity"
                and step.value*(step.mode=="scale" and 800 or 1)==80 then
                return finish(job,"done","模型测试通过 · 模拟重力 800 → 80，游戏未改变")
            end
            return finish(job,"error","模型响应未通过模拟测试，游戏未改变")
        end
        enqueue(job,plan)
    end)
    if not sent then finish(job,"error","无法创建云端请求") end
end

function H.nativeUndo(p,entry) start(p,"/undo",entry) end

net.Receive("hacker_request",function(bits,p)
    if bits>8200 or not IsValid(p) then return end
    if not H.allowed(p) then return emit(p,"error","仅在单机或获授权的私人服务器上可用") end
    local text=string.Trim(utf8.force(net.ReadString()))
    if #text==0 or #text>960 or text:find("%c") then return emit(p,"error","输入过长或含控制字符") end
    start(p,text)
end)

local function complete(job,msg)
    local s=job.steps[job.index]
    if s.op=="inspect" and (not s.query or s.query=="world") then
        msg=msg..(H.configured() and "\n已配置云端 · /check 可测试" or "\n本地模式 · 未配置模型")
    end
    msg=(s.approximate and "近似效果 · " or "")..msg
    job.results[#job.results+1]={op=s.op,stat=s.stat,kind=s.kind,target=s.target,result=H.clean(msg,160)}
    H.notice(job.p,msg)
    H.progress(job,"已核验步骤",job.index,#job.steps)
    job.index=job.index+1
    if job.stopping then return finish(job,"cancel","已核验在途操作，取消后续步骤") end
    if job.index>#job.steps then return finish(job,"done","已处理 "..#job.steps.." 步") end
    queue[#queue+1]=job
end

local function execute(job)
    local s=job.steps[job.index]
    if s.op=="clarify" then return finish(job,"ask","模型询问 · "..s.query) end
    if s.op=="discover" then
        job.searching=true
        job.deadline=SysTime()+15
        H.discover(job,s,function(ok,msg)
            if not H.live(job) or not job.searching then return end
            job.searching=false
            if ok then complete(job,msg) else finish(job,"error",msg) end
        end)
        return
    end
    local result
    if job.verify then
        local f=job.verify
        job.verify=nil
        result=f()
    else result=H.execute(job,s) end
    if result then complete(job,result)
    elseif job.verify then table.insert(queue,1,job)
    else queue[#queue+1]=job end
end

hook.Add("Think","hacker_scheduler",function()
    local now=SysTime()
    for _,job in pairs(jobs) do
        if not H.allowed(job.p) then finish(job,"cancel","已失去权限")
        elseif (job.planning or job.searching) and now>job.deadline then
            finish(job,"error",job.searching and "Workshop 检索超时" or "模型超时，未执行")
        end
    end
    for i=1,#queue do
        local job=table.remove(queue,1)
        if H.live(job) then
            if not job.nextAt or now>=job.nextAt then
                local ok,err=pcall(execute,job)
                if not ok then finish(job,"error",err) end
                break
            end
            queue[#queue+1]=job
        end
    end
end)

hook.Add("PlayerDisconnected","hacker_leave",function(p)
    if states[p] and states[p].job then cancel(states[p].job) end
    states[p]=nil
end)
