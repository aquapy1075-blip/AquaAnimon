-- Pure rules and simulated co-op state; never teleports or starts a Roblox raid.
return function(source)
    local function extract(name)
        local first=assert(source:find("function trainers."..name.."(",1,true),name)
        local last=assert(source:find("\nend",first,true),name.." end")
        return source:sub(first,last+3)
    end
    local parts={"local trainers={}"}
    for _,name in ipairs({"coopFriendTarget","coopLinkTarget","coopFollowChoice","coopLobbyDecision","coopUsernameValid","normalizeCoopMembers","parseCoopNames","coopTargetList","coopSanitizeConfig","coopRequiredSlots","coopLabel","coopInputText","coopSwitchRole","coopGroupPresent","coopGroupSettled","coopGroupHopAllowed","coopHopAllowed"}) do table.insert(parts,extract(name)) end
    table.insert(parts,"return trainers")
    local rules=assert(loadstring(table.concat(parts,"\n")))()
    local checks=0
    local function check(condition,message)
        checks+=1
        assert(condition,message)
    end
    local here="11111111-1111-1111-1111-111111111111"
    local there="22222222-2222-2222-2222-222222222222"
    local friend={VisitorId=2,PlaceId=100,GameId=there}
    check(rules.coopFriendTarget({friend},2,100,here)==there,"follow exact friend's server")
    check(rules.coopFriendTarget({friend},3,100,here)==nil,"do not follow a different friend")
    check(rules.coopFriendTarget({friend},2,200,here)==nil,"do not follow into another game/place")
    check(rules.coopFriendTarget({},2,100,here)==nil,"offline friend")
    check(rules.coopFriendTarget({"invalid",false},2,100,here)==nil,"malformed friend records cannot trigger a teleport")
    check(rules.coopFriendTarget({friend},2,100,there)==nil,"already in that server; wait for player replication")
    for _,id in ipairs({"","hidden","https://example.com","111111111111111111111111111111111111"}) do
        local f=table.clone(friend);f.GameId=id
        check(rules.coopFriendTarget({f},2,100,here)==nil,"reject hidden or invalid server IDs")
    end
    local packet={endsAt=1120,members={
        {userId=1,slot=1,ready=false,leadSpecies=101},
        {userId=2,slot=2,ready=false,lead="Brother"},
    }}
    check(rules.coopLobbyDecision("Member",1,2,packet,0,1000)=="ready","Member may ready before Host; no handshake deadlock")
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="wait","Host waits for the exact Member's Ready")
    packet.members[2].ready=true
    packet.members[1].slot=0
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="ready","first lobby slot can be zero")
    packet.members[1].slot=1
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="ready","Host readies after Member")
    check(rules.coopLobbyDecision("Host",1,3,packet,0,1000)=="wait","an unrelated ready player cannot unlock Host")
    check(rules.coopLobbyDecision("Host",1,1,packet,0,1000)=="wait","cannot partner with self")
    check(rules.coopLobbyDecision("Host",1,0,packet,0,1000)=="wait","unresolved partner")
    check(rules.coopLobbyDecision("Unknown",1,2,packet,0,1000)=="wait","invalid role fails closed")
    check(rules.coopLobbyDecision("Off",1,0,nil,100,1000)=="ready","solo mode is unchanged")
    check(rules.coopLobbyDecision("Host",1,2,nil,0,1000)=="wait","no lobby snapshot")
    check(rules.coopLobbyDecision("Host",1,2,packet,6,1000)=="ready","state-change snapshot stays authoritative without heartbeat events")
    check(rules.coopLobbyDecision("Host",1,2,packet,-1,1000)=="wait","invalid snapshot age")
    local missing={endsAt=1120,roster={{partyIndex=1,ref="P1"},{partyIndex=2,ref="P2"}}}
    check(rules.coopLobbyDecision("Host",1,2,missing,0,1000)=="wait","Animon roster is not a player list")
    check(rules.coopLobbyDecision("Host",1,2,{endsAt=1120,members="unknown"},0,1000)=="wait","malformed lobby membership fails closed")
    for _,field in ipairs({"finished","battling"}) do
        packet[field]=true
        check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="started","battle transition is not an instruction to leave")
        packet[field]=nil
    end
    packet.endsAt=nil
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="wait","require an authoritative timer")
    packet.endsAt=1012
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="ready","Host may commit Ready near countdown when Member is ready")
    check(rules.coopLobbyDecision("Host",1,2,packet,10,1000)=="ready","event silence does not eject a matched pair near countdown")
    packet.members[1].ready=true
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000,true)=="ready","do not leave the normal all-ready 10-second countdown")
    packet.members[2].ready=false
    check(rules.coopLobbyDecision("Member",1,2,packet,0,1000,true)=="ready","Member can ready while Host catches up without leaving at ten seconds")
    packet.members[2].ready=true
    for _,age in ipairs({0,6,30}) do
        for _,left in ipairs({10,5,1,0}) do
            packet.endsAt=1000+left
            check(rules.coopLobbyDecision("Host",1,2,packet,age,1000,true)=="ready","all-ready countdown never exits because of time or silent events")
        end
    end
    check(rules.coopLobbyDecision("Host",1,3,packet,30,1000)=="leave","missing exact partner still leaves at final timeout")
    packet.endsAt=1120;packet.members[2].ready=true
    packet.members[2].slot="1"
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="wait","string/numeric duplicate slots")
    packet.members[2].slot=2;packet.members[2].lead=nil
    check(rules.coopLobbyDecision("Member",1,2,packet,0,1000)=="wait","partner must have a lineup")
    packet.members[2].leadSpecies=0
    check(rules.coopLobbyDecision("Member",1,2,packet,0,1000)=="wait","species zero does not prove a selected lineup")
    packet.members[2].leadSpecies=101;packet.members[2].fighting=true
    check(rules.coopLobbyDecision("Host",1,2,packet,0,1000)=="wait","do not mix an ongoing battle with a new lobby")
    packet.members[2].fighting=false
    for _,role in ipairs({"Host","Member"}) do
        for _,ready in ipairs({false,true}) do
            for _,finished in ipairs({false,true}) do
                for _,age in ipairs({0,5,6}) do
                    packet.members[2].ready=ready;packet.finished=finished
                    local expected=finished and "started" or ((role=="Member" or ready) and "ready" or "wait")
                    check(rules.coopLobbyDecision(role,1,2,packet,age,1000)==expected,"role/ready/finished/freshness combination")
                end
            end
        end
    end
    packet.finished=false;packet.members[2].ready=true
    for _,role in ipairs({"Off","Host","Member"}) do
        for _,present in ipairs({false,true}) do
            for _,busy in ipairs({false,true}) do
                for _,auto in ipairs({false,true}) do
                    local expected=role=="Off" or (role=="Host" and not busy and (not auto or present))
                    check(rules.coopHopAllowed(role,present,busy,auto)==expected,"only Host can auto-hop a settled pair")
                end
            end
        end
    end
    local runtime={}
    for _,name in ipairs({"coopConfigured","coopNote","coopReadyState","coopMonitor","coopBusyNote","coopTick"}) do table.insert(runtime,extract(name)) end
    local factory=assert(loadstring([[return function(ctx)
        local trainers,opt=ctx.trainers,ctx.opt
        local active,paused,travelling=true,false,false
        local player={UserId=1,GetAttribute=function(_,k) return ctx.own[k] end}
        local Players={GetPlayerByUserId=function(_,id) if id==opt.coopPeerId then return ctx.peer end end}
        local world={GetServerTimeNow=function() return ctx.now end}
        local os={clock=function() return ctx.now end}
        local function inBattle() return ctx.own.InBattle==true end
        local function say(message) ctx.status=message end
        local function at(x,...) for i=1,select("#",...) do if not x then return end;x=x[select(i,...)] end;return x end
        local game={GetService=function() return ctx.rs end}
        trainers.coopTargets=function()
            local role,id=opt.coopRole,opt.coopPeerId
            if (role=="Host" or role=="Member") and type(id)=="number" and id>0 then return {{id=id,name=opt.coopPeerName}} end
            return {}
        end
        trainers.coopGroupPresent=function(role,targets)
            if role=="Off" then return true end
            if role~="Host" and role~="Member" then return false end
            if #targets<1 then return false end
            for _,target in ipairs(targets) do if not Players:GetPlayerByUserId(target.id) then return false end end
            return true
        end
        trainers.coopGroupSettled=function(role,targets)
            if role=="Off" then return true end
            if not trainers.coopGroupPresent(role,targets) then return false end
            for _,target in ipairs(targets) do
                local p=Players:GetPlayerByUserId(target.id)
                if p and (p:GetAttribute("InRaid")==true or p:GetAttribute("InBattle")==true) then return false end
            end
            return true
        end
        trainers.coopGroupLobbyDecision=function(role,selfId,targets,packet,age,now,committed)
            return ctx.rules.coopLobbyDecision(role,selfId,targets[1].id,packet,age,now,committed)
        end
        trainers.coopLabel=function(config) return (config.coopRole or "Off").." @"..tostring(config.coopPeerName or "") end
        ]]..table.concat(runtime,"\n").."\nreturn trainers end"))()
    local ctx={rules=rules,now=1000,own={},peerAttrs={},calls={},follows={},polls=0,leaves=0,opt={coopRole="Host",coopPeerId=2,coopPeerName="Partner",huntGiant=true}}
    local peer={GetAttribute=function(_,k) return ctx.peerAttrs[k] end}
    ctx.peer=peer
    ctx.rs={Remotes={RaidRemotes={Raid_Lineup={FireServer=function(_,_,ready)
        if ctx.throwRemote then error("remote unavailable") end
        table.insert(ctx.calls,ready)
    end}}}}
    ctx.trainers={coop={generation=0},hunt={},coopLobbyDecision=rules.coopLobbyDecision,coopFollowChoice=rules.coopFollowChoice}
    ctx.trainers.coopBind=function() end
    ctx.trainers.coopPollFriend=function() ctx.polls+=1 end
    ctx.trainers.coopPollLink=function() end
    ctx.trainers.coopFollow=function(id) table.insert(ctx.follows,id) end
    ctx.trainers.coopLeave=function() ctx.leaves+=1;ctx.trainers.coop.readySent=nil end
    local t=factory(ctx)
    check(not t.coopTick(),"Host continues hunting with partner in server")
    ctx.peer=nil
    check(t.coopTick() and #ctx.follows==0,"Host waits for absent Member instead of searching alone")
    ctx.opt.coopRole="Member";t.coop.target=there;t.coop.presenceAt=1000
    check(t.coopTick() and ctx.follows[1]==there,"Member follows Host server")
    t.coop.roundActive=true
    check(t.coopTick() and #ctx.follows==2 and t.coop.roundActive==nil,"Member can follow after Host hops; no round-barrier deadlock")
    ctx.opt.coopRole="Host";t.coop.roundActive=true
    check(t.coopTick() and #ctx.follows==2,"Host does not leave a disconnected Member behind")
    ctx.peer=peer;ctx.peerAttrs.InRaid=true
    check(t.coopTick(),"Host waits for partner's catch/reward phase")
    ctx.peerAttrs.InRaid=false
    check(not t.coopTick() and t.coop.roundActive==nil,"both done releases the next hop")
    t.hunt.session={seen=true};ctx.peer=nil
    check(not t.coopTick(),"allow raid session cleanup and reward flush before following")
    t.hunt.session=nil;ctx.own.InBattle=true;ctx.own.InRaid=true
    check(not t.coopTick(),"do not interrupt the local raid battle to follow")
    ctx.own.InBattle=false;ctx.own.InRaid=false
    ctx.opt.huntGiant=false
    check(not t.coopTick(),"co-op with no boss hunts cannot block trainer or wild farming")
    ctx.opt.huntGiant=true;ctx.opt.coopRole="Off"
    check(not t.coopTick(),"Off has no movement or hop effects")
    ctx.opt.coopRole="Host";ctx.opt.huntGiant=false;ctx.opt.huntDabura=true;ctx.peer=nil
    t.hunt.meteorPending=function() return false end
    check(not t.coopTick(),"idle Dabura watcher cannot make co-op wait for a partner and block farming")
    ctx.opt.huntHop=true
    check(t.coopTick(),"Dabura-only Auto Hop waits for configured co-op group even without a Meteor Crash")
    ctx.opt.huntHop=false
    t.hunt.meteorPending=function() return true end
    check(t.coopTick(),"a spawned Meteor Crash activates the co-op partner gate")
    ctx.opt.huntDabura=false;ctx.opt.huntGiant=true
    ctx.opt.coopRole="Host";ctx.opt.coopPeerId=0
    check(t.coopTick(),"unresolved partner blocks new co-op hunts")
    ctx.opt.coopPeerId=2;ctx.peer=peer;ctx.own.InRaid=true
    t.coop.refs={"P1"};t.coop.check=function() return true end
    t.coop.packet=packet;t.coop.packetAt=ctx.now;t.coop.readySent=true
    packet.endsAt=1010;packet.members[1].ready=true;packet.members[2].ready=true
    t.coopMonitor()
    check(ctx.leaves==0 and t.coop.readySent==true,"all-ready countdown is stable after committing")
    packet.endsAt=1120;packet.members[2].ready=false
    t.coopMonitor()
    check(ctx.calls[#ctx.calls]==false and not t.coop.readySent,"withdraw Host Ready if partner unreadies")
    packet.members[2].ready=true;t.coopMonitor()
    check(ctx.calls[#ctx.calls]==true and t.coop.readySent,"re-ready only after the partner is ready again")
    t.coop.check=function() return false end;t.coopMonitor()
    check(ctx.calls[#ctx.calls]==false and not t.coop.readySent,"withdraw Ready after own lineup changes")
    t.coop.check=function() error("closed UI") end
    check(pcall(t.coopMonitor),"destroyed lineup UI must not crash automation")
    t.coop.check=function() return true end;ctx.throwRemote=true
    check(pcall(t.coopMonitor),"remote loss must not crash automation")
    ctx.throwRemote=false;t.coop.readySent=true;ctx.peer=nil
    t.coopMonitor()
    check(ctx.leaves==1,"leave if partner disconnects before raid start")
    ctx.peer=peer;t.coop.readySent=true;t.coop.packetAt=990
    t.coopMonitor()
    check(t.coop.readySent and ctx.leaves==1,"silent state-change events do not withdraw Ready")
    packet.endsAt=1010;t.coop.packetAt=950
    t.coopMonitor()
    check(t.coop.readySent and ctx.leaves==1,"runtime monitor retains Ready throughout silent ten-second countdown")
    local first=assert(source:find("local function prepare(b,profile,valid",1,true))
    local prepare=source:sub(first)
    prepare=prepare:sub(1,assert(prepare:find("function H.pick",1,true))-1)
    check(prepare:find("trainers.coopAwaitReady",1,true)<prepare:find("Raid_Lineup:FireServer(refs,true)",1,true),"wait gate precedes Ready remote")
    check(prepare:find('Full HP/PP verification failed before raid entry',1,true)<prepare:find('local spot',1,true),'full-party preflight confirmation precedes any raid entry')
    check(source:find('opt.coopRole~="Member" and wanted==sig',1,true)~=nil,"Member does not perform independent auto-hops")
    check(source:find('trainers.coopRequiredSlots(opt)',1,true)~=nil,"Host selects servers with space for itself and every Member")
    local awaitFactory=assert(loadstring([[return function(ctx)
        local active,paused=true,false
        local opt={coopRole="Host"}
        local trainers={coop={}}
        local api={}
        local os={clock=function() return ctx.now end}
        local task={wait=function(seconds) ctx.now+=seconds;if ctx.onWait then ctx.onWait(api) end end}
        local function inBattle() return ctx.battle end
        local function say() end
        trainers.coopSignature=function() return ctx.signature end
        trainers.coopConfigured=function() return true end
        trainers.coopReadyState=function() return ctx.decision,"waiting" end
        trainers.coopNote=function() end
        trainers.coopLeave=function() ctx.leaves+=1 end
        ]]..extract("coopAwaitReady")..[[
        api.run=trainers.coopAwaitReady
        api.stop=function() active=false end
        api.state=trainers.coop
        return api
    end]]))()
    local waitCtx={now=0,signature="Host/2",decision="wait",leaves=0}
    local gate=awaitFactory(waitCtx)
    waitCtx.onWait=function() waitCtx.decision="ready" end
    check(gate.run({"P1"},function() return true end,function() return true end) and waitCtx.leaves==0,"real gate waits until Member is ready")
    check(gate.state.awaitingGate==nil,"ready success clears waiting state")
    waitCtx={now=0,signature="Host/2",decision="wait",leaves=0};gate=awaitFactory(waitCtx)
    check(not gate.run({},function() return true end,function() error("UI destroyed") end) and waitCtx.leaves==1,"exception leaves the lobby instead of hanging until auto-start")
    check(gate.state.awaitingGate==nil,"exception clears waiting state")
    waitCtx={now=0,signature="Host/2",decision="wait",leaves=0};gate=awaitFactory(waitCtx)
    waitCtx.onWait=function() waitCtx.signature="Member/3" end
    check(not gate.run({},function() return true end,function() return true end) and waitCtx.leaves==1,"config changes cannot unlock a stale Ready gate")
    waitCtx={now=0,signature="Host/2",decision="wait",leaves=0};gate=awaitFactory(waitCtx)
    waitCtx.onWait=function(api) api.stop() end
    check(not gate.run({},function() return true end,function() return true end) and waitCtx.leaves==0,"old wait task cannot leave a new script's lobby after unload")
    waitCtx={now=0,signature="Host/2",decision="wait",leaves=0};gate=awaitFactory(waitCtx)
    check(not gate.run({},function() return true end,function() return true end) and waitCtx.now==100 and waitCtx.leaves==1,"waiting is bounded and never readies alone on timeout")
    return {passed=checks}
end
