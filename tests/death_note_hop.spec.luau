return function(source)
    source=source:gsub('\r\n','\n')
    local count=0
    local function check(v,msg) count+=1;assert(v,msg) end
    local first=assert(source:find('function trainers.noteHopAction(',1,true))
    local helper=source:sub(first,assert(source:find('\nend',first,true))+3)
    local trainers=assert(loadstring('local trainers={}\n'..helper..'\nreturn trainers'))()
    local opt={huntNote=true,huntHop=true,coopRole='Off'}
    local function state() return {active=true,mapReady=true,now=5,deadline=5} end
    check(trainers.noteHopAction(opt,state())=='hop','Death Note alone authorizes hop')
    for _,flag in ipairs({'paused','battle','raid','event','eventFight','eventGrace','travelling','busy','fly','cutscene'}) do
        local s=state();s[flag]=true
        check(trainers.noteHopAction(opt,s)=='hold','never hop during '..flag)
    end
    for _,flag in ipairs({'active','mapReady'}) do
        local s=state();s[flag]=false
        check(trainers.noteHopAction(opt,s)=='hold','missing '..flag..' blocks hop')
    end
    local s=state();s.now=4
    check(trainers.noteHopAction(opt,s)=='wait','new server observation grace')
    for _,flag in ipairs({'huntNote','huntHop'}) do
        local o=table.clone(opt);o[flag]=false
        check(trainers.noteHopAction(o,state())=='off',flag..' off disables note-only hopping')
    end
    for _,flag in ipairs({'huntGiant','huntDabura','huntRaid','huntKrampus'}) do
        local o=table.clone(opt);o[flag]=true
        check(trainers.noteHopAction(o,state())=='off','mixed '..flag..' stays with existing scheduler')
    end
    local o=table.clone(opt);o.coopRole='Member'
    check(trainers.noteHopAction(o,state())=='hold','coop member never hops independently')

    local a=assert(source:find('    function H.tick()',1,true))
    local b=assert(source:find('\n    H.signature=signature',a,true))
    local tick=source:sub(a,b-1)
    local factory=assert(loadstring([[return function(ctx,decide)
        local opt=ctx.opt
        local H={refresh=math.huge,lastSig='test',next=0}
        local trainers={coopTick=function() return false end,noteHopAction=decide}
        trainers.hop=function(sig) assert(sig=='test');ctx.hops+=1 end
        local active,paused,travelling=true,ctx.paused,ctx.travelling
        local player={GetAttribute=function(_,k) return ctx.attrs[k] end}
        local drops={watch=function() return ctx.event end}
        local os={clock=function() return ctx.now end}
        local function signature() return 'test' end
        local function meteorActive() return false end
        local function currentMap() return {Name='Map2(Shibuya)'} end
        local function inBattle() return ctx.battle end
        local function rig() return true end
        local function log(s) ctx.message=s end
        local function travelTask() error('note-only must not launch boss cycle') end
        ]]..tick..'\nreturn H end'))()
    local c={opt=opt,attrs={},now=0,hops=0}
    local h=factory(c,trainers.noteHopAction)
    check(h.tick() and c.hops==0,'note-only scheduler starts without raid profile or boss selection')
    c.now=5
    check(h.tick() and c.hops==1,'actual scheduler hops after initial grace')
    c.now=6
    check(h.tick() and c.hops==1,'no stacked hop every tick')
    c.now=65;c.event='Note'
    check(h.tick() and c.hops==1,'active Death Note preempts hop')
    c.event=nil;c.battle=true
    check(h.tick() and c.hops==1,'battle prevents note-only hop')
    c.battle=false;c.attrs.InRaid=true
    check(h.tick() and c.hops==1,'raid prevents note-only hop')
    c.attrs.InRaid=nil
    check(h.tick() and c.hops==2,'resume search after event and battle finish')
    c.opt=table.clone(opt);c.opt.huntHop=false;c.hops=0
    h=factory(c,trainers.noteHopAction)
    check(not h.tick() and c.hops==0,'Auto Death Note without Auto Hop remains watcher only')
    check(source:find('.."|DeathNote="..tostring(opt.huntNote)',1,true)~=nil,'note selection participates in pending hop cancellation signature')

    -- Execute the actual late validation closure from hop(), not a parallel decision.
    local hop=assert(source:find('function trainers.hop(auto)',1,true))
    local va=assert(source:find('        local function valid()',hop,true))
    local vb=assert(source:find('\n        end',va,true))
    local validate=assert(loadstring([[return function(ctx)
        local active,paused,auto,serial=true,false,'sig',0
        local opt=ctx.opt
        local trainers={hopSerial=0,coopGroupHopAllowed=function() return true end,coopTargets=function() return {} end,
            hunt={signature=function() return 'sig' end,meteorPending=function() return false end},
            eventFight=ctx.fighting,eventUntil=ctx.untilTime}
        local drops={watch=function() return ctx.event end}
        local Players={GetPlayerByUserId=function() return nil end}
        local os={clock=function() return 10 end}
        ]]..source:sub(va,vb+11)..'\nreturn valid() end'))()
    local v={opt={huntNote=true,huntHop=true,coopPeerId=0,coopRole='Off'}}
    check(validate(v),'late hop guard accepts Death Note alone')
    v.event='Note';check(not validate(v),'Death Note appearing during server fetch cancels teleport')
    v.event=nil;v.untilTime=15;check(not validate(v),'post-event grace also blocks late teleport')
    v.untilTime=nil;v.fighting=true;check(not validate(v),'event combat also blocks late teleport')
    return {passed=count}
end
