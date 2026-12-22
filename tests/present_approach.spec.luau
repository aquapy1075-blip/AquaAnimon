return function(source)
    source=source:gsub('\r\n','\n')
    local first=assert(source:find('function trainers.presentApproach(',1,true))
    local fn=source:sub(first,assert(source:find('\nend',first,true))+3)
    local factory=assert(loadstring([[return function(ctx)
        local trainers={}
        local player,world=ctx.player,ctx.world
        local Vector3,CFrame,RaycastParams=ctx.Vector3,ctx.CFrame,ctx.RaycastParams
        local function rig() return ctx.root,ctx.h end
        local function halt() ctx.halts+=1 end
        local task={wait=function() ctx.waited=true end}
        trainers.currentRoomName=function() return ctx.room end
        ]]..fn..'\nreturn trainers.presentApproach end'))()
    local checks=0
    local function check(v,msg) checks+=1;assert(v,msg) end
    local vector={}
    vector.__index=function(v,k)
        if k=='Magnitude' then return math.sqrt(v.X*v.X+v.Y*v.Y+v.Z*v.Z) end
    end
    local function vec(x,y,z) return setmetatable({X=x,Y=y,Z=z},vector) end
    vector.__add=function(a,b) return vec(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
    vector.__sub=function(a,b) return vec(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
    local function setup()
        local c={root={Position=vec(50,0,0),Anchored=false},h={Health=100,WalkSpeed=16},halts=0,rays=0}
        c.Vector3={new=vec,zero=vec(0,0,0)}
        c.CFrame={lookAt=function(pos) return {Position=pos} end}
        c.RaycastParams={new=function() return {} end}
        c.player={Character={PivotTo=function(_,cf) c.root.Position=cf.Position end}}
        c.world={Raycast=function(_,origin,direction,params)
            c.rays+=1;c.origin=origin;c.direction=direction;c.params=params
            if c.missing then return nil end
            return {Position=vec(origin.X,0,origin.Z),Normal={Y=c.slope or 1}}
        end}
        c.d={part={Position=vec(0,0,0)},obj={},input={Parent=true,MaxActivationDistance=10}}
        return c,factory(c)
    end
    local c,approach=setup()
    check(approach(c.d,function() return true end),'gift-center floor permits collection even when old offset probes miss')
    check(c.root.Position.X==0 and c.root.Position.Y==3,'placement remains beside the actual gift')
    check(c.waited and c.halts==1,'teleport halts movement and settles before click')
    check(c.origin.Y==16 and c.direction.Y==-48,'larger vertical probe covers elevated gift pivots')
    check(c.params.RespectCanCollide and c.params.FilterDescendantsInstances[2]==c.d.obj,'gift itself cannot be mistaken for standing ground')
    c,approach=setup();c.missing=true
    check(not approach(c.d,function() return true end) and c.halts==0 and c.rays==9,'missing floor bounds all probes and never teleports')
    c,approach=setup();c.slope=.4
    check(not approach(c.d,function() return true end) and c.halts==0,'steep floor never permits placement')
    c,approach=setup();c.d.input.MaxActivationDistance=2
    check(not approach(c.d,function() return true end) and c.halts==0,'placement cannot exceed native detector range')
    c,approach=setup()
    check(not approach(c.d,function() return false end) and c.rays==0,'Death Note preemption prevents all movement')
    c,approach=setup();c.room='House'
    check(not approach(c.d,function() return true end),'room entry is not forced for a gift')
    return {passed=checks}
end
