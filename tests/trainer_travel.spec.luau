return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(prefix)
        local first=assert(source:find(prefix,1,true),prefix)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local vector={}
    local mt={}
    function vector.new(x,y,z) return setmetatable({X=x,Y=y,Z=z},mt) end
    mt.__add=function(a,b) return vector.new(a.X+b.X,a.Y+b.Y,a.Z+b.Z) end
    mt.__sub=function(a,b) return vector.new(a.X-b.X,a.Y-b.Y,a.Z-b.Z) end
    mt.__mul=function(a,b) return vector.new(a.X*b,a.Y*b,a.Z*b) end
    mt.__index=function(a,k)
        if k=='Magnitude' then return math.sqrt(a.X*a.X+a.Y*a.Y+a.Z*a.Z) end
        if k=='Unit' then return vector.new(a.X/a.Magnitude,a.Y/a.Magnitude,a.Z/a.Magnitude) end
    end
    vector.zero=vector.new(0,0,0)
    local factory=assert(loadstring([[return function(ctx)
        local trainers={on=true,zone='Dawn',hunt={}}
        local Vector3=ctx.vector
        local opt=ctx.opt
        local map,bushes=ctx.map,ctx.bushes or {}
        local os={clock=function() return ctx.now or 0 end}
        local function updateMap() map=ctx.map end
        local function flat(a,b) local d=a-b;return math.sqrt(d.X*d.X+d.Z*d.Z) end
        local Enum={PathStatus={Success='Success'},Material={Water='Water'}}
        local RaycastParams={new=function() return {} end}
        local player={Character={}}
        local world={Raycast=function(_,origin) if ctx.noGround then return nil end;return {Position=Vector3.new(origin.X,-3,origin.Z),Normal=Vector3.new(0,1,0)} end}
        local Paths={CreatePath=function()
            return {Status=ctx.pathFail and 'Fail' or 'Success',ComputeAsync=function(self,a,b) self.a,self.b=a,b;if ctx.throwPath then error('native navigation failed') end end,
                GetWaypoints=function(self) return ctx.nativePoints or {{Position=self.a},{Position=self.b}} end,
                Destroy=function() ctx.destroyed=(ctx.destroyed or 0)+1 end}
        end}
        ]]..extract('function trainers.encounterBoxes(')..'\n'..extract('function trainers.encounterClear(')..'\n'..extract('function trainers.encounterRoute(')..'\n'..extract('function trainers.encounterPath(')..'\n'..extract('function trainers.surfTravelSpeed(')..'\n'..extract('function trainers.stopSurfDrive(')..'\nreturn trainers end'))()
    local ctx={vector=vector,map={},opt={trainerSurfSpeed=40}}
    local t=factory(ctx)
    local function point(x,z,y) return vector.new(x,y or 0,z) end
    local function box(x1,x2,z1,z2) return {x1=x1,x2=x2,z1=z1,z2=z2,y1=-12,y2=12} end
    local blocks={box(-10,10,-15,15)}
    check(not t.encounterClear(point(-40,0),point(40,0),blocks),'direct crossing is blocked')
    check(not t.encounterClear(point(0,-40),point(0,40),blocks),'parallel x slab crossing is blocked')
    check(t.encounterClear(point(-40,20),point(40,20),blocks),'parallel segment outside patch remains clear')
    check(not t.encounterClear(point(-40,15),point(40,15),blocks),'touching padded boundary is blocked')
    check(not t.encounterClear(point(0,0),point(0,0),blocks),'stationary point inside encounter is blocked')
    check(t.encounterClear(point(40,0),point(40,0),blocks),'stationary point outside is clear')
    check(t.encounterClear(point(-40,0,50),point(40,0,50),blocks),'vertically separate regions do not block another floor')
    check(not t.encounterClear(point(-40,0,50),point(40,0,0),blocks),'height-changing segment is conservatively checked')
    local function verifyRoute(route,from,to,obstacles)
        check(route~=nil,'detour exists')
        check(route[1]==from and route[#route]==to,'detour retains exact endpoints')
        for i=2,#route do check(t.encounterClear(route[i-1],route[i],obstacles),'every smoothed edge avoids padded bounds') end
    end
    local from,to=point(-40,0),point(40,0)
    verifyRoute(t.encounterRoute(from,to,blocks),from,to,blocks)
    verifyRoute(t.encounterRoute(to,from,blocks),to,from,blocks)
    local overlapping={box(-10,10,-15,15),box(0,20,5,35),box(15,25,-30,10)}
    verifyRoute(t.encounterRoute(from,to,overlapping),from,to,overlapping)
    check(#t.encounterRoute(from,to,{})==2,'open water takes a direct leg')
    check(t.encounterRoute(point(0,0),to,blocks)==nil,'starting inside a patch waits rather than blindly entering another patch')
    check(t.encounterRoute(from,point(0,0),blocks)==nil,'destination inside patch is not forced')
    check(t.encounterRoute(from,to,{box(-10,10,-10000,10000)})==nil,'bounded search returns no route for an impassable wall')
    -- Production geometry: rotated footprint is converted to padded world bounds.
    local patch={}
    function patch:IsDescendantOf(m) return m==ctx.map and not ctx.removed end
    function patch:IsA(k) return k=='Model' end
    function patch:GetBoundingBox()
        local q=math.sqrt(.5)
        return {Position=point(0,0),RightVector=point(q,q),UpVector=vector.new(0,1,0),LookVector=point(-q,q)},vector.new(20,2,40)
    end
    ctx.bushes={[patch]='Route 3'};t=factory(ctx)
    local bounds=t.encounterBoxes()
    check(#bounds==1 and math.abs(bounds[1].x2-(30*math.sqrt(.5)+5))<.001,'rotated model corners include width padding')
    check(math.abs(bounds[1].z2-bounds[1].x2)<.001,'rotated footprint conservatively covers both horizontal axes')
    check(t.encounterBoxes()==bounds,'bounds are cached between movement frames')
    ctx.removed=true;ctx.now=1
    check(#t.encounterBoxes()==0,'removed encounter regions expire out of the cache')
    ctx.removed=false;ctx.now=2;ctx.map={}
    check(t.encounterBoxes()~=bounds,'map change invalidates old geometry')
    t.encounterBoxes=function() return blocks end
    local path=t.encounterPath(from,to)
    check(path~=nil and ctx.destroyed>0,'land detour is computed through native navigation')
    for i=2,#path do check(t.encounterClear(path[i-1].Position,path[i].Position,blocks),'all native path edges are revalidated') end
    ctx.nativePoints={{Position=from},{Position=point(0,0)}}
    check(t.encounterPath(from,to)==nil,'native navigation cannot cut across grass despite an avoiding guide')
    ctx.nativePoints=nil;ctx.pathFail=true
    check(t.encounterPath(from,to)==nil,'native navigation failure does not fall back to a straight goal')
    ctx.pathFail=false;ctx.throwPath=true
    local destroyed=ctx.destroyed
    check(t.encounterPath(from,to)==nil and ctx.destroyed>destroyed,'native exception destroys its path and blocks movement')
    ctx.throwPath=false;ctx.noGround=true
    check(t.encounterPath(from,to)==nil,'intermediate land legs without walkable ground are rejected')
    ctx.noGround=false
    check(t.encounterPath(from,to,function() return false end)==nil,'preempted planning is cancelled')
    check(t.surfTravelSpeed(100,false)==40,'trainer Surf defaults to 40 studs per second')
    check(t.surfTravelSpeed(5,false)==16,'Surf brakes as it approaches a corner or trainer')
    check(t.surfTravelSpeed(1,false)==0 and t.surfTravelSpeed(0,false)==0,'Surf does not overshoot its stop radius')
    ctx.opt.trainerSurfSpeed=999
    check(t.surfTravelSpeed(100,false)==60,'loaded speed settings are bounded at runtime')
    ctx.opt.trainerSurfSpeed=-5
    check(t.surfTravelSpeed(100,false)==16,'speed cannot become negative')
    ctx.opt.trainerSurfSpeed=0/0
    check(t.surfTravelSpeed(100,false)==40,'NaN speed falls back to default')
    ctx.opt.trainerSurfSpeed='bad'
    check(t.surfTravelSpeed(100,false)==40,'invalid saved speed falls back to default')
    ctx.opt.trainerSurfSpeed=60
    check(t.surfTravelSpeed(100,true)==28 and t.surfTravelSpeed(.5,true)==0,'intentional Wild seaweed farming keeps its existing speed and arrival radius')
    local driven={Parent=true,VectorVelocity=point(40,0)}
    t.surfDriven=driven;t.stopSurfDrive()
    check(driven.VectorVelocity==vector.zero and t.surfDriven==nil,'teardown clears only the velocity previously driven by this script')
    t.stopSurfDrive()
    check(t.surfDriven==nil,'Surf cleanup is idempotent')
    local step=extract('function trainers.step(')
    check(step:find('go(root,h,stand,nil,true)',1,true)~=nil,'Auto Trainer land travel opts into guarded navigation')
    check(not step:find('root.CFrame=',1,true),'land approach no longer repositions directly next to a trainer')
    check(extract('local function drivePath('):find('not route or not trainers.encounterClear',1,true)~=nil,'heartbeat blocks unsafe or absent trainer paths')
    check(extract('local function go('):find('avoidEncounters~=(not not avoid)',1,true)~=nil,'switching between Wild and Trainer invalidates prior movement policy')
    check(extract('function trainers.weedStep('):find('encounterRoute',1,true)==nil,'Wild seaweed movement is not routed away from its encounter targets')
    check(extract('function trainers.sail('):find('trainers.encounterRoute(here,aim,boxes)',1,true)~=nil,'Surf routes around encounter bounds inside the existing corridor')
    check(source:find('if not wild and not trainers.encounterClear(root.Position,state.aim,trainers.encounterBoxes())',1,true)~=nil,'Surf revalidates the current leg without affecting Wild encounters')
    check(extract('local function stop('):find('trainers.stopSurfDrive()',1,true)~=nil,'unload stops Surf before disconnecting callbacks')
    check(source:find('slider(npcPage,"Trainer Surf Speed (studs/s)","trainerSurfSpeed",16,60)',1,true)~=nil,'speed control is exposed in the existing Trainers page')
    local simStart=assert(source:find('connect(game:GetService("RunService").PreSimulation,function()',1,true))
    local simEnd=assert(source:find('\nend)',simStart,true))+4
    local simulation=source:sub(simStart,simEnd)
    local simFactory=assert(loadstring([[return function(ctx)
        local trainers=ctx.trainers
        local active,paused,travelling=not ctx.inactive,ctx.paused,ctx.travelling
        local recovery=ctx.recovery or {}
        local Vector3=ctx.vector
        local root=ctx.root
        local player={Character={HumanoidRootPart=root,GetAttribute=function() return not ctx.noSurf end},GetAttribute=function(_,key)
            if key=='CurrentMap' then return ctx.map or 'Dawn' end
            if key=='InBattle' then return ctx.battle end
            if key=='InCutscene' then return ctx.cutscene end
        end}
        local Enum={ActuatorRelativeTo={World='World'}}
        local os={clock=function() return ctx.now or 0 end}
        local game={GetService=function() return {} end}
        local function at(x,k) return x and x[k] end
        local callback
        local function connect(_,fn) callback=fn end
        ]]..simulation..'\nreturn callback end'))()
    local function sim(overrides)
        local c={vector=vector}
        local root={Position=point(-40,0),SurfAttachment=true}
        local velocity={Parent=true,RelativeTo='World',VectorVelocity=point(10,0)}
        root.LinearVelocity=velocity
        t.on=true;t.zone='Dawn';t.sailing={npc={Parent=true},aim=point(40,0),expires=10}
        t.surfDriven=velocity
        t.wildSea=function() return c.wild end
        t.encounterBoxes=function() return c.blocked and blocks or {} end
        c.root=root;c.trainers=t
        for k,v in pairs(overrides or {}) do c[k]=v end
        simFactory(c)()
        return c,velocity
    end
    ctx.opt.trainerSurfSpeed=40
    local c,velocity=sim()
    check(velocity.VectorVelocity.Magnitude==40,'runtime Surf actually applies configured speed')
    c,velocity=sim({blocked=true})
    check(velocity.VectorVelocity==vector.zero and not t.sailing.aim,'runtime Surf stops before entering a newly blocked leg')
    for _,flags in ipairs({{paused=true},{travelling=true},{inactive=true},{battle=true},{cutscene=true},{noSurf=true},{map='Christmas'},{recovery={pending=true}},{now=20}}) do
        c,velocity=sim(flags)
        check(velocity.VectorVelocity==vector.zero and not t.surfDriven,'pause/preemption/expiry clears the previously applied Surf drive')
    end
    t.weed={patch={Parent=true},aim=point(40,0),expires=10}
    c,velocity=sim({wild=true,map='Map3(DawnIsland)',blocked=true})
    check(velocity.VectorVelocity.Magnitude==28,'runtime Wild Surf still deliberately enters seaweed at its original speed')
    local driveFactory=assert(loadstring([[return function(ctx)
        local trainers=ctx.trainers
        local avoidEncounters=ctx.avoid~=false
        local goal=ctx.goal
        local route,step=ctx.route,1
        local planning=false
        local lastPos,lastProgress=ctx.root.Position,0
        local issued,issuedAt,moving=nil,0,true
        local travelling=ctx.travelling
        local recovery={}
        local player={GetAttribute=function() return 'Dawn' end}
        local Enum={PathWaypointAction={Jump='Jump'}}
        local function flat(a,b) local d=a-b;return math.sqrt(d.X*d.X+d.Z*d.Z) end
        local function halt() ctx.halted=true end
        local function say(value) ctx.status=value end
        ]]..extract('local function drivePath(')..'\ndrivePath(ctx.root,ctx.h,0) end'))()
    local function drive(flags)
        local d={trainers=t,root={Position=from},goal=to}
        d.h={WalkSpeed=16,WalkToPoint=from,MoveTo=function(_,p) d.moved=p end}
        for k,v in pairs(flags or {}) do d[k]=v end
        t.on=true;t.zone='Dawn';t.eventFight=nil;t.eventLoot=nil;t.hunt={}
        t.encounterBoxes=function() return blocks end
        driveFactory(d)
        return d
    end
    check(drive().moved==from,'absent trainer path explicitly stops rather than moving toward the direct goal')
    check(drive({route={{Position=to}}}).moved==from,'unsafe native waypoint is stopped by the real land driver')
    check(drive({route={{Position=point(-40,40)}}}).moved.Z==40,'land driver follows a clear avoiding waypoint')
    check(drive({travelling=true}).halted,'event travel preempts the actual land driver')
    check(drive({avoid=false}).moved==to,'ordinary Wild navigation retains its existing direct-goal fallback')
    return {passed=checks}
end
