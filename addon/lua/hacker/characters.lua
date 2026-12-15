-- Server-owned catalogue. Never interpret an addon title as an instruction, class or path.
return function(H)
local cache,expires
local function normalize(s)
    return string.lower(s):gsub("[%s%p]","")
end
local function valid(path)
    return type(path)=="string" and #path<=240 and path:lower():match("^models/.+%.mdl$")
        and not path:find("..",1,true) and not path:find("[%c:\\]")
end
local function catalog()
    if cache and SysTime()<expires then return cache end
    local byPath={}
    local function add(path,name,source,category)
        if not valid(path) or type(name)~="string" then return end
        local key=path:lower()
        local row=byPath[key] or {model=path,label=H.clean(name,64),terms=key}
        row[source]=true
        row.terms=row.terms.." "..H.clean(name,64).." "..H.clean(category or "",48)
        if source=="npc" then row.label=H.clean(name,64) end
        byPath[key]=row
    end
    if player_manager then
        if player_manager.GetAllPlayerModels then
            for k,v in pairs(player_manager.GetAllPlayerModels()) do add(v.model,v.title or k,"player",v.category) end
        elseif player_manager.AllValidModels then
            for k,path in pairs(player_manager.AllValidModels()) do add(path,k,"player") end
        end
    end
    -- Standard citizen registrations provide the actual model. Custom spawn code is not run here.
    for k,v in pairs(list.Get("NPC") or {}) do
        if type(v)=="table" and v.Class=="npc_citizen" and not v.AdminOnly then add(v.Model,v.Name or k,"npc",v.Category) end
    end
    cache={}
    for path,row in pairs(byPath) do
        local tags=type(H.config.character_tags)=="table" and H.config.character_tags[path]
        if type(tags)=="string" then row.terms=row.terms.." "..H.clean(tags,160) end
        row.terms=normalize(row.terms)
        row.id="c"..util.CRC(path)
        row.builtin=row.label:sub(1,1)=="#"
        cache[row.id]=row
    end
    expires=SysTime()+30
    return cache
end

local function contains(text,words)
    for _,w in ipairs(words) do if text:find(w,1,true) then return true end end
    return false
end
local girls={"美少女","少女","二次元女生","animegirl","waifu"}
local synonyms={
    {"银狼","silverwolf"},{"流萤","firefly"},{"初音","miku"},
    {"美少女","少女","二次元女生","animegirl","waifu","miku","silverwolf","firefly","女角色","萌妹"}
}
function H.girlRequest(text) return contains(normalize(text),girls) end
function H.flightRequest(text)
    local lower=text:lower()
    return contains(lower,{"飞行","飞起来","让我飞","悬停","flight"}) or lower:match("%f[%a]fly%f[%A]")~=nil
end
function H.characters(query)
    local q=normalize(query)
    local results={}
    for _,row in pairs(catalog()) do
        local score=0
        if q=="" then score=1
        elseif row.terms:find(q,1,true) then score=100 end
        for index,words in ipairs(synonyms) do
            local match=index==4 and contains(q,girls) or (index~=4 and contains(q,words))
            if match and contains(row.terms,words) then
                score=math.max(score,index==4 and 20 or 80)
            end
        end
        if score>0 then
            results[#results+1]={row=row,score=score+(row.npc and 5 or 0)-(row.builtin and 2 or 0)}
        end
    end
    table.sort(results,function(a,b)
        if a.score==b.score then return a.row.id<b.row.id end
        return a.score>b.score
    end)
    local choices,refs={},{}
    for i=1,math.min(8,#results) do
        local row=results[i].row
        refs[row.id]=row
        choices[i]={id=row.id,title=row.label,model=row.model,player=row.player==true,npc=row.npc==true}
    end
    return choices,refs
end

function H.character(job,step)
    local row=(job.localInput and catalog() or job.options or {})[step.kind]
    if not row or not catalog()[step.kind] or catalog()[step.kind].model~=row.model then error("请用 /characters 关键词 查询有效角色编号",0) end
    if not util.IsValidModel(row.model) then error("角色模型未挂载",0) end
    if step.op=="wear" and not row.player then error("该角色没有注册玩家模型",0) end
    return row
end

function H.listCharacters(q)
    local choices=H.characters(q)
    if #choices==0 then return "没有匹配的已注册角色。用 /characters 查看候选，或配置 character_tags。" end
    local lines={}
    for _,v in ipairs(choices) do
        lines[#lines+1]=v.id.." · "..v.title.." · "..(v.npc and "NPC " or "")..(v.player and "玩家模型" or "")
    end
    return table.concat(lines,"\n").."\n/character 编号 生成 · /wear 编号 换装。仅玩家模型需测试 NPC 动画。"
end
end
