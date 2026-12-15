-- A single installer owns the Steam callbacks and the shared disk budget.
return function(H,write)
H.models={}
local session=tostring(os.time()).."-"..tostring(SysTime()).."-"..tostring(math.random(999999))
local pending,serial,loaded={},0,{}
local current,maintenanceAt=nil,math.huge
util.AddNetworkString("hacker_control")

local function manager(p)
    if not H.allowed(p) then return false end
    if game.SinglePlayer() then return true end
    for _,id in ipairs(H.config.managers or {}) do
        if id==p:SteamID64() then return true end
    end
    return false
end

local function steamID(value)
    if type(value)=="table" then value=value.id or value.publishedfileid or value.wsid end
    local key=type(value)=="number" and string.format("%.0f",value) or tostring(value)
    if #key<=20 and key:match("^[1-9]%d*$") then return key end
end

local function existing()
    local external,mounted={},{}
    for _,a in ipairs(engine.GetAddons() or {}) do
        local key=steamID(a.wsid)
        if key then external[#external+1]=key mounted[key]=a.mounted==true end
    end
    return external,mounted
end

local function rpc(data,cb,wait)
    serial=serial+1
    data.id="m"..serial
    pending[data.id]={cb=cb,untilAt=SysTime()+(wait or 30)}
    if not write(data) then
        pending[data.id]=nil
        cb(nil,"桥接离线，请启动 Python 桥接程序")
    end
    return data.id
end

local function work(request,cb,wait)
    request.session=session
    request.external=existing()
    return rpc({work=request},cb,wait)
end

function H.reply(data)
    local call=pending[data.id]
    if not call then return false end
    pending[data.id]=nil
    call.cb(data.work or data.settings,data.error)
    return true
end
function H.disconnected()
    maintenanceAt=math.huge
    local expired=pending
    pending={}
    for _,v in pairs(expired) do v.cb(nil,"桥接已断开，请检查 /addons") end
end
function H.ready() maintenanceAt=SysTime()+8 end

function H.abort(job)
    if current==job then current=nil end
    if job.transfer and pending[job.transfer] then
        pending[job.transfer]=nil
        write({id=job.transfer,cancel=true})
    end
end

local function client(p,kind,body)
    net.Start("hacker_control")
    net.WriteString(kind)
    net.WriteString(util.TableToJSON(body))
    net.Send(p)
end

local function active(job)
    return current==job and H.live(job) and manager(job.p)
end

local function exchange(job,kind,body,cb)
    serial=serial+1
    body.serial=serial
    job.serial,job.answer=serial,cb
    client(job.p,kind,body)
end

net.Receive("hacker_control",function(bits,p)
    if bits>40000 or not game.SinglePlayer() or not H.allowed(p) then return end
    local kind=net.ReadString()
    local value=util.JSONToTable(net.ReadString())
    if type(value)~="table" then return end
    if kind=="get" or kind=="save" then
        rpc({settings=kind=="save" and value or false},function(data,err)
            if H.allowed(p) then client(p,"api",{settings=data,error=err,saved=kind=="save"}) end
        end)
    elseif kind=="result" and current and active(current) and current.p==p
        and current.answer and value.serial==current.serial then
        local cb=current.answer
        current.answer=nil
        cb(value)
    end
end)

local function checkUpdates(rows,notify)
    if not steamworks or not steamworks.FileInfo then return end
    local i,changed,unknown=0,{},0
    local function nextItem()
        i=i+1
        local row=rows[i]
        if not row then
            notify("更新检查 · "..#changed.." 项可更新，"..unknown.." 项未知 "..table.concat(changed,", "))
            return
        end
        steamworks.FileInfo(row.key,function(data)
            if not data or data.error or data.banned then unknown=unknown+1
            elseif data.updated~=row.updated then changed[#changed+1]=row.key end
            nextItem()
        end)
    end
    nextItem()
end

local function prune(op,key,cb)
    work({op="list"},function(data,err)
        if err then return cb(nil,err) end
        local protected={}
        for _,row in ipairs(data.rows) do
            if row.probe and row.probe~="" and file.Exists(row.probe,"GAME") then
                protected[#protected+1]=row.key
            end
        end
        work({op=op,key=key,protected=protected},cb)
    end)
end

function H.maintenance(now)
    for id,v in pairs(pending) do
        if now>v.untilAt then pending[id]=nil write({id=id,cancel=true}) v.cb(nil,"桥接超时，请用 /addons 核实状态") end
    end
    if current then
        if not active(current) then current=nil
        elseif now>current.untilAt then current.stop(false,"资源管理超时，请用 /addons 核实状态") end
    elseif now>=maintenanceAt then
        maintenanceAt=now+86400
        prune("cleanup",nil,function(report,err)
            if err then print("[Hacker] "..err) return end
            if #report.removed>0 then print("[Hacker] "..report.message) end
            work({op="list"},function(data)
                if data and #data.rows>0 then checkUpdates(data.rows,function(msg) print("[Hacker] "..msg) end) end
            end)
        end)
    end
end

-- Validate every declared edge. An unavailable node aborts the entire plan.
local function resolve(job,root,cb)
    local graph,queue,seen={}, {root}, {[root]=true}
    local pos=0
    local function nextNode()
        if not active(job) then return end
        pos=pos+1
        local key=queue[pos]
        if not key then cb(graph) return end
        H.progress(job,"解析依赖 · 第 "..pos.." 项")
        steamworks.FileInfo(key,function(row)
            if not active(job) then return end
            if not row or row.error or row.banned or steamID(row.id)~=key or type(row.children)~="table"
                or not tonumber(row.updated) or not tonumber(row.size) or not row.owner then
                return job.stop(false,"条目不可用或依赖信息不完整 #"..key)
            end
            local deps={}
            for _,raw in pairs(row.children) do
                local child=steamID(raw)
                if not child or #deps>=32 then return job.stop(false,"依赖无效或过多") end
                deps[#deps+1]=child
                if not seen[child] then
                    seen[child]=true
                    queue[#queue+1]=child
                    if #queue>32 then return job.stop(false,"依赖树超过 32 项，已停止") end
                end
            end
            table.sort(deps)
            graph[key]={title=H.clean(row.title or key,80),owner=tostring(row.owner),
                updated=tonumber(row.updated),size=tonumber(row.size),deps=deps}
            nextNode()
        end)
    end
    nextNode()
end

local function mount(job,data)
    local index=0
    local function nextMount()
        if not active(job) then return end
        index=index+1
        local item=data.mounts[index]
        if not item then
            work({op="verify",order=data.order},function(report,err)
                if not active(job) then return end
                if err then return job.stop(false,err) end
                for _,asset in ipairs(data.mounts) do
                    if asset.probe:sub(-4)==".mdl" and util.IsValidProp(asset.probe) then
                        local alias="ws"..asset.key
                        H.models[alias]={model=asset.probe,key=asset.key}
                        H.notice(job.p,"已验证道具 · /spawn "..alias)
                    end
                end
                job.stop(true,"安装 "..data.count.." 项，核验 "..#data.mounts.." 个管理包 · "..
                    (game.SinglePlayer() and "单机双端资源可见" or "仅服务器已核验，客户端需要同版资源"))
            end)
            return
        end
        H.progress(job,"挂载与核验 #"..item.key,index-1,#data.mounts)
        local ok,why=H.mount(item,loaded)
        if not ok then return job.stop(false,why) end
        if game.SinglePlayer() then
            exchange(job,"mount",item,function(reply)
                if not reply.ok then return job.stop(false,"客户端核验失败，管理副本已保留，可能需重启") end
                nextMount()
            end)
        else nextMount() end
    end
    nextMount()
end

function H.install(job,key,update,done)
    if not manager(job.p) then return done(false,"无资源管理权限") end
    if current and active(current) then return done(false,"已有安装进行中") end
    if not steamworks or not steamworks.FileInfo then return done(false,"无法查询 Steam") end
    current=job
    job.managing=true
    job.untilAt=SysTime()+120
    job.stop=function(ok,msg)
        if current~=job then return end
        current=nil
        done(ok,msg)
        job.managing=false
    end
    resolve(job,key,function(graph)
        local _,mounted=existing()
        for id in pairs(graph) do
            if mounted[id]==false then return job.stop(false,"已有订阅未挂载，请先在主菜单启用 #"..id) end
        end
        local request={op="prepare",key=key,graph=graph,update=update}
        work(request,function(plan,err)
            if not active(job) then return end
            if err then return job.stop(false,err) end
            local i,paths=0,{}
            local native=game.SinglePlayer() and not H.config.use_steamcmd
            if not native then
                for _,id in ipairs(plan.need) do paths[id]="steamcmd" end
                i=#plan.need
            end
            local function step()
                if not active(job) then return end
                i=i+1
                local id=plan.need[i]
                job.untilAt=SysTime()+240
                if not id then
                    local timeout=native and 230 or 60+185*#plan.need
                    job.untilAt=SysTime()+timeout+10
                    H.progress(job,native and "检查 GMA、冲突与磁盘配额" or "SteamCMD 下载及校验中")
                    request.op,request.paths="install",paths
                    job.transfer=work(request,function(data,why)
                        if not active(job) then return end
                        if why then return job.stop(false,why) end
                        mount(job,data)
                    end,timeout)
                    return
                end
                H.progress(job,"下载 #"..id.." · "..graph[id].title,i-1,#plan.need)
                exchange(job,"download",{key=id},function(reply)
                    if not reply.path then return job.stop(false,"下载失败或属于现有订阅 #"..id) end
                    paths[id]=reply.path
                    step()
                end)
            end
            step()
        end)
    end)
end

function H.used(key)
    work({op="touch",key=key},function(_,err)
        if err then print("[Hacker] 使用记录失败 · "..err) end
    end)
end

function H.shouldInstall(job)
    if not manager(job.p) then return false end
    if job.text:match("^/install ") then return true end
    if job.text:sub(1,1)=="/" then return false end
    if job.text:find("不要",1,true) or job.text:find("不安装",1,true) then return false end
    return H.config.auto_install==true or job.text:match("^安装") or job.text:match("^帮我安装")
        or job.text:match("^下载并安装") or job.text:lower():match("^install ")
end

function H.manage(job,text,done)
    local cmd,key=text:match("^/(%S+)%s*(.-)%s*$")
    local ops={install=true,update=true,addons=true,pin=true,unpin=true,cleanup=true,remove=true,updates=true}
    if not ops[cmd] then return false end
    if not manager(job.p) then done(false,"仅单机或私服资源管理员可使用") return true end
    if current and active(current) then done(false,"安装进行中，请稍后重试") return true end
    if cmd=="install" and key~="" and not steamID(key) then
        job.searching=true
        job.deadline=SysTime()+20
        H.discover(job,{scope="workshop",query=key},function(ok,msg)
            job.searching=false
            done(ok,msg)
        end)
        return true
    end
    if cmd~="addons" and cmd~="updates" and cmd~="cleanup" and not steamID(key) then
        done(false,"请使用 Workshop 数字 ID，例如 /install 123456789") return true
    end
    if cmd=="install" or cmd=="update" then H.install(job,key,cmd=="update",done) return true end
    job.managing=true
    job.managementTimeout=SysTime()+60
    if cmd=="remove" or cmd=="cleanup" then
        prune(cmd,key,function(data,err)
            if H.live(job) then done(not err,err or data.message) end
        end)
        return true
    end
    work({op=(cmd=="addons" or cmd=="updates") and "list" or cmd,key=key},function(data,err)
        if not H.live(job) then return end
        if err then return done(false,err) end
        if cmd=="updates" then
            checkUpdates(data.rows,function(msg) if H.live(job) then done(true,msg) end end)
        elseif cmd=="addons" then
            local total=0
            for _,r in ipairs(data.rows) do
                total=total+r.size
                H.notice(job.p,("#%s  %s · %.1f MB · %s%s%s\n使用 %d 次 · %s · 依赖 %s"):format(
                    r.key,r.title,r.size/1048576,r.state,r.pinned and " · 固定" or "",r.idle and " · 闲置" or "",
                    r.uses,r.last>0 and os.date("%Y-%m-%d",r.last) or "未使用",table.concat(r.deps,",")))
            end
            done(true,("管理 %d 项 · %.1f / %.1f MB"):format(#data.rows,total/1048576,data.budget/1048576))
        else done(true,data.message) end
    end)
    return true
end
end
