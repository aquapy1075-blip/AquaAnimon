return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local first=assert(source:find('function trainers.hopSlowReason(',1,true))
    local last=assert(source:find('button(travelPage,"Hop Server"',first,true))
    local factory=assert(loadstring([[return function(ctx)
        ctx.now=ctx.now or 0;ctx.requests=0;ctx.teleports=0;ctx.cancelled=0
        local active,paused,travelling=true,ctx.paused==true,false
        local trainers={hunt={signature=function() return 'sig' end,meteorPending=function() return ctx.meteor==true end},debug=function() end,queueLoader=function() return true end}
        local opt={coopRole=ctx.role or 'Off',coopPeerId=2,coopPeerName='Partner',coopMembers=ctx.members,huntVisited=ctx.visited or {},huntRaid=true,huntHop=true}
        local player={GetAttribute=function() return ctx.inRaid end}
        local peer=ctx.peer and {GetAttribute=function() return ctx.peerBusy end} or nil
        local Players={GetPlayerByUserId=function(_,id)
            if ctx.peers then return ctx.peers[id] end
            if ctx.peer and (id==2 or ctx.peerId==id) then return peer end
        end}
        local recovery={}
        local switches={huntHop={value=true,ui={Set=function(_,value) ctx.switch=value end}}}
        local drops={watch=function() return false end}
        local os={clock=function() return ctx.now end,time=function() return 5000 end}
        local function inBattle() return ctx.battle==true end
        local function say(message) ctx.status=message end
        local function notify(message) ctx.notice=message end
        local function halt() end
        local function saveConfig() ctx.saves=(ctx.saves or 0)+1 end
        local function travelTask(fn) travelling=true;fn();travelling=false end
        local task={spawn=function(fn)
            local thread={}
            if not ctx.hang then fn() end
            return thread
        end,cancel=function() ctx.cancelled+=1 end,wait=function(seconds)
            ctx.now+=seconds
            if ctx.cancelAt and ctx.now>=ctx.cancelAt then ctx.cancelAt=nil;trainers.cancelHop(true) end
            if ctx.stopAt and ctx.now>=ctx.stopAt then ctx.stopAt=nil;trainers.stopAutoHop() end
        end}
        local service={TeleportInitFailed={Connect=function(_,callback)
            ctx.failure=callback
            return {Disconnect=function() ctx.disconnected=true end}
        end}}
        service.TeleportToPlaceInstance=function(_,place,id)
            ctx.teleports+=1;ctx.target=id
            if ctx.processing then ctx.failure(player,'Enum.TeleportResult.IsTeleporting','previous teleport',place,{ServerInstanceId=id})
            elseif ctx.flood then ctx.failure(player,'Enum.TeleportResult.Flooded','too many requests',place,{ServerInstanceId=id})
            elseif ctx.failFast then ctx.failure(player,'Enum.TeleportResult.GameFull','server full',place,{ServerInstanceId=id}) end
        end
        local game={JobId='current',PlaceId=100,GetService=function() return service end,HttpGet=function()
            ctx.requests+=1
            if ctx.meteorAfterFetch~=nil then ctx.meteor=ctx.meteorAfterFetch end
            if ctx.httpError then error('HTTP 429') end
            return ctx.pages and (ctx.pages[ctx.requests] or ctx.pages[#ctx.pages]) or {data={}}
        end}
        local http={JSONDecode=function(_,data) return data end,UrlEncode=function(_,value) return tostring(value) end}
        local request=ctx.requestResponse and function()
            ctx.directRequests=(ctx.directRequests or 0)+1
            return ctx.requestResponse
        end
        ]]..extract('coopUsernameValid')..'\n'..extract('normalizeCoopMembers')..'\n'..extract('coopTargetList')..'\n'..extract('coopRequiredSlots')..'\n'..extract('coopGroupPresent')..'\n'..extract('coopGroupSettled')..'\n'..extract('coopGroupHopAllowed')..'\n'..extract('coopHopAllowed')..'\ntrainers.coopTargets=function() return trainers.coopTargetList(opt) end\n'..source:sub(first,last-1)..[[
        return {t=trainers,opt=opt,busy=function() return travelling end,setPaused=function(v) paused=v end,
            fail=function() ctx.failure(player,'Enum.TeleportResult.GameFull','late server full',100,{ServerInstanceId=ctx.target}) end}
    end]]))()
    local function server(id,free) return {id=id,playing=10-free,maxPlayers=10} end
    local function available(id) return {{data={server(id or 'new',3)}}} end
    local ctx={};local api=factory(ctx)
    check(api.t.hop(false)==true and api.t.hopRetry and ctx.teleports==0,'manual no-server result schedules a retry instead of ending silently')
    check(not api.busy() and api.t.hopRetry.at==1,'empty search releases movement lock with a one-second retry')
    ctx.pages=available();ctx.now=1;api.t.hopTick()
    check(ctx.teleports==1 and api.t.hopPending,'manual hop resumes automatically when server search recovers')
    check(api.t.hop(false)==false and ctx.teleports==1,'pending teleport cannot receive a second request')
    ctx.now=api.t.hopPending.deadline;api.t.hopTick()
    check(api.t.hopRetry and not api.t.hopPending and ctx.disconnected,'silent teleport timeout detaches listener and schedules a fresh search')
    ctx={httpError=true};api=factory(ctx);api.t.hop(false)
    check(api.t.hopRetry and not api.busy(),'HTTP errors release the travel lock and retry')
    ctx={hang=true};api=factory(ctx);api.t.hop(false)
    check(ctx.now>=10 and ctx.now<10.11 and ctx.cancelled==1 and api.t.hopRetry and not api.busy(),'hung HTTP request is bounded to ten seconds and its task cancelled')
    ctx={hang=true,cancelAt=.5};api=factory(ctx);api.t.hop(false)
    check(not api.t.hopRetry and not api.busy() and ctx.teleports==0,'cancel during a server query cannot resurrect its retry')
    ctx={pages=available(),processing=true};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==1 and api.t.hopPending,'IsTeleporting waits for the existing request rather than trying six servers')
    ctx={pages=available()};api=factory(ctx);api.t.hop(false);api.fail();api.t.hopTick()
    check(api.t.hopRetry and ctx.teleports==1,'delayed TeleportInitFailed is still observed after initial request returns')
    ctx={pages=available(),failFast=true};api=factory(ctx);api.t.hop(false)
    check(api.t.hopRetry and not api.t.hopPending and not api.busy(),'explicit join failure schedules retry after exhausting candidates')
    ctx={pages={{data={server('current',5),server('recent',3)}}},visited={recent=4999}};api=factory(ctx);api.t.hop(false)
    check(ctx.target=='recent','recently visited fallback prevents small server pools exhausting the visit filter forever')
    ctx={pages={{data={server('recent',3),server('fresh',3)}}},visited={recent=4999}};api=factory(ctx);api.t.hop(false)
    check(ctx.target=='fresh','fresh servers remain preferred to recent fallback')
    ctx={role='Host',peer=true,pages={{data={server('one-slot',1)}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==0 and api.t.hopRetry,'co-op Host never falls back to a server with only one slot')
    ctx={pages={{data={},nextPageCursor='next'},{data={server('page-two',2)}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.requests==2 and ctx.target=='page-two','search continues through empty paginated server pages')
    ctx={};api=factory(ctx);api.t.hop('sig');ctx.now=api.t.hopRetry.at;api.t.hopTick()
    check(api.t.hunt.next==0 and not api.t.hopRetry and ctx.teleports==0,'automatic retry rechecks bosses through the scheduler before another teleport')
    ctx={};api=factory(ctx);api.t.hop('sig');api.setPaused(true);api.t.hopTick()
    check(not api.t.hopRetry,'pausing cancels scheduled automatic hop retry')
    ctx={pages=available()};api=factory(ctx);api.t.hop(false);api.t.cancelHop(true)
    check(not api.t.hopPending and not api.t.hopRetry and ctx.disconnected,'Cancel Hop Retry removes pending listeners and retries')
    ctx={pages=available()};api=factory(ctx);api.opt.huntRaid=false;api.opt.huntDabura=true;api.t.hunt.hopMeteor=false
    api.t.hop('sig')
    check(ctx.teleports==1 and api.t.hopPending,'Dabura-only Auto Hop teleports when no Meteor Crash is pending')
    ctx={pages=available(),meteorAfterFetch=true};api=factory(ctx);api.opt.huntRaid=false;api.opt.huntDabura=true;api.t.hunt.hopMeteor=false
    api.t.hop('sig')
    check(ctx.teleports==0 and not api.t.hopPending,'new Meteor Crash during server fetch cancels Dabura-only teleport for a hunt recheck')
    ctx={pages=available()};api=factory(ctx);api.opt.huntRaid=false;api.opt.huntDabura=true;api.opt.huntHop=false;api.t.hunt.hopMeteor=false
    api.t.hop('sig')
    check(ctx.teleports==0,'disabling Auto Hop prevents Dabura-only automatic teleport')
    ctx={role='Member',peer=true,pages=available()};api=factory(ctx);api.t.hop(false)
    check(ctx.requests==0 and ctx.teleports==0,'Member still cannot hop independently')
    local function member(busy) return {GetAttribute=function(_,key) return (key=='InRaid' or key=='InBattle') and busy or nil end} end
    local roster={{id=2,name='Alpha'},{id=3,name='Beta'},{id=4,name='Gamma'}}
    ctx={role='Host',members=roster,peers={[2]=member(false),[3]=member(false),[4]=member(false)},pages={{data={server('only-three',3),server('room-four',4)}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.target=='room-four' and ctx.teleports==1,'multi-member Host requires free slots for itself plus every Member')
    ctx={role='Host',members=roster,peers={[2]=member(false),[3]=member(false)},pages=available()};api=factory(ctx);api.t.hop('sig')
    check(ctx.teleports==0 and not api.t.hopRetry,'auto hop waits until every configured Member is present')
    ctx={role='Host',members=roster,peers={[2]=member(false),[3]=member(false)},pages={{data={server('four-free',4)}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==1 and api.t.hopPending,'manual Host hop stays available while Members are still joining')
    ctx={role='Host',members=roster,peers={[2]=member(false),[3]=member(true),[4]=member(false)},pages={{data={server('four-free',4)}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==0 and not api.t.hopPending,'manual Host hop waits for any busy Member')
    check(api.t.hopRetryDelay(1)==1 and api.t.hopRetryDelay(2)==2 and api.t.hopRetryDelay(3)==4 and api.t.hopRetryDelay(20)==8,'ordinary retries start at one second and cap at eight seconds')
    ctx={httpError=true,requestResponse={StatusCode=200,Body=available()[1]}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==1 and ctx.directRequests==1 and ctx.requests==0,'executor request succeeds even when HttpGet fails')
    ctx={pages=available(),requestResponse={StatusCode=503,Body='unavailable'}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==1 and ctx.requests==1,'failed executor request falls back to HttpGet')
    ctx={pages=available(),requestResponse={StatusCode=200,Body={errors={{code=0}}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==1 and ctx.requests==1,'JSON error envelope is not treated as a server list')
    ctx={httpError=true,requestResponse={StatusCode=429,Body='rate limited'}};api=factory(ctx);api.t.hop(false)
    check(api.t.hopRetry and ctx.notice:find('HTTP 429',1,true),'failed transports expose HTTP status and retain bounded retries')
    check(ctx.requests==0 and api.t.hopRetry.at>=30,'HTTP 429 never triggers a second fallback transport request')
    ctx={requestResponse={StatusCode=429,Headers={['Retry-After']='75'}}};api=factory(ctx);api.t.hop(false)
    check(api.t.hopRetry.at==75,'numeric Retry-After is respected even above ordinary retry cap')
    api.t.cancelHop(true);api.t.hop(false)
    check(ctx.directRequests==1 and api.t.hopRetry.at>=75,'Cancel/press Hop cannot accidentally bypass server rate limit')
    check(api.t.hopRetryDelay(1,'Flooded')==30 and api.t.hopRetryDelay(9,'HTTP 429')==120,'throttling gets a separate bounded slow backoff')
    ctx={flood=true,pages={{data={server('a',3),server('b',3),server('c',3)}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==1 and api.t.hopRetry.at>=30,'explicit teleport Flooded stops candidate loop immediately')
    ctx={failFast=true,pages={{data={server('a',3),server('b',3),server('c',3)}}}};api=factory(ctx);api.t.hop(false)
    check(ctx.teleports==3 and ctx.now<.5,'explicit full servers advance through three targets in under half a second')
    ctx={pages=available()};api=factory(ctx);api.t.hop(false)
    check(ctx.now>=.5 and ctx.now<.56 and api.t.hopPending,'accepted teleport releases the initial loop after half a second without duplicating requests')
    check(api.t.hopPending.deadline>=60,'accepted Roblox teleport retains its original confirmation window')
    api.t.hunt.wantHop='sig';api.t.stopAutoHop()
    check(api.opt.huntHop==false and ctx.switch==false,'F6 helper disables Auto Hop and synchronizes its UI')
    check(not api.t.hopPending and not api.t.hopRetry and not api.t.hunt.wantHop and ctx.disconnected,'F6 cancels pending listeners, retries and queued hunt intent')
    check(api.opt.huntRaid==true and (ctx.saves or 0)>=2,'F6 saves the setting without disabling raids')
    api.t.stopAutoHop();check(api.opt.huntHop==false,'repeated F6 remains off instead of toggling on')
    ctx={hang=true,stopAt=.3};api=factory(ctx);api.t.hop('sig')
    check(not api.opt.huntHop and not api.t.hopRetry and ctx.teleports==0 and not api.busy(),'F6 during a server query cancels it without resurrecting hop retries')
    local hotkey=assert(source:find('connect(UIS.InputBegan,function(input,processed)',1,true))
    check(assert(source:find('if input.KeyCode==Enum.KeyCode.F6 then trainers.stopAutoHop();return end',hotkey,true))<assert(source:find('if UIS:GetFocusedTextBox() then return end',hotkey,true)),'F6 stop remains available even while chat or a textbox has focus')
    return {passed=checks}
end
