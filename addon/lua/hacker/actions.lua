-- All mutations happen here, on the server. Model strings are never code.
return function(H)
local kinds = {
    zombie = {npc="npc_zombie"}, fast_zombie = {npc="npc_fastzombie"},
    headcrab = {npc="npc_headcrab"}, citizen = {npc="npc_citizen"},
    crow = {npc="npc_crow"}, antlion = {npc="npc_antlion"},
    crate = {model="models/props_junk/wood_crate001a.mdl"},
    barrel = {model="models/props_c17/oildrum001.mdl"},
    chair = {model="models/props_c17/furniturechair001a.mdl"}
}
local stats = {
    flight = {0,1,"飞行",function(p) return p:GetNWBool("hacker_flying",false) and 1 or 0 end,
        function(p,v)
            if v==1 and (not p:Alive() or p:InVehicle() or p:GetMoveType()~=MOVETYPE_WALK) then
                error("飞行需要存活、离开载具并恢复普通移动",0)
            end
            p:SetNWBool("hacker_flying",v==1)
        end},
    gravity = {0, 3000, "重力", function() return GetConVar("sv_gravity"):GetFloat() end,
        function(_, v) RunConsoleCommand("sv_gravity",string.format("%.6f",v)) end, global=true},
    time = {0.1, 3, "时间倍率", game.GetTimeScale, function(_, v) game.SetTimeScale(v) end, global=true},
    speed = {50, 1500, "跑速", function(p) return p:GetRunSpeed() end, function(p,v) p:SetRunSpeed(v) end},
    jump = {10, 1000, "跳跃力", function(p) return p:GetJumpPower() end, function(p,v) p:SetJumpPower(v) end},
    health = {1, 500, "生命", function(p) return p:Health() end, function(p,v) p:SetHealth(v) end},
    armor = {0, 500, "护甲", function(p) return p:Armor() end, function(p,v) p:SetArmor(v) end}
}
local function check(ok, why)
    if not ok then error(why, 0) end
end
local function close(a,b) return math.abs(a-b) < 0.001 end

function H.kinds()
    local out = table.Copy(kinds)
    for alias, class in pairs(H.config.npcs or {}) do
        if type(alias)=="string" and string.match(alias,"^[a-z0-9_]+$") and not out[alias]
            and type(class)=="string" and list.HasEntry("NPC",class) then
            out[alias] = {npc=class}
        end
    end
    return out
end

function H.snapshot(p)
    local players, aliases = {}, {}
    for _,pl in ipairs(player.GetAll()) do
        players[#players+1] = {id=pl:UserID(), name=H.clean(pl:Nick(),40)}
    end
    for k in pairs(H.kinds()) do aliases[#aliases+1]=k end
    local focus = p:GetEyeTrace().Entity
    return {map=game.GetMap(), gravity=stats.gravity[4](), time=game.GetTimeScale(),
        me=p:UserID(), flight=stats.flight[4](p), health=p:Health(), armor=p:Armor(), speed=p:GetRunSpeed(), jump=p:GetJumpPower(),
        aim=IsValid(focus) and focus:GetClass() or "", players=players, kinds=aliases}
end

local function inspect(job,query)
    local p, out = job.p, {}
    local w = H.snapshot(p)
    if query=="players" then
        for _,pl in ipairs(w.players) do out[#out+1] = "#"..pl.id.." "..pl.name end
    elseif query=="nearby" then
        for _,e in ipairs(ents.FindInSphere(p:GetPos(),650)) do
            if e~=p and IsValid(e) then
                out[#out+1] = e:GetClass().." ["..e:EntIndex().."]"
                if #out>=16 then break end
            end
        end
    else
        return ("地图 %s · 重力 %g · 时间 ×%g · 玩家 %d\n生命 %d · 护甲 %d · 跑速 %g · 跳跃 %g · 准星 %s")
            :format(w.map,w.gravity,w.time,#w.players,w.health,w.armor,w.speed,w.jump,w.aim)
    end
    return #out>0 and table.concat(out,"  /  ") or "未找到附近实体"
end

-- The resolver freezes actual player references. Never retarget a recycled slot.
local function resolve(job,selector)
    selector = selector or "me"
    check(type(selector)=="string" and #selector<=120,"目标格式错误")
    local result, seen = {}, {}
    local function add(pl)
        if not seen[pl] then result[#result+1]=pl end
        seen[pl]=true
    end
    if selector=="all" or selector=="@all" then
        for _,pl in ipairs(player.GetAll()) do add(pl) end
    else
        for part in string.gmatch(selector..",","(.-),") do
            part=string.Trim(part):gsub("^@","")
            if part=="me" then add(job.p)
            else
                local match
                for _,pl in ipairs(player.GetAll()) do
                    if ("#"..pl:UserID())==part or (part:sub(1,1)~="#" and pl:Nick()==part) then
                        check(not match,"玩家重名，请用 @#编号")
                        match=pl
                    end
                end
                check(match,"找不到该玩家，请用 @ 补全")
                add(match)
            end
        end
    end
    check(#result>0 and #result<=64,"目标数量无效或超过 64")
    return result
end

-- Bind explicit mentions before model inference. A nickname is not an identity.
function H.mentions(job)
    local named={}
    local any=false
    for suffix in job.text:gmatch("@([^@%s]+)") do
        local selector=suffix:match("^(#%d+)")
        if not selector then
            for _,pl in ipairs(player.GetAll()) do
                local nick=pl:Nick()
                if #nick>0 and suffix:sub(1,#nick)==nick and (not selector or #nick>#selector) then
                    selector=nick
                end
            end
        end
        selector=selector or suffix:match("^(all)%f[%W]") or suffix:match("^(me)%f[%W]")
        check(selector,"@ 目标未找到，请用补全选择玩家编号")
        for _,p in ipairs(resolve(job,selector)) do named[p]=true end
        any=true
    end
    if any then job.named=named end
end

local keys = {characters="query",character="kind",wear="kind",inspect="query", set="stat value mode target", spawn="kind count waves interval target attitude",
    discover="query scope", undo="stat", clarify="query"}
local function bounded(n,low,high)
    return type(n)=="number" and n>=low and n<=high and n==math.floor(n)
end

function H.prepare(job,steps)
    check(type(steps)=="table" and #steps>=1 and #steps<=6,"计划长度无效")
    for i in pairs(steps) do check(bounded(i,1,#steps),"计划必须为连续数组") end
    local total, searches, gravity = 0,0,0
    for i=1,#steps do
        local s=steps[i]
        check(type(s)=="table" and keys[s.op],"未授权的操作")
        for k in pairs(s) do
            check(type(k)=="string" and (k=="op" or k=="approximate" or
                (not k:find("%s") and (" "..keys[s.op].." "):find(" "..k.." ",1,true))),"不支持的参数")
        end
        for _,k in ipairs({"target","kind","attitude","query","scope","stat","mode"}) do
            check(s[k]==nil or (type(s[k])=="string" and #s[k]>0 and #s[k]<=300 and not s[k]:find("%c")),"字段类型错误")
        end
        for _,k in ipairs({"count","waves","interval"}) do
            check(s[k]==nil or type(s[k])=="number","无效的数量")
        end
        check(s.approximate==nil or type(s.approximate)=="boolean","标记错误")
        if s.op=="characters" then
            check(job.localInput and #steps==1,"查询须独立执行")
        elseif s.op=="wear" or s.op=="character" then
            local role=H.character(job,s)
            if s.op=="wear" then
                s.model=role.model
                s.players=resolve(job,"me")
            else
                s.def={npc="npc_citizen",costume=role.model}
                s.count,s.waves,s.interval=1,1,5
                total=total+1
            end
            s.label=role.label
        elseif s.op=="undo" then
            check(#steps==1 and (s.stat==nil or stats[s.stat]),"撤销须独立执行")
        elseif s.op=="inspect" then
            check(s.query==nil or s.query=="world" or s.query=="players" or s.query=="nearby","未知查询")
        elseif s.op=="set" then
            if s.stat=="flight" then
                check(s.mode~="scale" and (s.value==0 or s.value==1),"飞行请使用 /fly on 或 /fly off")
            end
            local spec = stats[s.stat]
            check(spec and type(s.value)=="number" and math.abs(s.value)<=100000,"未知属性或数值")
            check(s.mode==nil or s.mode=="absolute" or s.mode=="scale","未知数值模式")
            check(not spec.global or s.target==nil,"全局规则不能指定玩家")
            if s.mode~="scale" then
                check(s.value>=spec[1] and s.value<=spec[2],spec[3].." 超出允许范围")
            end
            if s.stat=="gravity" then gravity=gravity+1 check(gravity==1,"请合并重力变更") end
            if not spec.global then s.players=resolve(job,s.target) end
        elseif s.op=="spawn" then
            s.def = H.kinds()[s.kind]
            check(s.def,"该类别未获准生成，请先用 /find 搜索")
            s.count,s.waves,s.interval = s.count or 1,s.waves or 1,s.interval or 5
            check(bounded(s.count,1,8) and bounded(s.waves,1,5) and bounded(s.interval,2,30),"波次数量或间隔超限")
            check(not s.attitude or (s.def.npc and (s.attitude=="friendly" or s.attitude=="hostile")),"不支持的阵营")
            check(s.attitude or not s.target,"NPC 目标需指定阵营关系")
            if s.attitude then s.players=resolve(job,s.target) end
            total=total+s.count*s.waves
        else
            check(type(s.query)=="string" and #s.query>0 and #s.query<=300 and not s.query:find("%c"),"查询文字无效")
            if s.op=="discover" then
                searches=searches+1
                check(s.scope==nil or s.scope=="auto" or s.scope=="local" or s.scope=="workshop","搜索范围错误")
            else check(#steps==1,"澄清问题须独立返回") end
        end
        if job.named and s.players then
            for _,p in ipairs(s.players) do
                check(job.named[p],"计划超出 @ 指定玩家范围，已拒绝")
            end
        end
    end
    check(total<=24 and searches<=1,"单次最多生成 24 个实体并搜索 1 次")
    return steps
end

local function change(job,s)
    local spec, changes = stats[s.stat], {}
    for _,p in ipairs(s.players or {job.p}) do
        check(IsValid(p) and (spec.global or p:Alive()),"玩家已离线或死亡，跳过本步")
        local old = spec[4](p)
        local new = s.mode=="scale" and old*s.value or s.value
        if not spec.global then new=math.floor(new+0.5) end
        check(new>=spec[1] and new<=spec[2],spec[3].." 允许范围 "..spec[1].." ~ "..spec[2])
        changes[#changes+1]={p=p,stat=s.stat,old=old,new=new}
    end
    if s.stat=="gravity" then
        local c=changes[1]
        spec[5](c.p,c.new)
        job.verify=function()
            local value=spec[4]()
            check(close(value,c.new),"重力回读不一致，读到 "..value)
            if not close(c.old,value) then job.changes[#job.changes+1]=c end
            return ("重力  %g → %g"):format(c.old,value)
        end
        return
    end
    for _,c in ipairs(changes) do
        spec[5](c.p,c.new)
        local actual=spec[4](c.p)
        if not close(actual,c.old) then
            job.changes[#job.changes+1]={p=c.p,stat=s.stat,old=c.old,new=actual}
        end
        check(close(actual,c.new),spec[3].." 回读不一致，读到 "..actual)
    end
    local first=changes[1]
    if s.stat=="flight" then
        return ("飞行%s · %d 人"):format(s.value==1 and "已开启 · WASD 移动，空格升，Ctrl 降，Shift 加速" or "已关闭",#changes)
    end
    return spec[3]..(#changes==1 and ("  %g → %g"):format(first.old,first.new)
        or ("  已核验 %d 名玩家"):format(#changes))
end

local function undoEntry(entry,stat,job)
    local ok, failed, detail=0,0,""
    for i=#entry,1,-1 do
        local c=entry[i]
        if not stat or c.stat==stat then
            if c.stat=="gravity" and close(stats.gravity[4](),c.new) then
                stats.gravity[5](nil,c.old)
                job.verify=function()
                    check(close(stats.gravity[4](),c.old),"撤销重力未通过回读")
                    table.remove(entry,i)
                    if #entry>0 and not stat then
                        local n,f=undoEntry(entry,stat,job)
                        ok,failed=ok+n,failed+f
                        if job.verify then return end
                    end
                    check(failed==0,"重力已恢复，部分其他操作冲突")
                    return "已撤销 · 重力 → "..c.old
                end
                return ok,failed
            end
            local success = pcall(function()
                if c.model then
                    check(IsValid(c.p) and c.p:GetModel()==c.new,"模型已改变")
                    c.p:SetModel(c.old)
                    check(c.p:GetModel()==c.old,"恢复模型失败")
                elseif c.stat then
                    local spec=stats[c.stat]
                    check(spec.global or IsValid(c.p),"目标失效")
                    check(close(spec[4](c.p),c.new),"已被其他操作改写")
                    spec[5](c.p,c.old)
                    check(close(spec[4](c.p),c.old),"恢复失败")
                    detail=spec[3].." → "..c.old
                elseif IsValid(c.entity) then
                    c.entity:Remove()
                    check(not IsValid(c.entity) or c.entity:IsMarkedForDeletion(),"实体删除失败")
                end
            end)
            if success then table.remove(entry,i) ok=ok+1 else failed=failed+1 end
        end
    end
    return ok,failed,detail
end

function H.remember(job)
    if #job.changes==0 then return end
    local stack=job.state.stack
    local entry,owner=job.changes,job.p
    stack[#stack+1]=entry
    if #stack>30 then table.remove(stack,1) end
    if undo and undo.AddFunction then
        undo.Create("Hacker "..job.id)
        undo.SetPlayer(job.p)
        undo.AddFunction(function()
            if not H.allowed(owner) or #entry==0 then return end
            H.nativeUndo(owner,entry)
        end)
        undo.Finish()
    end
end

local function restore(job,stat)
    local stack=job.state.stack
    for i=#stack,1,-1 do
        local ok,failed,detail=undoEntry(stack[i],stat,job)
        if job.verify then return end
        if #stack[i]==0 then table.remove(stack,i) end
        check(failed==0,"已恢复 "..ok.." 项，另有 "..failed.." 项冲突或失效，未强制覆盖")
        if ok>0 then return "已撤销 "..ok.." 项  "..detail end
    end
    error("没有对应的可撤销操作",0)
end

local active = setmetatable({},{__mode="k"})
local function spawn(job,s)
    local p=job.p
    check(p:Alive(),"请先复活")
    local count, owned = 0,0
    for e,owner in pairs(active) do
        if IsValid(e) then
            count=count+1
            if owner==p then owned=owned+1 end
        else active[e]=nil end
    end
    check(count<128 and owned<48,"已到在场实体上限，请撤销部分操作")
    local def=s.def
    local group=def.npc and "npcs" or "props"
    check(not p.CheckLimit or p:CheckLimit(group),"已达 Sandbox 数量限制")
    if def.model then check(util.IsValidModel(def.model),"模型不可用") end
    local pos
    for attempt=1,10 do
        local yaw = p:EyeAngles().y + ((s.made or 0)+attempt-1)*47
        local center=p:GetPos()+Angle(0,yaw,0):Forward()*(160+attempt*28)
        local tr=util.TraceLine({start=center+Vector(0,0,80),endpos=center-Vector(0,0,220),mask=MASK_SOLID_BRUSHONLY})
        local floor=tr.HitPos+Vector(0,0,3)
        if tr.Hit and not tr.HitSky and util.IsInWorld(floor) and not util.TraceHull({
            start=floor,endpos=floor,mins=Vector(-28,-28,0),maxs=Vector(28,28,85),mask=MASK_SOLID
        }).Hit then pos=floor break end
    end
    check(pos,"附近没有安全的空位")
    for _,target in ipairs(s.players or {}) do check(IsValid(target),"关系目标已离线") end
    local e=ents.Create(def.npc or "prop_physics")
    check(IsValid(e),"无法创建实体")
    job.changes[#job.changes+1]={entity=e}
    if def.model then e:SetModel(def.model) pos=pos+Vector(0,0,35) end
    if def.costume then
        e:SetKeyValue("citizentype","4")
        e:SetModel(def.costume)
    end
    e:SetPos(pos)
    e:SetCreator(p)
    e:Spawn()
    e:Activate()
    check(IsValid(e) and not e:IsMarkedForDeletion(),"实体生成失败")
    if def.costume then
        local compatible=(e:GetModel() or ""):lower()==def.costume:lower() and e:IsNPC()
            and e:SelectWeightedSequence(ACT_IDLE)>=0 and e:SelectWeightedSequence(ACT_WALK)>=0
        if not compatible then
            e:Remove()
            table.remove(job.changes)
            error("模型无法作为可行走 NPC，已移除。若注册为玩家模型可尝试 /wear "..s.kind,0)
        end
    end
    active[e]=p
    if p.AddCount then p:AddCount(group,e) end
    if p.AddCleanup then p:AddCleanup(group,e) end
    for _,target in ipairs(s.players or {}) do
        local relation=s.attitude=="friendly" and D_LI or D_HT
        e:AddEntityRelationship(target,relation,99)
        check(e:Disposition(target)==relation,"NPC 已生成，阵营关系未通过核验")
    end
    s.made=(s.made or 0)+1
    return s.made==s.count*s.waves
end

function H.execute(job,s)
    if s.op=="characters" then return H.listCharacters(s.query or "") end
    if s.op=="wear" then
        local p=job.p
        check(p:Alive(),"请先复活")
        local old=p:GetModel()
        p:SetModel(s.model)
        local actual=p:GetModel()
        if old~=actual then job.changes[#job.changes+1]={model=true,p=p,old=old,new=actual} end
        check(actual:lower()==s.model:lower(),"玩家模型未通过核验")
        return "已换装 · "..s.label
    end
    if s.op=="set" then return change(job,s) end
    if s.op=="inspect" then return inspect(job,s.query) end
    if s.op=="undo" then
        if job.entry then
            local ok,failed=undoEntry(job.entry,nil,job)
            if job.verify then return end
            check(failed==0,"原生撤销存在冲突")
            return "原生撤销 · 恢复 "..ok.." 项"
        end
        return restore(job,s.stat)
    end
    if s.op=="spawn" or s.op=="character" then
        local done=spawn(job,s)
        if done then return (s.label or s.kind).." · 已生成 "..s.made.." 个" end
        job.nextAt=SysTime()+(s.made%s.count==0 and s.interval or 0.08)
        H.progress(job,s.kind.."  "..s.made.."/"..(s.count*s.waves),s.made,s.count*s.waves)
    end
end
end
