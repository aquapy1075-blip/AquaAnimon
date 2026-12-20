return function(source)
    source=source:gsub("\r\n","\n")
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function section(first,last)
        local start=assert(source:find(first,1,true))
        return source:sub(start,assert(source:find(last,start,true))-1)
    end
    local availabilitySource=section("function trainers.remoteRaidAvailability(","local loaded,loadError=")
    local rules=assert(loadstring("local trainers={}\n"..availabilitySource.."\nreturn trainers"))()
    local availability=rules.remoteRaidAvailability
    check(availability(nil)=="unknown","missing state is not absence")
    check(availability({})=="unknown","incomplete state is not absence")
    check(availability({active=false})=="unavailable","explicit inactive state authorizes checking other bosses")
    check(availability({active=true})=="available","normal active raid remains available")
    check(availability({active=true,kind="event"})=="unavailable","event raid cannot be opened remotely")
    check(availability({active=false,noticeOnly=true})=="unknown","announcements never replace state")
    check(availability({active=0})=="unknown","malformed active field is not absence")
    for _,result in ipairs({'win','lost','timeout'}) do
        check(availability({active=true,result=result})=='unavailable','completed personal raid is not joinable even while its world totem remains active')
        check(availability({active=true,result=result,noticeOnly=true})=='unknown','announcement cannot mark a raid completed')
    end
    check(availability({active=true,result=false})=='available','false outcome is not a completed raid')
    check(availability({active=true,result=''})=='available','empty outcome is not a completed raid')

    local reader=section("    local function raidClientState(","    local function remoteBossKey()")
    local readerFactory=assert(loadstring([[return function(ctx,trainers)
        local H={}
        local event={OnClientEvent={}}
        local rs={RaidRemotes={Raid_State=event,Raid_LobbyTick=event}}
        local raidInCombat
        local player={UserId=1}
        local game={GetService=function() return {Modules={BattleGuiModules={RaidFx=ctx.fx}}} end}
        local function require(module) return module end
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local function getconnections() ctx.scans+=1;return ctx.connections end
        local debug={
            getinfo=function(fn) return {source=ctx.sources[fn]} end,
            getupvalues=function(fn) return ctx.values[fn] end,
            getupvalue=function(fn,index) return ctx.values[fn][index] end,
        }
        ]]..reader..[[
        return {read=remoteRaidState,combat=raidInCombat,snapshot=H.coopSnapshot}
    end]]))()
    local own,foreign=function() end,function() end
    local state={active=false}
    local ctx={scans=0,connections={{Function=foreign},{Function=own}},
        sources={[foreign]="=OtherScript",[own]="=Players.Test.PlayerScripts.Raids.RaidClient"},
        values={[foreign]={{active=true}},[own]={[1]={ENABLED=true},[5]=state}}}
    local readerApi=readerFactory(ctx,rules)
    local read=readerApi.read
    check(read()==state and ctx.scans==1,"bootstrap current state from the game's handler, including sparse upvalues")
    ctx.values[own][5]={active=true,kind="normal"}
    check(read()==ctx.values[own][5] and ctx.scans==1,"cached reader follows the current cell, not an old packet")
    ctx.values[own][5]={noticeOnly=true,active=false}
    check(read()==nil,"invalid packet does not borrow another script's active flag")
    ctx.values[own][7]={lastTick={finished=true,battling=true,members={{userId=1,fighting=true}}}}
    check(readerApi.snapshot()==ctx.values[own][7].lastTick,'co-op bootstraps current native lobby snapshot after a missed event or reload')
    check(readerApi.combat(),"bootstrap an already running raid even if no new lobby ticks arrive")
    ctx.values[own][7]={lastTick={finished=true,battling=true,members={{userId=1,fighting=false},{userId=2,fighting=true}}}}
    check(not readerApi.combat(),"local finish is observed through the game's current arena cell")
    ctx.values[own][7]=nil
    check(readerApi.snapshot()==nil,'cleared native raid arena cannot resurrect an old co-op lobby')
    check(not readerApi.combat(),"cleared arena cell cannot keep an old fight alive")
    ctx.fx={active=function() return true end,spectating=function() return false end}
    check(readerApi.combat(),"active RaidFx proves combat even when lobby finished before any fighting tick")
    ctx.fx.active=function() return false end
    ctx.values[own][7]={lastTick={finished=true,battling=true,members={{userId=1,fighting=true}}}}
    check(not readerApi.combat(),"finished RaidFx overrides stale fighting packets")
    ctx.fx.active=function() return true end
    ctx.fx.spectating=function() return true end
    check(not readerApi.combat(),"spectating another raid member never starts our macro")
    ctx.fx.spectating=function() return false end
    for _,boss in ipairs({'Raid','Dabura','Giant'}) do
        check(readerApi.combat(),boss.." uses the same active RaidFx lifetime")
    end

    local target=section("    local function raidTarget(valid)","    local timer=trainers.statusChannel(")
    local targetFactory=assert(loadstring([[return function(ctx,rules)
        local H={}
        local trainers={remoteRaidAvailability=rules.remoteRaidAvailability,
            raidBossKey=function(name) if name=='Ant King' then return 'Raid/Ant King' end end}
        local game={GetService=function() return {Data={AnimonData={}}} end}
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local function require() ctx.requires+=1;return {Anidex={[123]={name='Ant King'},[456]={name='Unknown'}}} end
        local function remoteRaidState() return ctx.packet end
        local function waitUntil(test) return test() end
        ]]..target..[[
        return raidTarget
    end]]))()
    local tc={packet={active=false},requires=0}
    local getTarget=targetFactory(tc,rules)
    local key,reason,status=getTarget(function() return true end)
    check(key==nil and status=='unavailable' and tc.requires==0,"no-raid check needs neither Anidex nor Remote Raid Pass")
    tc.packet={active=true,speciesId=123}
    check(getTarget(function() return true end)=='Raid/Ant King',"identify active boss directly from server speciesId")
    tc.packet={active=true,speciesId=123,result='win'}
    key,reason,status=getTarget(function() return true end)
    check(key==nil and status=='unavailable','already defeated boss never enters heal or Remote Raid Pass preparation again')
    tc.packet={active=true,speciesId=123}
    check(getTarget(function() return true end)=='Raid/Ant King' and tc.requires==1,"cache Anidex without caching an old boss")
    tc.packet={active=true,speciesId=456}
    key,reason,status=getTarget(function() return true end)
    check(key==nil and status==nil,"unknown boss never looks like no raid")
    tc.packet=nil
    key,reason,status=getTarget(function() return true end)
    check(key==nil and status==nil,"missing server state cannot authorize hop")
    check(getTarget(function() return false end)==nil,"cancelled target checks do not open anything")
    check(not target:find('UseRemoteRaid',1,true) and not target:find('openRemote(',1,true),"boss detection never opens the pass")

    local cycle=section("    local function cycle(sig)","    function H.releaseDisabled()")
    local cycleFactory=assert(loadstring([[return function(ctx,rules)
        local opt=ctx.opt
        local H={meteorRound=0}
        H.krampusState=function() return ctx.krampus or 'unavailable' end
        local trainers={raidBossAllowed=rules.raidBossAllowed}
        trainers.pawnPurchase=function(allowed)
            ctx.shops=(ctx.shops or 0)+1
            ctx.shopBeforeHop=H.wantHop==nil
            if ctx.shopInterrupted then return 'interrupted' end
            assert(allowed(),'shop priority must be checked before buying')
        end
        trainers.pawnPending=function() return ctx.pending end
        local active,paused=true,false
        local defs={Dabura={flag='huntDabura',map='lair'},Krampus={flag='huntKrampus',map='christmas'},Raid={flag='huntRaid',remote=true},Giant={flag='huntGiant',map='island'}}
        local drops={watch=function() return ctx.event or false end}
        local player={GetAttribute=function() return nil end}
        local function inBattle() return false end
        local function signature() return 'test' end
        local function meteorActive() return ctx.meteor end
        local function key(b) return b..'/saved' end
        local function log(message) table.insert(ctx.logs,message) end
        local function raidTarget() ctx.opens+=1;if ctx.remote=='available' then return 'Raid/saved' end;return nil,'not revealed',ctx.remote end
        local function closeRemote() ctx.closes+=1;return not ctx.closeFailed end
        local function prepare(b) table.insert(ctx.prepared,b) end
        local function mapPath() return {} end
        local function followMaps() return true end
        local function currentMap() return {Name=ctx.map or 'island'} end
        local function scan(b) if b=='Krampus' and ctx.missingKrampus then return nil end;return ctx.spots[b] or false end
        local function waitUntil(test) return test() end
        local task={wait=function() end}
        ]]..cycle..[[
        return {run=function() cycle('test') end,hunt=H}
    end]]))()
    local function run(remote,giant,extra)
        local ctx={remote=remote,opt={huntRaid=true,huntDabura=true,huntGiant=giant,huntHop=true,raidProfiles={['Raid/saved']={},['Giant/saved']={}}},
            meteor=false,logs={},opens=0,closes=0,prepared={},spots={}}
        for k,v in pairs(extra or {}) do ctx[k]=v end
        local api=cycleFactory(ctx,rules);api.run();return ctx,api.hunt
    end
    local c,h=run('unavailable',false)
    check(h.wantHop=='test' and h.hopMeteor==false and c.closes==1,"no raid and no meteor reaches hop scheduling")
    c,h=run('unavailable',true)
    check(h.wantHop=='test',"all enabled bosses absent allows hop")
    c,h=run('unavailable',true,{spots={Giant={}}})
    check(h.wantHop==nil and c.prepared[1]=='Giant',"missing remote raid does not skip an available Giant")
    c,h=run('available',true)
    check(h.wantHop==nil and c.prepared[1]=='Raid' and c.closes==0,"available raid keeps original preparation path")
    c,h=run('unknown',false)
    check(h.wantHop==nil and c.closes==0,"unrevealed or loading raid never means absent")
    c,h=run('unavailable',false,{closeFailed=true})
    check(h.wantHop==nil,"cannot hop with an unclosed remote preview")
    c,h=run('unavailable',false,{opt={huntRaid=true,huntHop=false,raidProfiles={}}})
    check(h.wantHop==nil,"Auto Hop off remains respected")
    check(h.idle==true,'confirmed absent bosses release idle movement to Auto NPC when Auto Hop is off')
    c,h=run('unknown',false,{opt={huntRaid=true,huntHop=false,raidProfiles={}}})
    check(not h.idle,'unrevealed raid cannot release NPC movement before priority checks complete')
    c,h=run('available',false,{opt={huntRaid=true,huntHop=false,raidProfiles={['Raid/saved']={}}}})
    check(not h.idle and c.prepared[1]=='Raid','available selected raid keeps priority over idle NPC work')
    c,h=run('unavailable',false,{meteor=true,spots={Dabura={}},opt={huntRaid=true,huntDabura=true,huntHop=true,raidProfiles={['Dabura/saved']={}}}})
    check(h.wantHop==nil and c.prepared[1]=='Dabura' and c.opens==0,"active meteor keeps Dabura priority")
    check(rules.raidBossAllowed({'Ant King'},'Raid/Ant King'),'selected raid is allowed')
    check(not rules.raidBossAllowed({'Ant King'},'Raid/Blood Commander'),'non-selected raid is rejected')
    check(not rules.raidBossAllowed({},'Raid/Ant King'),'empty targets reject all normal raids')
    check(not rules.raidBossAllowed({'Ant King'},'Dabura/1'),'normal raid filter cannot identify event bosses as normal raids')
    rules.raidBosses={'Blood Commander','Ant King','Beast King',"China's Strongest",'Goliath','King of Dragons'}
    local selected=rules.normalizeRaidTargets({'Goliath','Ant King','Goliath','Unknown'})
    check(#selected==2 and selected[1]=='Ant King' and selected[2]=='Goliath','saved targets use known bosses with stable order and no duplicates')
    selected=rules.normalizeRaidTargets({['Ant King']=true,Goliath=false})
    check(#selected==1 and selected[1]=='Ant King','dictionary-style multi-select callback is normalized')
    check(#rules.normalizeRaidTargets({})==0,'explicit empty saved selection remains empty')
    check(source:find('raidTargets=table.clone(trainers.raidBosses)',1,true)~=nil,'older configs default to all bosses without changing existing hunt behavior')
    c,h=run('available',false,{opt={huntRaid=true,huntHop=true,raidTargets={},raidProfiles={}}})
    check(h.wantHop=='test' and #c.prepared==0,'filtered raid hops without party preparation or requiring a saved team')
    check(c.opens==0,'empty target list does not wait for raid discovery or open the pass')
    c,h=run('available',true,{spots={Giant={}},opt={huntRaid=true,huntGiant=true,huntHop=true,raidTargets={'Ant King'},raidProfiles={['Giant/saved']={}}}})
    check(h.wantHop==nil and c.prepared[1]=='Giant','filtered normal raid still checks an enabled Giant before hopping')
    c,h=run('available',false,{opt={huntRaid=true,huntHop=false,raidTargets={},raidProfiles={}}})
    check(h.wantHop==nil and #c.prepared==0,'filtered raid waits when Auto Hop is disabled')
    check(h.idle==true,'filtered-out boss permits selected NPC work instead of holding the movement loop')
    c,h=run('available',false,{opt={huntRaid=true,huntHop=true,raidTargets={'saved'},raidProfiles={['Raid/saved']={}}}})
    check(c.prepared[1]=='Raid','selected raid continues with its own saved profile')
    c,h=run('unavailable',false,{opt={huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={}}})
    check(c.shops==1 and c.shopBeforeHop and h.wantHop=='test','idle Pawn Shop phase runs only after bosses are absent and before Auto Hop')
    c,h=run('available',false,{opt={huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={['Raid/saved']={}}}})
    check(not c.shops and c.prepared[1]=='Raid','available selected raid suppresses Pawn Shop buying')
    c,h=run('unavailable',true,{spots={Giant={}},opt={huntRaid=true,huntGiant=true,huntHop=true,pawnAuto=true,raidProfiles={['Giant/saved']={}}}})
    check(not c.shops and c.prepared[1]=='Giant','available Giant suppresses Pawn Shop buying')
    c,h=run('available',false,{meteor=true,spots={Dabura={}},opt={huntDabura=true,huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={['Dabura/saved']={}}}})
    check(not c.shops and c.prepared[1]=='Dabura','active Dabura is prepared before any shop purchase')
    c,h=run('unavailable',false,{event=true,opt={huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={}}})
    check(not c.shops and h.recheck and not h.wantHop,'enabled event interrupts the hunt cycle before shop buying and hopping')
    c,h=run('unknown',false,{opt={huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={}}})
    check(not c.shops and not h.wantHop,'unknown raid state cannot authorize shopping or hopping')
    c,h=run('unavailable',false,{shopInterrupted=true,opt={huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={}}})
    check(c.shops==1 and h.recheck and not h.wantHop,'priority interruption during shop phase rechecks bosses instead of hopping')
    c,h=run('unavailable',false,{pending=true,opt={huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={}}})
    check(c.shops==1 and not h.wantHop and table.find(c.logs,'Pawn Shop purchase pending - holding server hop')~=nil,'unhandled shop purchase holds Auto Hop instead of changing server')
    c,h=run('unavailable',false,{pending=false,opt={huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={}}})
    check(c.shops==1 and h.wantHop=='test','Auto Hop resumes after shop stock is processed')
    c,h=run('available',true,{krampus='available',spots={Krampus={},Giant={}},opt={huntKrampus=true,huntRaid=true,huntGiant=true,huntHop=true,raidProfiles={['Krampus/saved']={},['Raid/saved']={},['Giant/saved']={}}}})
    check(c.prepared[1]=='Krampus' and not h.wantHop,'Krampus is selected before normal raid/Giant using its own profile')
    c,h=run('available',false,{meteor=true,krampus='available',spots={Krampus={},Dabura={}},opt={huntKrampus=true,huntDabura=true,huntRaid=true,huntHop=true,raidProfiles={['Krampus/saved']={},['Dabura/saved']={},['Raid/saved']={}}}})
    check(c.prepared[1]=='Dabura','Meteor Dabura retains priority above Krampus')
    c,h=run('available',false,{krampus='unavailable',opt={huntKrampus=true,huntRaid=true,huntHop=true,raidProfiles={['Raid/saved']={}}}})
    check(c.prepared[1]=='Raid','Krampus cooldown yields to normal raid')
    c,h=run('unavailable',false,{krampus='unavailable',opt={huntKrampus=true,huntHop=true,raidProfiles={}}})
    check(h.wantHop=='test','Krampus-only confirmed cooldown allows automatic server hop')
    c,h=run('unavailable',false,{krampus='unavailable',opt={huntKrampus=true,huntHop=false,raidProfiles={}}})
    check(h.idle and not h.wantHop,'Krampus-only cooldown with Auto Hop off yields to farming')
    c,h=run('available',false,{krampus='unknown',opt={huntKrampus=true,huntRaid=true,huntHop=true,pawnAuto=true,raidProfiles={}}})
    check(not h.wantHop and #c.prepared==0 and not c.shops,'unreplicated Krampus state blocks premature hopping/shopping')
    c,h=run('unavailable',false,{krampus='available',spots={Krampus={}},opt={huntKrampus=true,huntHop=true,raidProfiles={}}})
    check(#c.prepared==0 and not h.wantHop,'Krampus never borrows another boss team when its own profile is missing')
    c,h=run('unavailable',false,{krampus='available',map='christmas',missingKrampus=true,opt={huntKrampus=true,huntHop=true,raidProfiles={['Krampus/saved']={}}}})
    check(not h.wantHop and not h.idle,'missing live Krampus click target is loading, not absence')
    local queueSource=section('function trainers.queueLoader(','function trainers.coopNote(')
    local queueTest=assert(loadstring([[local trainers={version='v2.2.22',hunt={}}
        local calls=0
        local captured
        local function queue_on_teleport(code) calls+=1;captured=code end
        ]]..queueSource..[[
        assert(trainers.queueLoader())
        assert(trainers.queueLoader())
        return captured,calls
    ]]))
    local queued,calls=queueTest()
    check(calls==1,'only one next-teleport loader is queued per controller')
    check(loadstring(queued)~=nil,'formatted post-teleport loader compiles')
    check(queued:find('AquaAnimonClose',1,true)~=nil and queued:find('AquaAnimonBoot',1,true)~=nil,'queued loader rejects both active and still-starting controllers')
    check(queued:find('FindFirstChild("AnimonData")',1,true)~=nil and queued:find('readfile(path)',1,true)~=nil,'post-teleport loader waits for actual game data and prefers the matching local build')
    local compileQueued=assert(loadstring([[return function(ctx)
        local loads,fetches,now=0,0,0
        local env=ctx.env or {}
        local player={FindFirstChild=function() return now>=(ctx.guiAt or 0) and {} or nil end}
        local leaf={FindFirstChild=function() return {} end}
        local storage={FindFirstChild=function() return now>=(ctx.dataAt or 0) and leaf or nil end}
        local game={GameId=ctx.gameId or 9936837729,IsLoaded=function() return now>=(ctx.loadedAt or 0) end,
            GetService=function(_,service) return service=='Players' and {LocalPlayer=player} or storage end,
            HttpGet=function() fetches+=1;if ctx.fetchStartsOther then env.AquaAnimonClose=function() end end;return 'return true' end}
        local os={clock=function() return now end}
        local task={wait=function(delay) now+=delay;if ctx.startOther then env.AquaAnimonClose=function() end end end}
        local function getgenv() return env end
        local function isfile() return not ctx.remote end
        local function readfile() return 'return true' end
        local function loadstring() return function() loads+=1 end end
        local function warn() end
        ]]..queued..[[
        return loads,fetches,now
    end]]))()
    -- A skipped queued chunk returns before the mock's final return, so nil also means zero loads.
    check(compileQueued({})==1,'ready game executes one local controller')
    local loads,fetches,now=compileQueued({loadedAt=2,dataAt=4,guiAt=6})
    check(loads==1 and now>=6,'queued execution waits for game, modules/remotes and PlayerGui, not just IsLoaded')
    check(compileQueued({env={AquaAnimonClose=function() end}})==nil,'already executed script is skipped before any waiting or file load')
    check(compileQueued({env={AquaAnimonBoot={at=0}}})==nil,'concurrent startup is skipped')
    check(compileQueued({env={AquaAnimonBoot={at=-200}}})==1,'stale failed startup does not block forever')
    check(compileQueued({loadedAt=2,startOther=true})==nil,'another autoexec starting during the wait suppresses the queued copy')
    check(compileQueued({remote=true,fetchStartsOther=true})==0,'another autoexec starting during HttpGet suppresses execution after download')
    check(compileQueued({dataAt=200})==nil,'game readiness wait is bounded to two minutes')
    check(compileQueued({gameId=123})==nil,'other games never receive the queued controller')
    local first=assert(source:find('do\n    local env=getgenv()',1,true))
    local guard=source:sub(first,assert(source:find('\nend',first,true))+3)
    local guardTest=assert(loadstring('return function(env) local function getgenv() return env end local os={clock=function() return 100 end}\n'..guard..'\nreturn true end'))()
    local environment={}
    check(guardTest(environment)==true and environment.AquaAnimonBoot~=nil,'main controller reserves startup before yielding')
    check(guardTest(environment)==nil,'executing main controller twice during startup is blocked')
    check(guardTest({AquaAnimonClose=function() end})==nil,'manually executing main controller again cannot unload or replace the active instance')
    return {passed=checks}
end
