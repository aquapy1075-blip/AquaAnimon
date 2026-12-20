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
        local opt={huntPresents=true,huntHop=true}
        local recovery={}
        local trainers={}
        local drops={inspect=function(input)
            if input and input.MaxActivationDistance>0 then return {input=input,title='Christmas Present'} end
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
        trainers.presentApproach=function(_,allowed)
            if ctx.approachPriority then ctx.priority=true end
            return ctx.approach~=false
        end
        ]]..extract('presentState')..'\n'..extract('presentNote')..'\n'..extract('presentVisit')..[[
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
    check(t.run()=='interrupted' and ctx.sent==1 and not t.presentState().done,'boss/event arriving during pickup preempts the remaining gifts')
    ctx.priority=false;ctx.interruptAfter=nil
    check(t.run()=='done' and ctx.sent==3,'interrupted visit resumes remaining gifts without duplicating earlier input')
    ctx=context();ctx.approachPriority=true;t=factory(ctx)
    check(t.run()=='interrupted' and ctx.sent==0,'priority is rechecked after movement and immediately before clicking')
    ctx=context();ctx.noRoute=true;t=factory(ctx)
    check(t.run()=='done' and t.presentState().done and ctx.sent==0,'unavailable route skips the pass instead of holding hop forever')
    ctx=context();ctx.folder=nil;t=factory(ctx)
    check(t.run()=='done' and ctx.now<110 and ctx.sent==0,'unloaded spots have an eight-second bound')
    ctx=context();ctx.confirm=false;t=factory(ctx)
    check(t.run()=='done' and ctx.sent==3 and ctx.status:find('0 confirmed',1,true)~=nil,'unacknowledged clicks are never reported as successful collections')
    check(ctx.now<110,'missing receipts cannot create an endless per-gift wait')
    ctx=context();ctx.room='Room(Other)';t=factory(ctx)
    check(t.run()=='done' and ctx.trips==0,'actual rooms are not forcibly cleared to enter gift travel')
    local cycleFirst=assert(source:find('    local function cycle(sig)',1,true))
    local cycleLast=assert(source:find('    function H.releaseDisabled()',cycleFirst,true))
    local cycle=source:sub(cycleFirst,cycleLast-1)
    local shop=assert(cycle:find('trainers.pawnPurchase(shopAllowed)',1,true))
    local gift=assert(cycle:find('trainers.presentVisit(shopAllowed)',1,true))
    local hop=assert(cycle:find('H.wantHop=sig',1,true))
    check(shop<gift and gift<hop,'boss cycle orders Pawn Shop then gift travel then server hop')
    check(cycle:find('result=="interrupted" or not shopAllowed()',gift,true)~=nil,'priority change during gift visit withholds hop and rechecks bosses')
    local updateFirst=assert(source:find('local function update()',1,true))
    local update=source:sub(updateFirst)
    local hunt=assert(update:find('trainers.hunt.tick()',1,true))
    local pawn=assert(update:find('trainers.pawnIdle()',1,true))
    local presents=assert(update:find('trainers.presentIdle()',1,true))
    local wild=assert(update:find('trainers.wildModeStep()',1,true))
    check(hunt<pawn and pawn<presents and presents<wild,'standalone scheduler keeps gifts below bosses/shop and above Wild/NPC')
    check(source:find('.."|Presents="..tostring(opt.huntPresents)',1,true)~=nil,'gift toggle invalidates stale boss-hop signatures')
    check(extract('presentRestore'):find('home.npc~=trainers.on',1,true)~=nil,'farm/NPC return is cancelled if the selected automation changes')
    check(extract('presentRestore'):find('player.Character:PivotTo(home.cf)',1,true)~=nil,'non-hop visits restore the original farming position')
    local cycleFactory=assert(loadstring([[return function(ctx)
        local H={miss={}}
        local opt={pawnAuto=true,huntPresents=true,huntHop=true,coopRole='Off'}
        local active,paused=true,false
        local defs={Dabura={flag='huntDabura'},Krampus={flag='huntKrampus'},Raid={flag='huntRaid'},Giant={flag='huntGiant'}}
        local drops={watch=function() return ctx.priority end}
        local player={GetAttribute=function() return nil end}
        local trainers={}
        trainers.pawnPurchase=function(allowed) assert(allowed());table.insert(ctx.order,'pawn') end
        trainers.pawnPending=function() return ctx.pending end
        trainers.presentVisit=function(allowed)
            assert(allowed());table.insert(ctx.order,'gifts')
            if ctx.spawnDuringGifts then ctx.priority=true end
            return ctx.giftResult
        end
        local function signature() return 'SIG' end
        local function meteorActive() return false end
        local function inBattle() return false end
        local function log() end
        ]]..cycle..[[
        cycle('SIG')
        return H
    end]]))()
    local run={order={},giftResult='done'}
    local h=cycleFactory(run)
    check(table.concat(run.order,',')=='pawn,gifts' and h.wantHop=='SIG','actual boss cycle completes shop and gifts before authorizing hop')
    run={order={},pending=true,giftResult='done'};h=cycleFactory(run)
    check(table.concat(run.order,',')=='pawn' and not h.wantHop,'pending shop purchase blocks gifts and hop')
    run={order={},giftResult='interrupted'};h=cycleFactory(run)
    check(h.recheck and not h.wantHop,'interrupted gift visit sends actual cycle back to higher-priority checks')
    run={order={},giftResult='done',spawnDuringGifts=true};h=cycleFactory(run)
    check(h.recheck and not h.wantHop,'event appearing at end of gift pass prevents hop even after done result')
    return {passed=checks}
end
