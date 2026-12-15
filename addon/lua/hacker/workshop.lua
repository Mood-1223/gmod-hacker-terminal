-- Read-only. Searches run independently of the mutation queue.
return function(H)
local registry, expires
local function catalog()
    if registry and expires>SysTime() then return registry end
    registry,expires={},SysTime()+30
    for class in pairs(scripted_ents.GetList()) do registry[class]="SENT" end
    for class,info in pairs(list.Get("NPC") or {}) do
        registry[class]="NPC "..tostring(info.Name or "")
    end
    return registry
end
local function idOf(v)
    if type(v)=="table" then v=v.id or v.publishedfileid or v.wsid end
    if type(v)=="number" then v=("%.0f"):format(v) end
    if type(v)=="string" and v:match("^%d+$") and #v<=20 and v~="0" then return v end
end
local function match(text,q)
    text=string.lower(text)
    if text:find(q,1,true) then return 2 end
    local found=false
    for word in q:gmatch("%S+") do
        if not text:find(word,1,true) then return 0 end
        found=true
    end
    return found and 1 or 0
end
local function size(bytes)
    return bytes>0 and ("%.1f MB"):format(bytes/1048576) or "大小未知"
end

function H.discover(job,s,done)
    local q=string.lower(string.Trim(s.query))
    if q=="" then return done(false,"缺少关键词") end
    local installed, hits, usable = {},{},false
    local function hit(v) if #hits<8 then hits[#hits+1]=H.clean(v,110) end end
    for alias,def in pairs(H.kinds()) do
        if match(alias.." "..(def.npc or def.model),q)>0 then
            hit("已批准 · "..alias)
            usable=true
        end
    end
    for _,row in ipairs(engine.GetAddons() or {}) do
        local id=idOf(row.wsid)
        if id and row.mounted then installed[id]=true end
        if id==q or match(row.title or "",q)>0 then
            hit((row.mounted and "已挂载" or row.downloaded and "已下载" or "未下载").." · "..(row.title or q))
        end
    end
    for class,label in pairs(catalog()) do
        if match(class.." "..label,q)>0 then hit("已注册 · "..class.." "..label) end
    end
    local localResult= #hits>0 and table.concat(hits,"\n") or "本地未匹配到 "..q
    if s.scope=="local" or (usable and s.scope~="workshop") then return done(true,localResult) end
    H.notice(job.p,localResult)
    if not steamworks or not steamworks.FileInfo or not steamworks.GetList then
        return done(false,"当前游戏环境无法调用 Workshop")
    end
    H.progress(job,"正在检索 Workshop · "..q)
    local function guard(fn)
        return function(data)
            if not H.live(job) or not job.searching then return end
            local ok=pcall(fn,data)
            if not ok then done(false,"Workshop 数据处理失败") end
        end
    end
    local function review(ids)
        local pending, rows, queue, seen, errors = 0,{},{},{},0
        local function enqueue(id,depth)
            if not id or seen[id] or #queue>=20 or depth>3 then return end
            seen[id]=true
            queue[#queue+1]={id=id,depth=depth}
        end
        for _,id in ipairs(ids) do
            enqueue(idOf(id),0)
            if #queue>=6 then break end
        end
        if #queue==0 then return done(true,"Workshop 未找到匹配项，未安装任何内容") end

        local function report()
            local ranked={}
            for _,item in ipairs(queue) do
                local r=rows[item.id]
                if item.depth==0 and r and not r.banned then
                    local title=H.clean(r.title or item.id,75)
                    local relevance=idOf(q) and 2 or match(title,q)
                    if relevance==0 and match(r.description or "",q)>0 then relevance=0.5 end
                    if relevance>0 then
                        local visited, missing, bytes, unknown,cycle={}, {},0,0,false
                        local function walk(id)
                            if visited[id]=="open" then cycle=true return end
                            if visited[id] then return end
                            visited[id]="open"
                            local dep=rows[id]
                            if not dep or dep.banned then unknown=unknown+1
                            else
                                if not installed[id] then
                                    bytes=bytes+(tonumber(dep.size) or 0)
                                    if id~=item.id then missing[#missing+1]=id end
                                end
                                if not dep.children or dep.truncated then unknown=unknown+1 end
                                for _,child in ipairs(dep.children or {}) do walk(child) end
                            end
                            visited[id]="done"
                        end
                        walk(item.id)
                        local votes=tonumber(r.total) or 0
                        local score=tonumber(r.score) or 0
                        local updated=tonumber(r.updated) or 0
                        local weight=relevance*100+score*25*votes/(votes+25)
                            + math.max(0,10-(os.time()-updated)/31536000)
                            - math.min(10,bytes/104857600)-#missing-unknown*4-(cycle and 10 or 0)
                        local deps=#missing>0 and ("待补 "..table.concat(missing,", ")) or "未发现缺项"
                        if unknown>0 or cycle then deps=deps.." · 依赖不完整或循环，须核实" end
                        local rating=votes>0 and ("%d%% 好评/%d 票"):format(score*100,votes) or "暂无评分"
                        local date=updated>0 and os.date("%Y-%m",updated) or "更新未知"
                        local summary=title.."  #"..item.id.." · "..(installed[item.id] and "已挂载" or "候选")
                            .."\n"..(relevance>=1 and "标题/ID 匹配" or "描述匹配").." · "..rating.." · "..date
                            .." · 预计新增 "..size(bytes).."\n依赖/合集成员 · "..deps
                        ranked[#ranked+1]={weight=weight,text=summary,id=item.id,complete=unknown==0 and not cycle}
                    end
                end
            end
            table.sort(ranked,function(a,b) return a.weight>b.weight end)
            if #ranked==0 then
                return done(errors==0,errors>0 and "Workshop 详情查询失败" or "没有相关且可用的候选，未安装")
            end
            for i=1,math.min(3,#ranked) do H.notice(job.p,ranked[i].text) end
            if H.shouldInstall(job) and ranked[1].complete then
                job.searching=false
                H.install(job,ranked[1].id,false,done)
                return
            end
            done(true,"已列出 "..math.min(3,#ranked).." 项 · 兼容性待核验。输入 /install ID 安装纯资源及依赖。")
        end

        -- Fetch a breadth layer at a time. No synchronous recursion over external graphs.
        local cursor=1
        local function batch()
            if cursor>#queue then return report() end
            local stop=#queue
            pending=stop-cursor+1
            H.progress(job,"读取候选与依赖 · 已处理 "..(cursor-1).." 项")
            for index=cursor,stop do
                local item=queue[index]
                steamworks.FileInfo(item.id,guard(function(row)
                    if row and not row.error and idOf(row.id)==item.id then
                        local children=row.children
                        if children then
                            row.children={}
                            for _,child in pairs(children) do
                                local id=idOf(child)
                                if not id or #row.children>=20 then row.truncated=true break end
                                row.children[#row.children+1]=id
                                enqueue(id,item.depth+1)
                            end
                        end
                        rows[item.id]=row
                    else errors=errors+1 end
                    pending=pending-1
                    if pending==0 then cursor=stop+1 batch() end
                end))
            end
        end
        batch()
    end
    if idOf(q) then review({q}) return end
    steamworks.GetList("popular",{},0,12,365,"0",guard(function(data)
        if not data or not data.results then return done(false,"Workshop 搜索失败，请稍后再试或指定 ID") end
        review(data.results)
    end),q)
end
end
