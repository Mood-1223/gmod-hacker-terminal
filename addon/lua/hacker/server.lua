local config=util.JSONToTable(file.Read("hacker/config.json","DATA") or "{}",false,true) or {}
local H={config=config}
local states, jobs, queue = {},{},{}
local socket,connected,connectAt,connectStarted=nil,false,0,0
local seq=0
util.AddNetworkString("hacker_request")
util.AddNetworkString("hacker_result")

function H.allowed(p)
    if not IsValid(p) or not p:IsPlayer() then return false end
    if game.SinglePlayer() then return true end
    if config.private~=true or type(config.allow)~="table" then return false end
    for _,id in ipairs(config.allow) do
        if id==p:SteamID64() then return true end
    end
    return false
end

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

include("hacker/actions.lua")(H)
include("hacker/workshop.lua")(H)

local function finish(job,status,msg)
    if jobs[job.id]~=job then return end
    if job.managing then H.abort(job) end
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

local function write(data)
    if not connected then return false end
    return pcall(function() socket:write(util.TableToJSON(data)) end)
end
H.mount=include("hacker/mount.lua")
include("hacker/manager.lua")(H,write)
local function cancel(job)
    if job.verify then
        job.stopping=true -- an already issued command must still be read back
        return
    end
    if job.planning then write({id=job.id,cancel=true}) end
    finish(job,"cancel","已取消后续步骤")
end

local function enqueue(job,steps)
    job.planning=false
    local ok,prepared=pcall(H.prepare,job,steps)
    if not ok then return finish(job,"error",prepared) end
    job.steps=prepared
    job.index=1
    queue[#queue+1]=job
    H.progress(job,"等待服务端执行",0,#prepared)
end

local function onMessage(msg)
    if #msg>262144 then return end
    local data=util.JSONToTable(msg)
    if not data or not data.id then return end
    if H.reply(data) then return end
    local job=jobs[data.id]
    if not job or not job.planning or not H.live(job) then return end
    if data.error then return finish(job,"error",data.error) end
    enqueue(job,data.steps)
end

local function lost(ws)
    if socket~=ws then return end
    connected,socket,connectAt=false,nil,SysTime()+5
    H.disconnected()
    for _,job in pairs(jobs) do
        if job.planning then finish(job,"error","桥接连接中断，未执行") end
    end
end
local function connect()
    if type(config.token)~="string" or #config.token<32 then return end
    if not game.SinglePlayer() and config.private~=true then return end
    if not GWSockets then
        pcall(require,"gwsockets")
        if not GWSockets then
            print("[Hacker] GWSockets missing. Manual commands still available.")
            connectAt=SysTime()+60
            return
        end
    end
    local ws=GWSockets.createWebSocket("ws://127.0.0.1:18765/plan",false)
    socket,connectStarted=ws,SysTime()
    ws:setHeader("X-Hacker-Token",config.token)
    function ws:onConnected() if self==socket then connected=true H.ready() end end
    function ws:onDisconnected() lost(self) end
    function ws:onError() lost(self) end
    function ws:onMessage(msg) if self==socket then onMessage(msg) end end
    ws:open()
end

local function manual(text)
    local cmd,arg=string.match(text,"^/(%S+)%s*(.-)%s*$")
    if cmd=="status" or cmd=="players" or cmd=="nearby" then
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
    if SysTime()<state.last+0.6 and not entry then return emit(p,"error","操作过快，请稍后重试") end
    state.last=SysTime()
    seq=seq+1
    local job={p=p,state=state,text=text,id="h"..seq,changes={},results={},entry=entry}
    jobs[job.id],state.job=job,job
    if text:sub(1,1)=="/" then
        if H.manage(job,text,function(ok,msg)
            finish(job,ok and "done" or "error",msg)
        end) then return end
        local steps=manual(text)
        if not steps then return finish(job,"error","未知命令，输入 / 查看补全") end
        return enqueue(job,steps)
    end
    local ok,why=pcall(H.mentions,job)
    if not ok then return finish(job,"error",why) end
    if not connected then return finish(job,"error","桥接离线 · 检查 GWSockets、令牌和 Python 服务。可用 /status 自检") end
    job.planning=true
    job.deadline=SysTime()+43
    H.progress(job,"云端正在规划")
    if not write({id=job.id,request=text,world=H.snapshot(p),history=state.history}) then
        finish(job,"error","请求发送失败")
    end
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
        msg=msg..(connected and "\n桥接已连接 · 模型响应以实际请求为准" or "\n桥接离线 · 本地命令仍可用")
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
            if not H.live(job) or not (job.searching or job.managing) then return end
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
    H.maintenance(now)
    if not socket and now>=connectAt then
        connectAt=now+10
        local ok=pcall(connect)
        if not ok then socket=nil connected=false print("[Hacker] websocket init failed") end
    elseif socket and not connected and now>connectStarted+8 then
        local ws=socket
        lost(ws)
        pcall(function() ws:closeNow() end)
    end
    for _,job in pairs(jobs) do
        if not H.allowed(job.p) then finish(job,"cancel","已失去权限")
        elseif job.managementTimeout and now>job.managementTimeout then
            finish(job,"error","管理操作超时，请用 /addons 核验")
        elseif (job.planning or job.searching) and now>job.deadline then
            if job.planning then write({id=job.id,cancel=true}) end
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
hook.Add("ShutDown","hacker_stop",function()
    if socket then socket:closeNow() end
end)
