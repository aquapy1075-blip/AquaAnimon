return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local game={JobId=ctx.job}
        local active,paused=true,false
        local opt=ctx.opt or {huntPresents=true,huntHop=true}
        local recovery={}
        local trainers={hunt={}}
        local Players=ctx.Players or {}
        trainers.coopTargets=function() return ctx.targets or {} end
        trainers.coopGroupSettled=function(role,targets,lookup) return ctx.settled~=false and lookup~=nil end
        local drops={inspect=function(input)
            if input and input.MaxActivationDistance>0 and (not ctx.availableAt or ctx.now>=ctx.availableAt) then return {input=input,title='Christmas Present'} end
        end}
        local player={GetAttribute=function() return nil end}
        local os={clock=function() return ctx.now end}
        local task={wait=function(delay) ctx.now+=delay end}
        local function inBattle() return false end
        local function ready() return true end
        local function rig() return {Anchored=false},{Health=100,WalkSpeed=16} end
        local function say(value) ctx.status=value end
        local function at(x,key) return x and x[key] end
        local map={['Present Spawn']=ctx.folder}
        local function currentMap() return map end
        local function mapPath() if not ctx.noRoute then return {} end end
        local function followMaps(_,_,_,_,allowed) ctx.trips+=1;return allowed() end
        local function fireclickdetector(input)
            ctx.sent+=1
            if ctx.confirm then input.MaxActivationDistance=0 end
            if ctx.interruptAfter and ctx.sent>=ctx.interruptAfter then ctx.priority=true end
        end
        trainers.currentRoomName=function() return ctx.room end
        trainers.exitForGifts=function() return false end
        trainers.presentApproach=function(_,allowed)
            ctx.approaches=(ctx.approaches or 0)+1
            if ctx.approachPriority then ctx.priority=true end
            if ctx.failApproaches and ctx.approaches<=ctx.failApproaches then return false end
            return ctx.approach~=false
        end
         ]]..extract('giftsBeforeHop')..'\n'..extract('presentState')..'\n'..extract('presentNote')..'\n'..extract('presentVisit')..[[
        trainers.run=function() return trainers.presentVisit(function() return not ctx.priority end) end
        trainers.rejoin=function(job) game.JobId=job end
        return trainers
    end]]))()
    local function context()
        local models={}
        for i=1,3 do
            local input={Parent=true,MaxActivationDistance=14}
            table.insert(models,{Name='Present',IsA=function(_,kind) return kind=='Model' end,FindFirstChildWhichIsA=function() return input end})
        end
        return {job='A',now=100,sent=0,trips=0,confirm=true,folder={GetChildren=function() return models end}}
    end
    local ctx=context();local t=factory(ctx)
    check(t.run()=='done' and ctx.sent==3,'one per-server visit collects all enabled gifts')
    check(t.presentState().done and not t.presentState().busy,'completed pass releases the scheduler')
    check(ctx.status:find('3 confirmed',1,true)~=nil,'successful native visibility changes are distinguished from click attempts')
    local trips=ctx.trips
    t.run()
    check(ctx.sent==3 and ctx.trips==trips,'completed server pass never revisits or waits for new gifts')
    t.rejoin('B')
    check(not t.presentState().done,'new server JobId starts a fresh pass')
    ctx=context();ctx.priority=true;t=factory(ctx)
    check(t.run()=='interrupted' and ctx.sent==0 and ctx.trips==0,'higher priority blocks gift travel before it starts')
    ctx=context();ctx.interruptAfter=1;t=factory(ctx)
    check(t.run()=='interrupted' and ctx.sent==1 and not t.presentState().done,'Death Note arriving during pickup preempts the remaining gifts')
    ctx.priority=false;ctx.interruptAfter=nil
    check(t.run()=='done' and ctx.sent==3,'interrupted visit resumes remaining gifts without duplicating earlier input')
    ctx=context();ctx.approachPriority=true;t=factory(ctx)
    check(t.run()=='interrupted' and ctx.sent==0,'priority is rechecked after movement and immediately before clicking')
    ctx=context();ctx.noRoute=true;t=factory(ctx)
    check(t.run()=='retry' and not t.presentState().done and not t.giftsBeforeHop(),'unavailable route blocks auto hop')
    ctx.noRoute=false
    check(t.run()=='done' and ctx.sent==3 and t.giftsBeforeHop(),'a successful retry releases hop')
    t.rejoin('C')
    check(not t.giftsBeforeHop(),'new server must be scanned again')
    ctx=context();ctx.folder={GetChildren=function() return {} end};t=factory(ctx)
    check(t.run()=='retry' and not t.giftsBeforeHop(),'empty streaming folder is not a successful scan')
    ctx=context();ctx.folder=nil;t=factory(ctx)
    check(t.run()=='retry' and not t.giftsBeforeHop() and ctx.now<110 and ctx.sent==0,'unloaded spots have an eight-second bound')
    ctx=context();ctx.confirm=false;t=factory(ctx)
    check(t.run()=='retry' and not t.giftsBeforeHop() and ctx.sent==9 and ctx.status:find('0 confirmed',1,true)~=nil,'unacknowledged clicks retry at most three times and never claim success')
    check(ctx.now<130,'missing receipts cannot create an endless per-gift wait')
    check(ctx.status:find('3 still enabled',1,true)~=nil,'uncollected gifts remain explicit in the completion status')
    ctx=context();ctx.availableAt=101.5;t=factory(ctx)
    check(t.run()=='done' and ctx.sent==3,'availability settling prevents a zero-attempt pass during initial native gift refresh')
    ctx=context();ctx.failApproaches=3;t=factory(ctx)
    check(t.run()=='done' and ctx.sent==3 and ctx.approaches==6,'temporary approach failure retries enabled gifts before releasing bosses')
    ctx=context();ctx.approach=false;t=factory(ctx)
    check(t.run()=='retry' and not t.giftsBeforeHop() and ctx.sent==0 and ctx.approaches==9,'permanent approach failures are bounded to three sweeps')
    check(ctx.status:find('3 still enabled',1,true)~=nil,'zero-attempt failure cannot silently look like an empty island')
    ctx.approach=true;ctx.now+=11;t.run()
    check(ctx.sent==3 and t.giftsBeforeHop(),'remaining gifts are collected on retry before hopping')
    ctx=context();ctx.room='Room(Other)';t=factory(ctx)
    check(t.run()=='retry' and not t.giftsBeforeHop() and ctx.trips==0,'actual rooms are not forcibly cleared to enter gift travel')
    ctx=context();ctx.opt={huntPresents=true,huntHop=true,coopRole='Host'};ctx.targets={{id=2,name='Alpha'}};ctx.settled=false;t=factory(ctx)
    check(t.run()=='interrupted' and ctx.sent==0 and ctx.trips==0,'unsynced co-op group stops gift travel and pickup')
    ctx=context();ctx.opt={huntPresents=true,huntHop=true,coopRole='Host'};ctx.targets={{id=2,name='Alpha'}};ctx.settled=true;t=factory(ctx)
    check(t.run()=='done' and ctx.sent==3,'settled co-op group allows gift pass')
    for _,name in ipairs({'presentRestore','presentIdle','presentVisit'}) do
        check(extract(name):find('coopGroupSettled',1,true)~=nil,name..' waits for every co-op target to settle')
    end
    local cycleRegion=source:sub(assert(source:find('    local function cycle(sig)',1,true)),assert(source:find('    function H.releaseDisabled()',1,true))-1)
    check(cycleRegion:find('coopGroupPresent',1,true)~=nil and cycleRegion:find('coopGroupSettled',1,true)~=nil,'boss cycle gates on full co-op group presence and settled state')
    local cycleFirst=assert(source:find('    local function cycle(sig)',1,true))
    local cycleLast=assert(source:find('    function H.releaseDisabled()',cycleFirst,true))
    local cycle=source:sub(cycleFirst,cycleLast-1)
    local shop=assert(cycle:find('trainers.pawnPurchase(shopAllowed)',1,true))
    local hop=assert(cycle:find('H.wantHop=sig',1,true))
    check(shop<hop,'boss cycle still finishes Pawn Shop before server hop')
    check(not cycle:find('trainers.presentVisit(shopAllowed)',1,true),'gifts no longer wait for the lower-priority boss/shop phase')
    local updateFirst=assert(source:find('local function update()',1,true))
    local update=source:sub(updateFirst)
    local hunt=assert(update:find('trainers.hunt.tick()',1,true))
    local pawn=assert(update:find('trainers.pawnIdle()',1,true))
    local presents=assert(update:find('trainers.presentIdle()',1,true))
    local wild=assert(update:find('trainers.wildModeStep()',1,true))
    local event=assert(update:find('drops.runPriority()',1,true))
    check(presents<event and event<hunt and hunt<pawn and pawn<wild,'gift scheduler gets first refusal before Comet/bosses/shop/Wild, with Death Note checked internally')
    check(source:find('.."|Presents="..tostring(opt.huntPresents)',1,true)~=nil,'gift toggle invalidates stale boss-hop signatures')
    check(extract('presentRestore'):find('home.npc~=trainers.on',1,true)~=nil,'farm/NPC return is cancelled if the selected automation changes')
    check(extract('presentRestore'):find('player.Character:PivotTo(home.cf)',1,true)~=nil,'non-hop visits restore the original farming position')
    local idleFactory=assert(loadstring([[return function(ctx)
        local opt=ctx.opt
        local active,paused,travelling=true,false,false
        local os={clock=function() return 100 end}
        local recovery={}
        local drops={watch=function() return ctx.event end}
        local player={GetAttribute=function(_,key) return ctx.attrs[key] end}
        local function inBattle() return ctx.inBattle end
        local function travelTask(fn) table.insert(ctx.jobs,fn) end
        local trainers={hunt={session=ctx.session,meteorPending=function() return ctx.meteor end},
            eventLoot=ctx.eventLoot,eventFight=ctx.eventFight,eventUntil=ctx.eventUntil}
        trainers.presentState=function() return ctx.state end
        trainers.presentVisit=function(allowed)
            ctx.visits+=1
            ctx.allowed=allowed
            if not allowed() then return 'interrupted' end
            ctx.state.done=true
        end
        trainers.presentRestore=function(allowed) ctx.restores+=1;return allowed() end
        trainers.presentNote=function() end
        ]]..extract('presentIdle')..[[
        return trainers
    end]]))()
    local function idleContext()
        return {opt={huntPresents=true,huntKrampus=true,huntRaid=true,pawnAuto=true},attrs={},state={},jobs={},visits=0,restores=0}
    end
    local run=idleContext();local idle=idleFactory(run)
    check(idle.presentIdle() and #run.jobs==1,'enabled bosses and Pawn Shop no longer block the gift pass')
    table.remove(run.jobs,1)()
    check(run.visits==1 and run.restores==0,'gift pass runs before boss work without a farming-return detour')
    run.event='Star'
    check(run.allowed(),'Comet arrival does not preempt gift collection')
    run.meteor=true;run.opt.huntDabura=true;run.opt.huntGiant=true
    check(run.allowed(),'boss/Meteor availability does not preempt gift collection')
    run.event='Note'
    check(not run.allowed(),'Death Note arrival immediately invalidates the gift callback')
    run=idleContext();run.event='Note';idle=idleFactory(run)
    check(not idle.presentIdle() and #run.jobs==0,'pending Death Note blocks gift travel before it starts')
    run=idleContext();run.event='Star';idle=idleFactory(run)
    check(idle.presentIdle() and #run.jobs==1,'gifts take priority over an already active Comet')
    run=idleContext();run.inBattle=true;idle=idleFactory(run)
    check(not idle.presentIdle(),'active battle is never interrupted to collect gifts')
    run=idleContext();run.attrs.InRaid=true;idle=idleFactory(run)
    check(not idle.presentIdle(),'active raid lobby is never interrupted')
    run=idleContext();run.state={done=true,home={}};idle=idleFactory(run)
    check(not idle.presentIdle() and #run.jobs==0,'completed gift pass hands control to bosses rather than repeatedly restoring farm first')
    run=idleContext();run.eventLoot={boss='Death Note'};run.eventUntil=105;idle=idleFactory(run)
    check(not idle.presentIdle(),'Death Note reward/settling window stays above gifts after its pickup vanishes')
    run=idleContext();run.state.done=true;idle=idleFactory(run)
    check(not idle.presentIdle(),'completed pass releases all lower priorities on this server')
    return {passed=checks}
end
