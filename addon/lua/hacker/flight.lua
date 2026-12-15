-- Predict the same swept hull on the client. Only the server grants flight.
local key="hacker_flying"
if SERVER then
    local function stop(p)
        if IsValid(p) and p:GetNWBool(key,false) then p:SetNWBool(key,false) end
    end
    for _,event in ipairs({"PlayerDeath","PlayerSpawn","PlayerEnteredVehicle"}) do
        hook.Add(event,"hacker_end_flight",stop)
    end
end

hook.Add("Move","hacker_flight",function(p,mv)
    if not p:GetNWBool(key,false) or not p:Alive() or p:InVehicle()
        or p:GetMoveType()~=MOVETYPE_WALK then return end
    local function axis(positive,negative)
        return (mv:KeyDown(positive) and 1 or 0)-(mv:KeyDown(negative) and 1 or 0)
    end
    local yaw=Angle(0,mv:GetMoveAngles().y,0)
    local direction=yaw:Forward()*axis(IN_FORWARD,IN_BACK)+yaw:Right()*axis(IN_MOVERIGHT,IN_MOVELEFT)
        +Vector(0,0,axis(IN_JUMP,IN_DUCK))
    local velocity=direction:GetNormalized()*(mv:KeyDown(IN_SPEED) and 680 or 320)
    local pos=mv:GetOrigin()
    local mins,maxs=p:GetHull()
    if p:Crouching() then mins,maxs=p:GetHullDuck() end
    local dt=FrameTime()
    -- One extra sweep lets diagonal input slide along a wall.
    for i=1,2 do
        if velocity:LengthSqr()==0 then break end
        local tr=util.TraceHull({start=pos,endpos=pos+velocity*dt,mins=mins,maxs=maxs,
            filter=p,mask=MASK_PLAYERSOLID,collisiongroup=COLLISION_GROUP_PLAYER_MOVEMENT})
        if tr.StartSolid or tr.AllSolid or not util.IsInWorld(tr.HitPos) then
            velocity=Vector(0,0,0)
            break
        end
        pos=tr.HitPos
        if not tr.Hit then break end
        dt=dt*(1-tr.Fraction)
        velocity=velocity-tr.HitNormal*velocity:Dot(tr.HitNormal)
    end
    mv:SetOrigin(pos)
    mv:SetVelocity(velocity)
    return true
end)
