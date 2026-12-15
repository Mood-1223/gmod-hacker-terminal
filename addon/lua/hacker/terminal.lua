local ink=Color(8,15,20,248)
local slate=Color(17,31,38)
local mint,cyan,yellow=Color(83,255,176),Color(88,219,246),Color(255,220,83)
local dim,white,red=Color(141,168,176),Color(225,240,237),Color(255,113,119)
local font=system.IsWindows() and "Microsoft YaHei" or "Noto Sans CJK SC"
surface.CreateFont("HK.Body",{font=font,size=18,weight=500,extended=true})
surface.CreateFont("HK.Small",{font=font,size=15,weight=550,extended=true})
surface.CreateFont("HK.Name",{font="Roboto",size=28,weight=1000,italic=true})
surface.CreateFont("HK.Mono",{font="Consolas",size=15,weight=700})
local frame,scroll,entry
local rows,history={},{}
local busy,phase,n,total=false,"待命",0,0
local codes={log={"SYS",cyan},you={"YOU",mint},done={"END",mint},cancel={"BRK",yellow},
    error={"ERR",red},ask={"ASK",yellow}}
local commands={"/status","/players","/nearby","/spawn zombie 3 2","/gravity 80","/time 0.5",
    "/speed 500 @me","/jump 350 @me","/health 100 @me","/armor 100 @me",
    "/fly on","/fly off","/characters ","/character ","/wear ",
    "/check","/find ","/local ","/undo","/cancel","/clear"}

local function rect(x,y,w,h,color)
    surface.SetDrawColor(color)
    surface.DrawRect(x,y,w,h)
end
local function label(str,fontName,x,y,color,right)
    draw.SimpleText(str,fontName,x,y,color,right and TEXT_ALIGN_RIGHT or TEXT_ALIGN_LEFT,TEXT_ALIGN_CENTER)
end

local function render(row)
    local style=codes[row[1]] or codes.log
    local panel=scroll:Add("DPanel")
    row.panel=panel
    panel:Dock(TOP)
    panel:DockMargin(0,0,8,6)
    panel:DockPadding(72,10,10,10)
    panel.Paint=function(_,w,h)
        rect(0,0,w,h,row[1]=="you" and Color(21,49,43) or slate)
        rect(0,0,2,h,style[2])
        label(style[1],"HK.Mono",15,21,style[2])
    end
    local body=panel:Add("DLabel")
    body:Dock(TOP)
    body:SetFont("HK.Body")
    body:SetTextColor(row[1]=="error" and red or white)
    body:SetWrap(true)
    body:SetAutoStretchVertical(true)
    body:SetText(row[2])
    panel.Think=function(self)
        local height=math.max(43,body:GetTall()+20)
        if self:GetTall()~=height then self:SetTall(height) end
    end
    timer.Simple(0.08,function()
        if IsValid(scroll) and IsValid(panel) then scroll:GetVBar():SetScroll(1000000) end
    end)
end

local function log(kind,value)
    if #rows>=100 then
        local old=table.remove(rows,1)
        if IsValid(old.panel) then old.panel:Remove() end
    end
    local row={kind,value}
    rows[#rows+1]=row
    if IsValid(scroll) then render(row) end
end

net.Receive("hacker_result",function()
    local event,text=net.ReadString(),net.ReadString()
    n,total=net.ReadUInt(16),net.ReadUInt(16)
    if event=="progress" then busy,phase=true,text return end
    if event~="log" then busy,phase=false,"待命" end
    log(event,text)
end)

local function send(value)
    value=string.Trim(value)
    if #value==0 then return end
    if busy and value~="/cancel" then log("error","请等待或取消当前任务") return end
    if #value>960 then log("error","输入超过 960 字节") return end
    if value=="/clear" then
        rows,history={},{}
        scroll:Clear()
    else
        history[#history+1]=value
        if #history>50 then table.remove(history,1) end
        log("you",value)
    end
    busy,phase,n,total=true,"等待服务端",0,0
    net.Start("hacker_request")
    net.WriteString(value)
    net.SendToServer()
    entry:SetText("")
    entry:RequestFocus()
end

local function button(text,x,y,width,color,fn,filled)
    local b=frame:Add("DButton")
    b:SetPos(x,y)
    b:SetSize(width,36)
    b:SetText("")
    b.Paint=function(self,w,h)
        local on=self:IsHovered() or filled
        rect(0,0,w,h,on and color or slate)
        if not on then rect(0,h-2,w,2,color) end
        label(text,"HK.Small",12,h/2,on and ink or color)
    end
    b.DoClick=fn
    return b
end

local function options(input)
    local list={}
    local head,part=input:match("^(.-)@([^%s@]*)$")
    if head then
        local function add(name,target)
            if string.find(name:lower(),part:lower(),1,true) then
                list[#list+1]={head.."@"..target.." ",name}
            end
        end
        add("me","me") add("all","all")
        for _,p in ipairs(player.GetAll()) do
            local id="#"..p:UserID()
            add(p:Nick().." "..id,id)
        end
    elseif input:sub(1,1)=="/" then
        for _,c in ipairs(commands) do
            if c:sub(1,#input)==input then list[#list+1]={c,c} end
        end
    end
    return list
end
local function toggle()
    if IsValid(frame) then frame:Close() return end
    if util.NetworkStringToID("hacker_request")==0 then return end
    local w,h=math.min(ScrW()-32,800),math.min(ScrH()-40,660)
    frame=vgui.Create("DFrame")
    frame:SetSize(w,h)
    frame:Center()
    frame:SetTitle("")
    frame:ShowCloseButton(false)
    frame:SetDraggable(false)
    frame:SetDeleteOnClose(true)
    frame:MakePopup()
    frame.Paint=function(_,width,height)
        local t=RealTime()
        rect(0,0,width,height,ink)
        rect(0,0,width,3,mint)
        for i=1,3 do
            local x=15+i*8
            for j=0,19 do rect(x-j*0.36,22+j,5,1,mint) end
        end
        if t%6<0.1 then label("HACKER","HK.Name",57,30,cyan) end
        label("HACKER","HK.Name",54,32,white)
        label("WORLD   /   TERMINAL","HK.Mono",175,34,mint)
        for i=1,20 do
            local k=(math.floor(t*10)+i*17)%31
            rect(width-360+i*6,27,3,4+k%12,Color(88,219,246,35+k*5))
        end

        rect(20,62,width-40,1,slate)
        rect(20,63+(t*55)%(height-235),width-40,1,Color(83,255,176,28))
        rect(20,height-148,width-40,3,slate)
        if busy and total>0 then
            rect(20,height-148,(width-40)*n/total,3,mint)
        elseif busy then
            rect(20+(width-120)*((t*0.65)%1),height-148,80,3,yellow)
        end
        rect(21,height-128,7,7,busy and yellow or mint)
        label(utf8.sub(phase,1,30)..(busy and total>0 and ("   %d / %d"):format(n,total) or ""),
            "HK.Small",36,height-125,busy and yellow or mint)
        rect(20,height-70,width-40,50,slate)
        label(">","HK.Name",32,height-47,mint)
    end
    button("F8  ×",w-75,14,55,dim,toggle)
    if game.SinglePlayer() or (IsValid(LocalPlayer()) and LocalPlayer():IsListenServerHost()) then
        button("API",w-146,14,60,cyan,function() hook.Run("HackerSettings",frame) end)
    end
    button("状态",w-214,14,60,mint,function() send("/status") end)
    button("撤销",w-162,h-142,66,cyan,function() send("/undo") end)
    button("取消",w-86,h-142,66,yellow,function() send("/cancel") end)
    button("发送  ↵",w-106,h-63,79,mint,function() send(entry:GetValue()) end,true)
    scroll=frame:Add("DScrollPanel")
    scroll:SetPos(20,78)
    scroll:SetSize(w-40,h-238)
    local bar=scroll:GetVBar()
    bar:SetWide(5)
    bar:SetHideButtons(true)
    bar.Paint=function() end
    bar.btnGrip.Paint=function(_,bw,bh) rect(0,0,bw,bh,cyan) end
    if #rows==0 then
        log("log","HACK THE WORLD. REWRITE THE RULES.\n输入「让我飞起来」体验飞行，/fly off 关闭。用 /characters 查看角色。")
        log("log","单机和房主可点 API 设置模型。云端会收到请求、近期对话和游戏摘要。/check 可测试连接，/find 可搜索创意工坊。")
    else for _,row in ipairs(rows) do render(row) end end

    entry=frame:Add("DTextEntry")
    entry:SetPos(53,h-64)
    entry:SetSize(w-169,38)
    entry:SetFont("HK.Body")
    entry:SetDrawLanguageID(false)
    entry:SetTabbingDisabled(true)
    entry:SetTextColor(white)
    entry:SetCursorColor(mint)
    entry:SetDrawBackground(false)
    entry:SetPlaceholderText("输入愿望 …")
    entry:SetUpdateOnType(true)
    local pos=#history+1
    local choices,index={},1
    local hint=frame:Add("DButton")
    hint:SetPos(20,h-106)
    hint:SetSize(w-40,30)
    hint:SetText("")
    hint.Paint=function(_,bw,bh)
        local current=choices[index]
        label(current and ("TAB  ↹   "..current[2].."     ↑ ↓    "..index.." / "..#choices)
            or "@ 玩家     / 命令     ↑ ↓ 历史     F8 关闭","HK.Small",0,bh/2,current and cyan or dim)
    end
    local function fill(str)
        entry:SetText(str)
        entry:SetCaretPos(utf8.len(str))
        entry:RequestFocus()
        choices,index={},1
    end
    hint.DoClick=function() if choices[index] then fill(choices[index][1]) end end
    entry.OnChange=function(self) choices,index=options(self:GetValue()),1 end
    entry.OnEnter=function(self) send(self:GetValue()) pos=#history+1 end
    local base=entry.OnKeyCodeTyped
    entry.OnKeyCodeTyped=function(self,key)
        if key==KEY_TAB and #choices>0 then hint.DoClick() return end
        if key==KEY_UP or key==KEY_DOWN then
            local delta=key==KEY_UP and -1 or 1
            if #choices>0 then index=(index+delta-1)%#choices+1
            else
                pos=math.Clamp(pos+delta,1,#history+1)
                fill(history[pos] or "")
            end
            return
        end
        if base then return base(self,key) end
    end
    entry:RequestFocus()
end

local pressed=false
hook.Add("Think","hacker_f8",function()
    local down=input.IsKeyDown(KEY_F8)
    if down and not pressed and not gui.IsGameUIVisible() then toggle() end
    pressed=down
end)
concommand.Add("hacker_terminal",toggle)

-- The menu has a separate Lua state. Keep the stock pause menu and draw just a launcher.
local icon,mouseWasDown
hook.Add("DrawOverlay","hacker_pause_icon",function()
    if not gui.IsGameUIVisible() then mouseWasDown=nil return end
    local p=LocalPlayer()
    if not IsValid(p) or not p:GetNWBool("hacker_access",false)
        or util.NetworkStringToID("hacker_request")==0 then return end
    if not icon then icon=Material("hacker/glove.png","noclamp") end
    local w=math.Clamp(math.floor(ScrH()/12),54,90)
    local x,y=ScrW()-w-36,math.floor((ScrH()-w)/2)
    local mx,my=input.GetCursorPos()
    local over=mx>=x and mx<x+w and my>=y and my<y+w+22
    local down=input.IsMouseDown(MOUSE_LEFT)
    local clicked=over and down and mouseWasDown==false
    mouseWasDown=down
    local color=over and yellow or mint
    rect(x-3,y-3,w+6,w+28,color)
    rect(x-1,y-1,w+2,w+24,ink)
    if not icon:IsError() then
        surface.SetDrawColor(255,255,255,over and 255 or 218)
        surface.SetMaterial(icon)
        surface.DrawTexturedRect(x,y,w,w)
    else
        draw.SimpleText(">_","HK.Name",x+w/2,y+w/2,color,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    end
    draw.SimpleText("F8","HK.Mono",x+w/2,y+w+12,color,TEXT_ALIGN_CENTER,TEXT_ALIGN_CENTER)
    if clicked then
        gui.HideGameUI()
        timer.Simple(0,function()
            if not gui.IsGameUIVisible() and not IsValid(frame) then toggle() end
        end)
    end
end)

hook.Add("OnPauseMenuShow","hacker_dismiss",function()
    if IsValid(frame) then frame:Close() return false end
end)
