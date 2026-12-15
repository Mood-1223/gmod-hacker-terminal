if SERVER then AddCSLuaFile("hacker/flight.lua") end
include("hacker/flight.lua")
if SERVER then
    if not game.SinglePlayer() then resource.AddFile("materials/hacker/glove.png") end
    AddCSLuaFile("hacker/terminal.lua")
    AddCSLuaFile("hacker/client.lua")
    include("hacker/server.lua")
else
    include("hacker/client.lua")
    include("hacker/terminal.lua")
end
