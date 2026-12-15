-- Only the local owner gets the credential form. The server checks again.
local modal,fields,notice,remember,save
local function owner()
    return game.SinglePlayer() or (IsValid(LocalPlayer()) and LocalPlayer():IsListenServerHost())
end
local function send(kind,value)
    if not owner() then return end
    net.Start("hacker_control")
    net.WriteString(kind)
    if value then net.WriteString(util.TableToJSON(value)) end
    net.SendToServer()
end

net.Receive("hacker_control",function()
    if not owner() or not IsValid(modal) then return end
    local data=util.JSONToTable(net.ReadString(),false,true)
    if not data then notice:SetText("读取配置失败") return end
    save:SetEnabled(true)
    if data.error then notice:SetText(data.error) return end
    for key,input in pairs(fields) do input:SetText(data[key] or "") end
    remember:SetChecked(data.remember==true)
    if data.saved then
        notice:SetText((data.remember and "已保存到本机" or "仅在当前地图生效").." · /check 测试模型")
    elseif data.has_key then
        notice:SetText("密钥已设置，留空可保留。更换地址请重新输入。")
    else
        notice:SetText("向所选服务发送指令和游戏摘要，调用可能计费。")
    end
end)

hook.Add("HackerSettings","hacker_api_tab",function(parent)
    if not owner() then return end
    if IsValid(modal) then modal:MakePopup() return end
    local w,h=math.min(550,ScrW()-28),math.min(495,parent:GetTall()-16)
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
        draw.SimpleText("API   //   云端模型 · Chat Completions","HK.Body",22,15,green)
    end
    fields={}
    local stride=(h-175)/4
    for i,pair in ipairs({{"base_url","HTTPS 根地址 · 请核对服务商域名"},{"model","默认模型 ID"},
        {"strong_model","复杂任务模型 ID · 可选"},{"api_key","API Key · 仅在可信的本机环境输入"}}) do
        local y=46+(i-1)*stride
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
    remember=modal:Add("DCheckBoxLabel")
    remember:SetPos(23,h-126)
    remember:SetText("记住密钥（本机明文，其他插件可能读取）")
    remember:SetFont("HK.Small")
    remember:SizeToContents()
    notice=modal:Add("DLabel")
    notice:SetPos(23,h-99)
    notice:SetSize(w-46,38)
    notice:SetWrap(true)
    notice:SetFont("HK.Small")
    notice:SetText("正在读取本机配置…")
    save=modal:Add("DButton")
    save:SetText("应用设置")
    save:SetFont("HK.Body")
    save:SetPos(23,h-52)
    save:SetSize(w-46,34)
    save:SetEnabled(false)
    save.DoClick=function()
        local values={remember=remember:GetChecked()}
        for k,input in pairs(fields) do
            values[k]=string.Trim(input:GetText())
            if #values[k]>1024 then notice:SetText("字段过长") return end
        end
        save:SetEnabled(false)
        notice:SetText("等待本机确认…")
        send("save",values)
        fields.api_key:SetText("")
    end
    send("get")
end)
