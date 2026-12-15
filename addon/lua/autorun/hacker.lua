if SERVER then
    AddCSLuaFile("hacker/terminal.lua")
    AddCSLuaFile("hacker/client.lua")
    AddCSLuaFile("hacker/mount.lua")
    include("hacker/server.lua")
else
    include("hacker/client.lua")
    include("hacker/terminal.lua")
end
