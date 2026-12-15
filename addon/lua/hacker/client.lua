-- Never accept download, mount or credential requests from multiplayer servers.
if not game.SinglePlayer() then return end
local mount=include("hacker/mount.lua")
local loaded={}
local modal,fields,notice

local function send(kind,value)
    net.Start("hacker_control")
    net.WriteString(kind)
    net.WriteString(util.TableToJSON(value))
    net.SendToServer()
end

net.Receive("hacker_control",function()
    if not game.SinglePlayer() then return end
    local kind=net.ReadString()
    local data=util.JSONToTable(net.ReadString())
    if not data then return end
    if kind=="api" and IsValid(modal) then
        if data.error then notice:SetText(data.error) return end
        local cfg=data.settings
        for key,entry in pairs(fields) do entry:SetText(cfg[key] or "") end
        notice:SetText(data.saved and "已保存，后续请求立即使用新配置" or
            (cfg.has_key and "已有密钥，留空可保留。切换地址需重新填写。" or "请填写接口、模型名和密钥"))
    elseif kind=="download" and type(data.key)=="string" and data.key:match("^%d+$") then
        local function report(path) send("result",{serial=data.serial,path=path}) end
        if not steamworks.DownloadUGC or steamworks.IsSubscribed(data.key) then report() return end
        steamworks.DownloadUGC(data.key,function(path)
            if game.SinglePlayer() then report(path) end
        end)
    elseif kind=="mount" then
        local ok=mount(data,loaded)
        send("result",{serial=data.serial,ok=ok})
    end
end)

hook.Add("HackerSettings","hacker_api_tab",function(parent)
    if IsValid(modal) then modal:MakePopup() return end
    local w,h=math.min(550,ScrW()-28),math.min(445,ScrH()-20)
    modal=vgui.Create("DFrame",parent)
    modal:SetSize(w,h)
    modal:Center()
    modal:SetTitle("")
    modal:SetDraggable(false)
    modal:SetDeleteOnClose(true)
    modal:MakePopup()
    local green,cyan=Color(83,255,176),Color(88,219,246)
    modal.Paint=function(_,width,height)
        surface.SetDrawColor(10,23,28,255)
        surface.DrawRect(0,0,width,height)
        surface.SetDrawColor(green)
        surface.DrawRect(0,0,width,3)
        draw.SimpleText("API   //   模型设置","HK.Body",22,15,green)
    end
    fields={}
    local stride=(h-142)/4
    for i,pair in ipairs({{"base_url","API 根地址 · 不包含 /chat/completions"},{"model","默认模型"},
        {"strong_model","复杂任务模型 · 可选"},{"api_key","API Key · 单机本地保存"}}) do
        local y=49+(i-1)*stride
        local title=modal:Add("DLabel")
        title:SetFont("HK.Small")
        title:SetTextColor(cyan)
        title:SetPos(23,y)
        title:SetSize(w-46,21)
        title:SetText(pair[2])
        local input=modal:Add("DTextEntry")
        fields[pair[1]]=input
        input:SetPos(23,y+23)
        input:SetSize(w-46,math.min(35,stride-25))
        input:SetFont("HK.Body")
        input:SetHistoryEnabled(false)
        if pair[1]=="api_key" then
            input.Paint=function(self,width,height)
                surface.SetDrawColor(29,46,52,255)
                surface.DrawRect(0,0,width,height)
                draw.SimpleText(string.rep("*",math.min(48,#self:GetText())),"HK.Mono",8,9,green)
            end
        end
    end
    notice=modal:Add("DLabel")
    notice:SetPos(23,h-93)
    notice:SetSize(w-46,37)
    notice:SetWrap(true)
    notice:SetFont("HK.Small")
    notice:SetText("正在读取桥接配置…")
    local save=modal:Add("DButton")
    save:SetText("保存到本机")
    save:SetFont("HK.Body")
    save:SetPos(23,h-50)
    save:SetSize(w-46,34)
    save.DoClick=function()
        local values={}
        for k,entry in pairs(fields) do
            values[k]=string.Trim(entry:GetText())
            if #values[k]>1024 then notice:SetText("字段过长") return end
        end
        send("save",values)
        fields.api_key:SetText("")
        notice:SetText("等待桥接确认…")
    end
    send("get",{})
end)
