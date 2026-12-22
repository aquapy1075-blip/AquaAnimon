return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local parts={}
    for _,name in ipairs({'coopLinkTarget','coopFollowChoice','coopPollLink','coopFollow','coopReset','hopSlowReason'}) do
        table.insert(parts,extract(name))
    end
    local factory=assert(loadstring([[return function(ctx)
        local active,paused,travelling=true,false,false
        local opt=ctx.opt
        local trainers={coop={generation=1}}
        local os={clock=function() return ctx.now end}
        local player={UserId=1,GetAttribute=function(_,key) return ctx.attrs[key] end}
        local Players={GetPlayerByUserId=function() return ctx.peer end}
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];if not x then return end end;return x end
        local function inBattle() return ctx.battle end
        local function saveConfig() ctx.saves+=1;if ctx.saveFails then error('save failed') end end
        local task={}
        task.spawn=function(fn) table.insert(ctx.tasks,coroutine.create(fn)) end
        task.wait=function(seconds)
            ctx.now+=seconds
            if #ctx.tasks>0 then ctx.step() end
            if ctx.onWait then ctx.onWait() end
        end
        local function travelTask(fn)
            travelling=true
            task.spawn(function() fn();travelling=false end)
        end
        local game={JobId=ctx.here,PlaceId=100,GetService=function(_,name)
            return name=='TeleportService' and ctx.teleports or ctx.rs
        end}
        trainers.queueLoader=function() ctx.queues+=1;return not ctx.queueFails end
        trainers.coopNote=function(message) ctx.message=message end
        ]]..table.concat(parts,'\n')..[[
        local api={t=trainers}
        api.pause=function(v) paused=v end
        api.stop=function() active=false end
        return api
    end]]))()
    local checks=0
    local function check(v,message) checks+=1;assert(v,message) end
    local here='11111111-1111-1111-1111-111111111111'
    local there='22222222-2222-2222-2222-222222222222'
    local function event()
        local e={listeners={},disconnected=0}
        function e:Connect(fn)
            self.listeners[fn]=true
            return {Disconnect=function() self.listeners[fn]=nil;self.disconnected+=1 end}
        end
        function e:fire(...) for fn in pairs(self.listeners) do fn(...) end end
        return e
    end
    local function setup()
        local c={now=100,here=here,attrs={},tasks={},saves=0,queues=0,finds=0,native=0,legacy=0,
            opt={coopRole='Member',coopPeerId=2,coopPeerName='Partner'}}
        c.findPacket={ok=true,userId=2,key='Main',jobId=there,n=3,max=10}
        c.nativePacket={ok=true}
        c.failed=event();c.nativeFailed=event()
        c.teleports={TeleportInitFailed=c.failed,TeleportToPlaceInstance=function(_,place,job,player)
            c.legacy+=1;c.legacyPlace=place;c.legacyJob=job
        end}
        c.remotes={Travel_Failed={OnClientEvent=c.nativeFailed},
            Travel_Find={InvokeServer=function(_,name)
                c.finds+=1;c.findName=name
                if c.hangFind then coroutine.yield() end
                return c.findPacket
            end},
            Travel_Go={InvokeServer=function(_,key,job)
                c.native+=1;c.nativeKey=key;c.nativeJob=job
                if c.hangGo then coroutine.yield() end
                return c.nativePacket
            end}}
        c.rs={Remotes={TravelRemotes=c.remotes}}
        c.step=function()
            local co=table.remove(c.tasks,1)
            local ok,err=coroutine.resume(co);assert(ok,err)
            if coroutine.status(co)~='dead' then c.suspended=co end
        end
        c.drain=function() local n=0;while #c.tasks>0 do n+=1;assert(n<100,'unbounded tasks');c.step() end end
        local api=factory(c);c.api=api
        return c,api.t
    end
    local c,t=setup()
    check(t.coopLinkTarget(c.findPacket,2,here)==there,'native lookup accepts exact Host in main Animon')
    for key,value in pairs({userId=3,key='TradeResort',jobId='invalid',ok=false,here=true,n=10,max=0}) do
        local packet=table.clone(c.findPacket);packet[key]=value
        check(t.coopLinkTarget(packet,2,here)==nil,'reject wrong/full/invalid native target: '..key)
    end
    for _,packet in ipairs({false,'bad',{},{ok=true,userId=2,key='Main',jobId=here}}) do
        check(t.coopLinkTarget(packet,2,here)==nil,'malformed/current location cannot trigger follow')
    end
    local state={target=there,presenceAt=100,linkTarget=there,linkAt=100}
    local job,method=t.coopFollowChoice(state,100)
    check(job==there and method=='link','native Link has strict priority over friend data')
    state.linkFallbackUntil=108
    job,method=t.coopFollowChoice(state,103)
    check(job==there and method=='friend','native join failure opens friend fallback')
    job,method=t.coopFollowChoice(state,109)
    check(method=='link','native priority returns after the bounded fallback window')
    state={target=there,presenceAt=100,linkPending={started=100}}
    check(t.coopFollowChoice(state,102)==nil,'fast friend reply waits for the initial Link request')
    job,method=t.coopFollowChoice(state,103)
    check(job==there and method=='friend','slow Link lookup cannot hold friend fallback indefinitely')
    check(t.coopFollowChoice({linkTarget=there,linkAt=80,target=there,presenceAt=50},100)==nil,'expired lookup data never teleports')
    check(t.coopFollowChoice({linkHere=true,linkAt=100,target=there,presenceAt=99},100)==nil,'native current-server result blocks stale friend relocation')
    check(t.coopFollowChoice({linkBlockedJob=there,linkAt=100,target=there,presenceAt=99},100)==nil,'full native server is not retried through stale friend capacity')
    t.coopPollLink();t.coopPollLink()
    check(#c.tasks==1,'duplicate native lookups are suppressed')
    c.drain()
    check(c.finds==1 and c.findName=='Partner' and t.coop.linkTarget==there,'Find uses the configured username and validates its response')
    check(c.native==0 and c.legacy==0,'lookup alone never issues a teleport')
    t.coopPollLink();c.drain()
    check(c.finds==1,'native polling is throttled')
    c,t=setup();t.coopPollLink();t.coopReset();c.drain()
    check(t.coop.linkTarget==nil,'old-generation Find reply is discarded after partner change')
    c,t=setup();t.coopPollLink();c.api.stop();c.drain()
    check(t.coop.linkTarget==nil,'unload discards pending discovery')
    c,t=setup();c.opt.coopRole='Host';t.coopPollLink();c.drain()
    check(c.finds==0,'Host never polls Link for independent relocation')
    c,t=setup();c.remotes.Travel_Find=nil;t.coopPollLink()
    check(t.coop.linkPending==nil and c.finds==0,'missing native remote permits legacy fallback')
    c,t=setup();c.findPacket={ok=false,message='429 throttled'};t.coopPollLink();c.drain()
    check(t.coop.nextLink==130,'native throttling backs off instead of spamming Find')
    c,t=setup();t.coopFollow(there,'link');t.coopFollow(there,'friend')
    check(c.saves==1 and c.queues==1,'only one follow request saves config and queues the post-hop loader')
    c.drain()
    check(c.native==1 and c.nativeKey=='Main' and c.nativeJob==there and c.legacy==0,'native join uses exact native Travel_Go protocol, without a parallel legacy teleport')
    check(t.coop.following==nil and c.failed.disconnected==1 and c.nativeFailed.disconnected==1,'bounded join wait tears down both failure listeners')
    check(t.coop.linkFallbackUntil>c.now,'uncompleted native join releases friend fallback')
    c,t=setup();c.nativePacket={ok=false,message='Server moved'};t.coopFollow(there,'link');c.drain()
    check(c.now<101 and t.coop.following==nil,'explicit native rejection does not wait thirty seconds')
    c.now=t.coop.nextFollow;t.coopFollow(there,'friend');c.drain()
    check(c.legacy==1 and c.legacyPlace==100 and c.legacyJob==there,'legacy teleport remains available after native failure')
    c,t=setup();c.saveFails=true;t.coopFollow(there,'link');c.drain()
    check(c.native==0 and c.queues==0 and t.coop.following==nil,'save failure blocks all travel')
    c,t=setup();c.queueFails=true;t.coopFollow(there,'link');c.drain()
    check(c.native==0 and c.legacy==0,'missing queued loader blocks travel without losing auto-resume')
    for _,key in ipairs({'InRaid','InCutscene','DialogueOpen'}) do
        c,t=setup();c.attrs[key]=true;t.coopFollow(there,'link');c.drain()
        check(c.saves==0 and c.native==0,'follow cannot interrupt '..key)
    end
    c,t=setup();c.battle=true;t.coopFollow(there,'link');c.drain()
    check(c.native==0,'battle prevents following')
    c,t=setup();t.coopFollow(there,'link');c.api.pause(true);c.drain()
    check(c.native==0 and t.coop.following==nil,'pause between scheduling and dispatch cancels travel')
    c,t=setup();t.coopFollow(there,'link');t.coopReset();c.drain()
    check(c.native==0,'changed partner cancels queued teleport before dispatch')
    c,t=setup();t.coopFollow(there,'link');c.opt.coopRole='Host';c.drain()
    check(c.native==0,'role is rechecked before dispatch')
    c,t=setup();c.peer={};t.coopFollow(there,'link');c.drain()
    check(c.native==0,'already present Host never triggers follow')
    c,t=setup();c.onWait=function() if c.native>0 then c.nativeFailed:fire('Server unavailable');c.onWait=nil end end
    t.coopFollow(there,'link');c.drain()
    check(c.now<101 and t.coop.following==nil,'native Travel_Failed immediately enables fallback')
    c,t=setup();c.hangGo=true;t.coopFollow(there,'link');c.drain()
    check(t.coop.following~=nil and c.native==1,'unanswered server join retains a duplicate-teleport lock')
    t.coopFollow(there,'friend');c.drain()
    check(c.legacy==0,'slow native join cannot race a fallback teleport')
    local ok,err=coroutine.resume(c.suspended);check(ok,err or 'late native response completes')
    check(t.coop.following==nil and t.coop.nextFollow>=c.now+30,'late native acceptance keeps a further transit grace before retry')
    return {passed=checks}
end
