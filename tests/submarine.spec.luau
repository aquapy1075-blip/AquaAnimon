return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(v,message) checks+=1;assert(v,message) end
    local function between(first,last)
        local a=assert(source:find(first,1,true))
        local b=assert(source:find(last,a+#first,true))
        return source:sub(a,b-1)
    end
    local pure=between('function trainers.divingRemaining(', 'function trainers.submarineStatus(')
    local t=assert(loadstring('local trainers={}\n'..pure..'\nreturn trainers'))()
    check(t.divingRemaining({ok=true,freeAt=10800,now=0},0)==10800,'full three-hour server cooldown')
    check(t.divingRemaining({ok=true,freeAt=10800,now=0},3601)==7199,'monotonic elapsed time reduces server countdown')
    check(t.divingRemaining({ok=true,freeAt=10,now=0},9.1)==1,'fractional remaining time never reports ready early')
    check(t.divingRemaining({ok=true,freeAt=0,now=100},0)==0,'zero freeAt means ready')
    check(t.divingRemaining({ok=true,freeAt=10,now=20},0)==0,'expired cooldown is clamped')
    for _,data in ipairs({{}, {ok=false,freeAt=0,now=10},{ok=true,now=10},{ok=true,freeAt=10},
        {ok=true,freeAt=math.huge,now=10},{ok=true,freeAt=0/0,now=10}}) do
        check(t.divingRemaining(data,0)==nil,'missing or invalid server state stays unknown')
    end
    check(t.divingText({ok=true,freeAt=10800,now=0,paid=2},1)=='Free dive in 2:59:59\nPaid dives available: 2','free cooldown and paid credits are distinct')
    check(t.divingText({ok=true,freeAt=0,now=1,paid=0},0):find('READY',1,true)~=nil,'ready status')
    check(not t.divingText({},0):find('READY',1,true),'failed lookup never looks ready')
    local refresh=between('function trainers.refreshDiving(', 'function trainers.submarineWater(')
    local factory=assert(loadstring([[return function(ctx)
        local active=true
        local trainers={submarine={}}
        local os={clock=function() return ctx.now end}
        local task={spawn=function(fn) table.insert(ctx.calls,fn);return fn end,
            delay=function(_,fn) table.insert(ctx.timeouts,fn) end,cancel=function(fn) ctx.cancelled=fn end}
        local remote={IsA=function() return true end,InvokeServer=function(_,action)
            assert(action=='status','cooldown may only request status');ctx.invokes+=1;return ctx.reply
        end}
        local game={GetService=function() return {} end}
        local function at() return remote end
        trainers.submarine.divingUI={SetDesc=function(_,text) ctx.text=text end}
    ]]..pure..refresh..'\nreturn trainers end'))()
    local ctx={now=0,calls={},timeouts={},invokes=0,reply={ok=true,now=100,freeAt=3700,paid=0}}
    local r=factory(ctx)
    r.refreshDiving(false);r.refreshDiving(true)
    check(#ctx.calls==1,'refreshes share a single pending request')
    ctx.calls[1]()
    check(ctx.invokes==1 and r.submarine.data==ctx.reply,'authoritative status accepted')
    ctx.now=31;r.refreshDiving(false)
    check(ctx.text:find('0:59:29',1,true)~=nil and #ctx.calls==1,'countdown ticks locally without remote spam')
    ctx.now=61;r.refreshDiving(false)
    check(#ctx.calls==2,'server status refreshes after sixty seconds')
    ctx.timeouts[2]()
    check(r.submarine.request==nil and ctx.cancelled~=nil,'timed-out requests release their slot')
    local prior=r.submarine.data
    ctx.reply={ok=true,now=100,freeAt=0,paid=0};ctx.calls[2]()
    check(r.submarine.data==prior,'late timed-out reply cannot overwrite current state')
    ctx.now=121;r.refreshDiving(false)
    check(ctx.text:find('stale',1,true)~=nil,'old state is labelled stale')
    local go=between('function trainers.submarineGo(auto)', '\ndo\n    local s=trainers.submarine')
    local goFactory=assert(loadstring([[return function(ctx)
        local active,paused,travelling=true,false,false
        local opt={fly=true}
        local trainers={submarine={serial=0},hunt={},cancelHop=function() ctx.hopCancelled=true end,
            stopSurfDrive=function() end,submarineStatus=function(text) ctx.message=text end,
            refreshDiving=function() ctx.refreshed=true end}
        local recovery={}
        local player={GetAttribute=function(_,key) if key=='CurrentMap' then return ctx.map end end}
        local function inBattle() return ctx.battle end
        local function rig() return {Anchored=false},{Health=100} end
        local function mapPath(dest) ctx.destination=dest;return ctx.noRoute and nil or {'native-Dawn-route'} end
        local function notify(text) ctx.message=text end
        local function pause() paused=not paused end
        local function travelTask(fn) fn() end
        local function followMaps(path,dest,_,_,valid)
            assert(trainers.submarine.running and not opt.fly and valid(),'route owns movement')
            assert(path[1]=='native-Dawn-route','existing native route reused')
            if ctx.throw then error('interrupted') end
            ctx.map=dest;return true
        end
        local function warn() end
    ]]..go..'\ntrainers.submarineGo();return trainers.submarine,paused,opt end'))()
    local c={map='Map3(DawnIsland)'}
    local state,paused,opt=goFactory(c)
    check(c.destination=='Map3(SubmarineLab)' and c.map==c.destination,'button uses normal map routing to Submarine Lab')
    check(not state.running and paused and opt.fly,'arrival releases movement, restores settings and pauses automation')
    check(c.hopCancelled and c.refreshed,'manual trip cancels pending hop and refreshes diving')
    c={map='Map3(DawnIsland)',throw=true};state,paused,opt=goFactory(c)
    check(not state.running and paused and opt.fly,'travel exception also releases movement and restores settings')
    c={map='Map3(DawnIsland)',battle=true};state,paused=goFactory(c)
    check(not state.running and not paused and not c.hopCancelled,'battle blocks the trip before side effects')
    local tick=between('function trainers.autoDiveTick()', 'function trainers.submarineGo(auto)')
    local run=assert(loadstring([[return function(ctx)
        local trainers={submarine=ctx.state,hunt={},divingRemaining=ctx.remaining,
            submarineGo=function(auto)ctx.travel=auto end,refreshDiving=function()ctx.refresh=true end,
            submarineStatus=function()end}
        local opt={autoDiving=true}
        local active,paused,recovery=true,false,{}
        local os={clock=function()return 100 end}
        local player={Character={GetAttribute=function()return ctx.surf end},GetAttribute=function(_,key)
            if key=="CurrentMap" then return ctx.map end
            return key=="SubLabBeaten"
        end}
        local function rig()return {},{Health=100} end
        local function ready()return true end
        local function currentMap()return {} end
        local function inBattle()return ctx.battle end
        local function pause()ctx.paused=true end
        local supported,virtual=true,{SendKey=function(_,down)if down then ctx.jumped=true end end}
        local task={delay=function(_,fn)fn() end}
        local Enum={KeyCode={Space=1}}
        local pg={FindFirstChild=function()return {Enabled=true,IsA=function()return true end} end}
    ]]..tick..' return trainers.autoDiveTick() end'))()
    local d={remaining=t.divingRemaining,state={data={ok=true,freeAt=101,now=100,paid=3},fetchedAt=100}}
    run(d);check(not d.travel,'paid credits do not trigger travel during cooldown')
    d.state.data.freeAt=100;d.battle=true;run(d);check(not d.travel,'battle holds free travel')
    d.battle=false;d.state.fetchedAt=0;run(d);check(not d.travel,'stale status holds travel')
    d.state.fetchedAt=100;run(d);check(d.travel,'confirmed free dive requests route')
    d.state.retryAt=103;d.state.arriving=true
    d.map='Map3(SubmarineLab)';d.surf=true;check(run(d) and not d.jumped,'wait for arrival to settle')
    d.state.retryAt=99;run(d);check(d.jumped,'jump ashore before approaching NPC')
    d.state.board=120;run(d);check(d.paused and not d.state.board,'native dive UI releases controls')
    return {passed=checks}
end
