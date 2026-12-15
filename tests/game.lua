-- Minimal deterministic substitutes at the GMod boundary. No socket, Steam or filesystem access.
now=20
function SysTime() return now end
string.Trim=function(s) return s:match("^%s*(.-)%s*$") end
utf8={sub=string.sub,force=tostring}
table.Copy=function(t) local res={} for k,v in pairs(t) do res[k]=v end return res end
function ServerLog() end
function IsValid(e) return type(e)=="table" and e.valid==true end
local vec={}
vec.__add=function(a,b) return a end
vec.__sub=vec.__add
vec.__mul=vec.__add
function Vector() return setmetatable({},vec) end
function Angle() return {Forward=Vector} end

local function makePlayer(id,name)
    local p={valid=true,name=name,id=id,speed=350,hp=100,armor=25,jump=180}
    function p:SteamID64() return "steam"..id end
    function p:IsListenServerHost() return self.host==true end
    function p:UserID() return self.id end
    function p:Nick() return self.name end
    function p:GetNWBool(k,default) return self[k] or default end
    function p:SetNWBool(k,v) self[k]=v end
    function p:InVehicle() return self.vehicle==true end
    function p:GetMoveType() return MOVETYPE_WALK end
    function p:GetModel() return self.model or "models/test.mdl" end
    function p:SetModel(m) self.model=m end
    function p:IsPlayer() return true end
    function p:Alive() return true end
    function p:GetRunSpeed() return self.speed end
    function p:SetRunSpeed(s) self.speed=s end
    function p:Health() return self.hp end
    function p:SetHealth(h) self.hp=h end
    function p:Armor() return self.armor end
    function p:SetArmor(h) self.armor=h end
    function p:GetJumpPower() return self.jump end
    function p:SetJumpPower(h) self.jump=h end
    function p:GetEyeTrace() return {} end
    function p:GetPos() return Vector() end
    function p:EyeAngles() return {y=1} end
    return p
end
a,b,c=makePlayer(1,"Lain"),makePlayer(2,"Alice"),makePlayer(3,"Alice")
player={GetAll=function() return {a,b,c} end}
single=true
gravity=800
timescale=1
function GetConVar(key)
    assert(key=="sv_gravity")
    return {GetFloat=function() return gravity end}
end
function RunConsoleCommand(k,v)
    assert(k=="sv_gravity" and tonumber(v))
    if not block then deferred=tonumber(v) end
end
game={SinglePlayer=function() return single end,GetMap=function() return "gm_flatgrass" end,
    SetTimeScale=function(v) timescale=v end, GetTimeScale=function() return timescale end,
    IsInWorld=function() return true end}
config={}
disks={}
file={Read=function(path) if path=="hacker_workshop/access.json" then return config end return disks[path] end,
    Write=function(path,data) disks[path]=data return true end,
    CreateDir=function() end,Exists=function(path) return disks[path]~=nil end,Delete=function(path) disks[path]=nil end}
resources={}
resource={AddWorkshop=function(id) table.insert(resources,id) end}
util={IsInWorld=function() return true end,AddNetworkString=function() end,
    JSONToTable=function(t) if type(t)=="table" then return t end return fromjson(t) end,
    TableToJSON=function(t) return tojson(t) end,
    IsValidModel=function() return true end,TraceLine=function() return {HitPos=Vector(),Hit=true} end,
    TraceHull=function() return {Hit=occupied} end}
hook={Add=function(event,name,fn) hook[event]=fn end}
events={}
net={handlers={},Receive=function(name,fn) net.handlers[name]=fn receive=fn end,ReadString=function() return input end,
    Start=function() event={} end,WriteString=function(v) table.insert(event,v) end,
    WriteUInt=function(v) table.insert(event,v) end,Send=function(p) table.insert(events,event) end}
undo={Create=function() end,SetPlayer=function() end,Finish=function() end,AddFunction=function(fn) native=fn end}
requests={}
function HTTP(req)
    requests[#requests+1]=req
    local body=fromjson(req.body)
    outgoing=fromjson(body.messages[2].content)
    outgoing.id=#requests
    return true
end
function control(p,op,values)
    local packet={op,tojson(values or {})}
    local previous=net.ReadString
    net.ReadString=function() return table.remove(packet,1) end
    local n=#events
    net.handlers.hacker_control(100,p)
    net.ReadString=previous
    if #events>n then return fromjson(event[1]) end
end
D_LI=3 D_HT=1
created={}
ents={FindInSphere=function() return {} end}
function ents.Create(class)
    local e={valid=true,class=class}
    e.Spawn=function() end e.Activate=e.Spawn e.SetPos=e.Spawn e.SetModel=e.Spawn e.SetCreator=e.Spawn
    function e:SetModel(m) self.model=m end
    function e:GetModel() return self.model end
    function e:SetKeyValue() end
    function e:IsNPC() return self.class=="npc_citizen" end
    function e:SelectWeightedSequence() return badanim and -1 or 1 end
    function e:IsMarkedForDeletion() return not self.valid end
    function e:Remove() self.valid=false end
    function e:AddEntityRelationship(t,r) self[t]=r end
    function e:Disposition(t) return self[t] end
    table.insert(created,e)
    return e
end
engine={GetAddons=function() return {{title="Birds",mounted=true,wsid="77"}} end}
scripted_ents={GetList=function() return {folder_dragon={}} end}
list={Get=function() return {} end,HasEntry=function(_,class) return class=="npc_example" end}
steamworks={GetList=function(_,_,_,_,_,_,fn,q) callback=fn keyword=q end,
    FileInfo=function(id,fn) fn(items[id]) end}
function tick(delta)
    if deferred then gravity=deferred deferred=nil end
    now=now+(delta or 0.1)
    hook.Think()
end
function request(text,p) input=text now=now+1 receive(#text*8+8,p or a) end
function respond(steps,id)
    local fn={name="submit_plan",arguments=tojson({steps=steps})}
    local message={tool_calls={{["function"]=fn}}}
    requests[id or #requests].success(200,tojson({choices={{message=message}}}))
end
function status() return events[#events][1] end
function result() return events[#events][2] end
function logs()
    local lines={}
    for _,row in ipairs(events) do lines[#lines+1]=row[2] end
    return table.concat(lines,"\n")
end
