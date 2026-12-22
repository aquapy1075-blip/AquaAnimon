return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local trainers={}
        local player,world=ctx.player,ctx.world
        local Vector3,CFrame,RaycastParams=ctx.Vector3,ctx.CFrame,ctx.RaycastParams
        local function rig() return ctx.root,ctx.h end
        local function currentMap() return ctx.map end
        local function inBattle() return ctx.battle end
        local function halt() ctx.halts+=1 end
        local task={wait=function() ctx.waited=true;if ctx.onWait then ctx.onWait() end end}
        trainers.currentRoomName=function() return ctx.room end
        trainers.presentNote=function(note) ctx.note=note end
        ]]..extract('presentLanding')..'\n'..extract('presentApproach')..'\nreturn trainers end'))()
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
        local c={h={Health=100,WalkSpeed=16,HipHeight=2},halts=0,rays=0,moves=0,casts=0,map={Name='Map(Christmas)'}}
        c.initial={Position=vec(50,0,0)}
        local cf=c.initial
        c.root=setmetatable({Size=vec(2,2,1),Anchored=false},{
            __index=function(_,key) if key=='CFrame' then return cf elseif key=='Position' then return cf.Position end end,
            __newindex=function(obj,key,v) if key=='CFrame' then cf=v;c.moves+=1 else rawset(obj,key,v) end end,
        })
        c.Vector3={new=vec,zero=vec(0,0,0)}
        c.CFrame={new=function(pos) return {Position=pos} end,lookAt=function(pos,face)
            assert((face-pos).Magnitude>.01,'degenerate facing creates invalid orientation')
            return {Position=pos,face=face}
        end}
        c.RaycastParams={new=function() return {} end}
        c.player={Character={PivotTo=function() error('must position root, not character pivot') end},GetAttribute=function() return nil end}
        c.floor={CanCollide=true,IsDescendantOf=function(_,map) return map==c.map and not c.otherMap end}
        c.world={Terrain={},Raycast=function(_,origin,direction,params)
            c.rays+=1;c.params=params
            if c.missing then return nil end
            if direction.Y==-16 then
                c.candidateOrigin=origin;c.candidateDirection=direction
                if c.centerOnly and (origin.X~=0 or origin.Z~=0) then return nil end
            elseif c.edge then return nil end
            return {Position=vec(origin.X,c.floorY or 0,origin.Z),Normal={Y=c.slope or 1},Instance=c.terrain and c.world.Terrain or c.floor}
        end,Blockcast=function(_,frame,size,direction)
            c.casts+=1;c.clearance={frame=frame,size=size,direction=direction}
            return c.ceiling and {} or nil
        end}
        c.world.Terrain.CanCollide=true
        c.d={part={Position=vec(0,0,0)},obj={},input={Parent=true,MaxActivationDistance=10}}
        local t=factory(c)
        return c,t.presentApproach,t
    end
    local c,approach=setup()
    check(approach(c.d,function() return true end),'validated standing spot permits gift interaction')
    check(c.root.Position.X==3 and c.root.Position.Y==3.5,'root is placed above the floor beside the gift, not at a model pivot')
    check(c.waited and c.halts==1 and c.moves==1,'teleport halts movement and settles before click')
    check(c.candidateOrigin.Y==8 and c.candidateDirection.Y==-16,'short ray cannot select a deeply buried floor')
    check(c.rays==5 and c.casts==1,'landing requires four footprint supports and body clearance')
    check(c.params.RespectCanCollide and c.params.FilterDescendantsInstances[2]==c.d.obj,'gift itself is not treated as standing ground')
    check(c.root.AssemblyLinearVelocity==c.Vector3.zero,'placement clears falling velocity')
    c,approach=setup();c.missing=true
    check(not approach(c.d,function() return true end) and c.moves==0 and c.rays==9,'unloaded floor bounds probes without teleporting')
    c,approach=setup();c.slope=.4
    check(not approach(c.d,function() return true end) and c.moves==0,'steep floor is rejected')
    c,approach=setup();c.floorY=-7
    check(not approach(c.d,function() return true end) and c.moves==0,'buried floor below the gift height band is rejected')
    c,approach=setup();c.otherMap=true
    check(not approach(c.d,function() return true end) and c.moves==0,'another loaded map cannot provide gift landing ground')
    c,approach=setup();c.floor.CanCollide=false
    check(not approach(c.d,function() return true end) and c.moves==0,'visual noncollidable surfaces are not standing ground')
    c,approach=setup();c.terrain=true
    check(approach(c.d,function() return true end),'native terrain can support a verified landing')
    c,approach=setup();c.edge=true
    check(not approach(c.d,function() return true end) and c.moves==0,'a single floor hit on an unsupported edge is insufficient')
    c,approach=setup();c.ceiling=true
    check(not approach(c.d,function() return true end) and c.moves==0,'insufficient standing clearance prevents teleporting into terrain or a ceiling')
    c,approach=setup();c.d.input.MaxActivationDistance=2
    check(not approach(c.d,function() return true end) and c.moves==0,'native detector range is never exceeded')
    c,approach=setup();c.centerOnly=true
    check(approach(c.d,function() return true end) and c.root.Position.X==0,'center-only landing has a nonzero fallback facing vector')
    c,approach=setup();c.h.HipHeight=5
    check(approach(c.d,function() return true end) and c.root.Position.Y==6.5,'standing lift accounts for character hip height')
    c,approach=setup();c.onWait=function() c.root.CFrame={Position=vec(3,-4,0)} end
    check(not approach(c.d,function() return true end) and c.root.CFrame==c.initial,'lost ground restores the previous root position instead of clicking underground')
    check(c.note~=nil,'landing failure is reported for bounded pickup retry')
    c,approach=setup();c.onWait=function() c.root.CFrame={Position=vec(3,1.5,0)} end
    check(not approach(c.d,function() return true end) and c.root.CFrame==c.initial,'partial sinking is detected before the root falls fully below the floor')
    c,approach=setup();c.onWait=function() c.root.CFrame={Position=vec(3,-4,0)};c.battle=true end
    check(not approach(c.d,function() return true end) and c.root.CFrame~=c.initial,'rollback cannot move the character during a new battle')
    c,approach=setup();c.onWait=function() c.root.CFrame={Position=vec(20,3.5,0)} end
    check(not approach(c.d,function() return true end) and c.root.CFrame==c.initial,'large post-teleport drift cancels collection and restores position')
    c,approach=setup()
    check(not approach(c.d,function() return false end) and c.rays==0,'higher-priority work prevents all gift movement')
    c,approach=setup();local calls=0
    check(not approach(c.d,function() calls+=1;return calls==1 end) and c.moves==0,'priority is checked again after landing queries')
    c,approach=setup();c.room='House'
    check(not approach(c.d,function() return true end),'room entry is not forced for a gift')
    c,approach=setup();c.map.Name='Other'
    check(not approach(c.d,function() return true end) and c.moves==0,'landing is scoped to Christmas Island')
    c,approach=setup();local original=c.root;c.onWait=function() c.root={} end
    check(not approach(c.d,function() return true end) and original.CFrame~=c.initial,'respawn cannot move a replacement character back to a stale position')
    c,approach=setup();c.onWait=function() c.map={Name='Other'} end
    check(not approach(c.d,function() return true end) and c.root.CFrame~=c.initial,'map changes cannot trigger a stale-coordinate rollback')
    return {passed=checks}
end
