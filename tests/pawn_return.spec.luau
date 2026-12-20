return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local code={}
    for _,name in ipairs({'currentRoomName','pawnRoomName','pawnFarmValid','pawnSaveFarm','pawnRestoreFarm','pawnResumeFarm'}) do table.insert(code,extract(name)) end
    local factory=assert(loadstring([[return function(ctx)
        ctx.clock=0;ctx.pos=ctx.pos or 10;ctx.map=ctx.map or 'FarmMap';ctx.events={}
        local function event(s) table.insert(ctx.events,s) end
        local mt={__sub=function(a,b) return setmetatable({n=a.n-b.n},{__index=function(v,k) if k=='Magnitude' then return math.abs(v.n) end end}) end}
        local function vec(n) return setmetatable({n=n},mt) end
        local active,paused,travelling=true,false,false
        local opt={farm=true,area='Saved grass',pawnAuto=false,huntRaid=false}
        local recovery={}
        local trainers={pawn={},wild={session={}},hunt={meteorPending=function() return ctx.meteor==true end}}
        local player={}
        player.Character={GetPivot=function() return {Position=vec(ctx.pos)} end,PivotTo=function(_,cf)
            event('pivot');ctx.pivots=(ctx.pivots or 0)+1
            if not ctx.rubberband then ctx.pos=cf.Position.n end
        end}
        player.GetAttribute=function(_,key)
            if key=='InIndoorArea' then return ctx.indoor end
            if key=='CurrentRoom' then return ctx.room or (ctx.indoor and not ctx.lightingOnly and 'Room(PawnShop)' or nil) end
            if key=='InRaid' then return ctx.raid end
            if key=='InCutscene' then return ctx.cutscene end
        end
        local root={Anchored=false}
        local hum={Health=100,WalkSpeed=16}
        local function rig() return root,hum end
        local game={JobId='server'}
        local Vector3={zero=vec(0)}
        local os={clock=function() return ctx.clock end,time=function() return 5000 end}
        local task={wait=function(dt) ctx.clock+=dt end}
        local function currentMap() return ctx.map and {Name=ctx.map} end
        local function inBattle() return ctx.battle==true end
        local function halt() end
        local function mapPath(dest) ctx.routeTarget=dest;return not ctx.noRoute and {} or nil end
        local function followMaps(_,dest,_,_,allowed)
            event('route:'..dest)
            if ctx.failRoute or not allowed() then return false end
            ctx.map=dest;return true
        end
        local function travelTask(fn) travelling=true;fn();travelling=false end
        local drops={watch=function() return ctx.event==true end}
        local anchor,bush,avoid,lockedArea={},{},{},{}
        trainers.pawnNote=function(s) ctx.note=s end
        trainers.pawnLeave=function(allowed)
            event('exit')
            if ctx.exitFailed or not allowed() then return false end
            ctx.indoor=false;ctx.room=nil;return true
        end
        ]]..table.concat(code,'\n')..[[
        return {t=trainers,opt=opt,player=player,game=game,
            save=trainers.pawnSaveFarm,
            restore=function() return trainers.pawnRestoreFarm(function() return not ctx.event end) end}
    end]]))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local ctx={};local api=factory(ctx);api.save();local saved=api.t.pawn.farmReturn
    check(saved and saved.map=='FarmMap' and saved.cf.Position.n==10 and saved.area=='Saved grass','capture exact farm map, pivot and area before outbound travel')
    ctx.map='Map2(Shibuya)';ctx.pos=200;api.save()
    check(api.t.pawn.farmReturn==saved and saved.cf.Position.n==10,'retry cannot overwrite the original farm point with shop coordinates')
    ctx.indoor=true
    check(api.restore() and ctx.pos==10 and ctx.map=='FarmMap' and not api.t.pawn.farmReturn,'restore original map and point after exiting Pawn Shop')
    check(table.concat(ctx.events,',')=='exit,route:FarmMap,pivot','exit and confirmed map route precede the final position teleport')
    check(api.opt.farm and api.opt.area=='Saved grass' and not api.t.wild.session,'resume Wild without changing selected area and clear stale encounter state')
    ctx={};api=factory(ctx);api.save();ctx.pos=200
    check(api.restore() and ctx.pos==10 and not ctx.routeTarget,'same-map shop return does not unnecessarily route through gates')
    ctx={failRoute=true};api=factory(ctx);api.save();saved=api.t.pawn.farmReturn;ctx.map='Shop';ctx.pos=200
    check(not api.restore() and not ctx.pivots and api.t.pawn.farmReturn==saved,'failed cross-map return never teleports coordinates into the wrong map or loses its saved point')
    ctx.failRoute=false
    check(api.restore() and ctx.pos==10,'next attempt retries the retained original point')
    ctx={exitFailed=true};api=factory(ctx);api.save();ctx.map='Shop';ctx.indoor=true
    check(not api.restore() and not ctx.pivots and not ctx.routeTarget,'unconfirmed indoor exit prevents route and return teleport')
    ctx={event=true};api=factory(ctx);api.save();ctx.map='Shop'
    check(not api.restore() and not ctx.routeTarget and api.t.pawn.farmReturn,'event priority defers the farm return without discarding the snapshot')
    ctx={};api=factory(ctx);api.save();api.opt.area='New area'
    check(api.restore() and not api.t.pawn.farmReturn and not ctx.pivots,'changing farm area cancels stale return intent')
    ctx={};api=factory(ctx);api.save();api.opt.farm=false
    check(api.restore() and not api.t.pawn.farmReturn and not ctx.pivots,'disabling Wild cancels return rather than re-enabling farming')
    ctx={};api=factory(ctx);api.save();api.player.Character={}
    check(api.restore() and not api.t.pawn.farmReturn,'respawn invalidates the old character snapshot')
    ctx={};api=factory(ctx);api.save();api.game.JobId='other-server'
    check(api.restore() and not api.t.pawn.farmReturn,'a server change invalidates stale farm coordinates')
    ctx={failRoute=true};api=factory(ctx);api.save();ctx.map='Shop';ctx.pos=200
    check(api.t.pawnResumeFarm() and api.t.pawn.farmReturn and not api.t.pawn.busy and api.t.pawn.returnRetryAt==5,'failed scheduled return releases ownership and schedules a bounded retry')
    local count=#ctx.events
    check(api.t.pawnResumeFarm() and #ctx.events==count,'return backoff prevents tight travel retries or farming at the shop')
    ctx.clock=5;ctx.failRoute=false
    check(api.t.pawnResumeFarm() and ctx.pos==10 and not api.t.pawn.farmReturn and not api.opt.pawnAuto,'return resumes independently of Auto Buy being disabled or stock already processed')
    local idle=extract('pawnIdle')
    check(assert(idle:find('trainers.pawnResumeFarm()',1,true))<assert(idle:find('not opt.pawnAuto',1,true)),'pending return is handled before stock/config eligibility checks')
    ctx={indoor=true,lightingOnly=true};api=factory(ctx);api.save()
    check(api.t.pawn.farmReturn~=nil,'farm snapshot is allowed in an indoor-lighting region without an actual room')
    ctx.map='Map2(Shibuya)';ctx.pos=200
    check(api.restore() and ctx.pos==10 and not api.t.pawn.farmReturn,'return confirmation accepts native indoor lighting at the saved cave position')
    return {passed=checks}
end
