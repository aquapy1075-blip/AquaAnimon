return function(source)
    source=source:gsub('\r\n','\n')
    local n=0
    local function check(v,msg) n+=1;assert(v,msg) end
    local function extract(name,prefix)
        local a=assert(source:find((prefix or 'function trainers.')..name..'(',1,true),name)
        return source:sub(a,assert(source:find('\nend',a,true))+3)
    end
    local helpers=extract('clownPhase')..'\n'..extract('clownPromptAllowed')
    local t=assert(loadstring('local trainers={}\n'..helpers..'\nreturn trainers'))()
    check(t.clownPhase(nil,false,24)=='wait','missing packet waits')
    check(t.clownPhase({},false,24)=='wait','missing activity is unknown')
    check(t.clownPhase({active=false},false,24)=='inactive','server inactivity is respected')
    check(t.clownPhase({active=true},false,24)=='wait','missing statue completion never authorizes input')
    check(t.clownPhase({active=true,statueDone=true},false,24)=='done','server completion releases visit')
    check(t.clownPhase({active=true,statueDone=false},false,24)=='ready','live observed statue packet authorizes input')
    check(t.clownPhase({active=true,statueDone=false},true,24)=='blocked','gone statue never clicked')
    check(t.clownPhase({active=true,statueDone=false},false,0)=='blocked','native disabled detector never overridden')
    check(t.clownPhase({active=true,statueDone=false},false,nil)=='blocked','missing detector waits')
    check(t.clownPromptAllowed(' BATTLE? '),'scoped standard battle prompt accepted')
    for _,line in ipairs({'BUY?','SACRIFICE?','DELETE?','REMATCH?','TRAVEL?','Battle and buy?'}) do
        check(not t.clownPromptAllowed(line),'unrelated prompt rejected: '..line)
    end
    local factory=assert(loadstring([[return function(ctx)
        local trainers,opt,player,world=ctx.trainers,ctx.opt,ctx.player,ctx.world
        local active,paused,travelling=true,ctx.paused,ctx.travelling
        local os={clock=function() return ctx.now end}
        local game={JobId='job',GetService=function() return ctx.rs end}
        local task={spawn=function(f) table.insert(ctx.queue,f) end}
        local pg={}
        local function at(x,...) for i=1,select('#',...) do if not x then return end;x=x[select(i,...)] end;return x end
        local function inBattle() return ctx.battle end
        local function rig() return ctx.root,{} end
        local function currentMap() return ctx.map end
        local function say(s) ctx.status=s end
        local function halt() ctx.halts+=1 end
        local function mapPath() return ctx.route end
        local function travelTask(fn) ctx.trip=fn end
        local function followMaps(_,dest,_,_,valid) ctx.travelled=valid() and dest or nil end
        local function mainUI() return nil end
        local function visible() return false end
        local function fireclickdetector() ctx.clicks+=1 end
        ]]..helpers..'\n'..extract('clownOpen')..'\n'..extract('clownBusy')..'\n'..extract('clownStep')..'\nreturn trainers end'))()
    local function setup()
        local c={opt={huntClown=true},attrs={CurrentMap='Map3(BigTop)'},now=0,ending=1000,queue={},clicks=0,halts=0,
            response={active=true,statueDone=false},route={}}
        c.player={GetAttribute=function(_,k) return c.attrs[k] end}
        c.world={GetAttribute=function(_,k)
            if k=='EventOpen_ClownPirates' then return true end
            if k=='ActiveEventEndsAt' then return c.ending end
        end,GetServerTimeNow=function() return c.now end}
        c.rs={Remotes={ClownPiratesRemotes={ClownPirates_Sync={InvokeServer=function() return c.response end}}}}
        local pos=setmetatable({},{__sub=function() return {Magnitude=0} end})
        c.root={Position=pos}
        c.statue={PrimaryPart={Position=pos},Parent=true}
        function c.statue:IsA(k) return k=='Model' end
        function c.statue:GetAttribute(k) if k=='ClownStatue' then return true end end
        function c.statue:FindFirstChildWhichIsA() return {MaxActivationDistance=24} end
        function c.statue:GetPivot() return {Position=pos} end
        c.map={Name='Map3(BigTop)',GetDescendants=function() return {c.statue} end}
        c.trainers={hunt={},clown={serial=0,visit='job|1000',nextSync=math.huge,packet=c.response,fetchedAt=0,attempts=0}}
        return c,factory(c)
    end
    local c,api=setup()
    check(api.clownStep() and c.clicks==1,'ready nearby statue gets native click')
    check(not c.trainers.clown.done,'sending a click never claims encounter completed')
    check(c.trainers.clown.attempts==1 and c.trainers.clown.inputAt==0,'click attempts are recorded and scoped')
    c,api=setup();c.trainers.clown.attempts=3
    check(api.clownStep() and c.clicks==0 and c.trainers.clown.blocked,'three unacknowledged attempts stop input')
    c.trainers.clown.packet={active=true,statueDone=true}
    check(not api.clownStep() and c.trainers.clown.done,'server done overrides manual prerequisite hold')
    check(not api.clownBusy(),'finished visit no longer blocks hop')
    c.ending=2000
    check(api.clownBusy(),'new visit cannot reuse old completed state to authorize a hop')
    c,api=setup();c.map.Name='Map3(DawnIsland)';c.attrs.CurrentMap=c.map.Name
    check(api.clownStep() and c.trip~=nil,'Dawn Island routes through native Big Top entrance')
    c.trip();check(c.travelled=='Map3(BigTop)','route uses guarded existing followMaps')
    c,api=setup();c.opt.huntClown=false
    check(not api.clownStep() and c.clicks==0,'disabled feature never interacts')
    c,api=setup();c.battle=true
    check(not api.clownStep() and c.clicks==0,'ongoing battle yields to battle controller')
    c,api=setup();c.attrs.InRaid=true
    check(not api.clownStep() and c.clicks==0,'raid not interrupted')
    c,api=setup();c.opt.fly=true
    check(api.clownStep() and c.clicks==0 and c.status:find('Fly',1,true),'Fly blocks travel/input')
    c,api=setup();c.now=1001
    check(not api.clownStep(),'expired event never triggers a trip even with stale event-open flag')
    c,api=setup();c.trainers.clown.packet=nil;c.trainers.clown.nextSync=0
    check(api.clownStep() and #c.queue==1 and c.clicks==0,'native sync runs asynchronously before input')
    c.opt.huntClown=false;c.queue[1]()
    check(c.trainers.clown.packet==nil,'late sync reply after disable is discarded')
    c,api=setup();c.trainers.clown.packet=nil;c.trainers.clown.nextSync=0
    api.clownStep();c.now=13;api.clownStep();c.queue[1]()
    check(c.trainers.clown.packet==nil,'timed-out sync reply cannot authorize later input')

    local selected=extract('selected','local function ')
    local pick=assert(loadstring([[return function(ctx)
        local opt,player=ctx.opt,ctx.player
        local trainers={}
        local function picks() return {} end
        ]]..selected..'\nreturn selected(ctx.mon) end'))()
    local ctx={opt={huntClown=true},kind='wild',map='Map3(BigTop)',species=209}
    ctx.player={GetAttribute=function(_,k) return k=='CurrentMap' and ctx.map or ctx.kind end}
    ctx.mon={Name='Clown Pirate',GetAttribute=function() return ctx.species end}
    check(pick(ctx),'wild statue Clown Pirate is caught without personal target edits')
    ctx.kind='trainer';check(not pick(ctx),'crew trainer is not a catch target')
    ctx.kind='wild';ctx.species=155;check(not pick(ctx),'Pirate Hunter is never auto-selected as Clown Pirate')
    ctx.species=209;ctx.map='Map3(DawnIsland)';check(not pick(ctx),'Clown catch scope never leaks outside Big Top')
    check(not extract('clownStep'):find('MaxActivationDistance=',1,true),'controller never enables a locked statue detector')
    check(source:find('path.largeGate=to=="Map3(BigTop)"',1,true)~=nil,'Big Top native entrance uses full gate bounds')
    return {passed=n}
end
