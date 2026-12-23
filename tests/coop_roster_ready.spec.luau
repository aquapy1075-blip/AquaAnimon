-- Every client must see its whole named roster before sending Ready.
return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local functions={}
    for _,name in ipairs({'coopUsernameValid','normalizeCoopMembers','coopTargetList','coopSanitizeConfig','coopInputText','coopLabel','coopLobbyDecision','coopGroupLobbyDecision','coopGroupPresent','coopTargets','coopConfigured','coopReadyState','coopMonitor'}) do
        table.insert(functions,extract(name))
    end
    local factory=assert(loadstring([[return function(ctx)
        local trainers={coop={}}
        local opt=ctx.config
        local player={UserId=ctx.id,GetAttribute=function() return true end}
        local Players={GetPlayerByUserId=function(_,id) return ctx.present[id] end}
        local world={GetServerTimeNow=function() return 100 end}
        local os={clock=function() return 100 end}
        local function inBattle() return false end
        local remote={FireServer=function(_,_,ready) table.insert(ctx.sent,ready) end}
        local function at() return remote end
        local game={GetService=function() return {} end}
        ]]..table.concat(functions,'\n')..[[
        trainers.coopNote=function(reason) ctx.reason=reason end
        trainers.coopLeave=function(reason) ctx.left=reason;trainers.coop.readySent=nil end
        trainers.hunt={coopSnapshot=function() return ctx.packet end}
        trainers.coop.refs={101};trainers.coop.check=function() return ctx.lineupValid~=false end
        return trainers
    end]]))()
    local roster={
        {coopRole='Host',coopPeerId=2,coopPeerName='Alpha',coopMembers={{id=2,name='Alpha'},{id=3,name='Beta'}}},
        {coopRole='Member',coopPeerId=1,coopPeerName='HostUser',coopMembers={{id=3,name='Beta'}}},
        {coopRole='Member',coopPeerId=1,coopPeerName='HostUser',coopMembers={{id=2,name='Alpha'}}},
    }
    local host={userId=1,slot=1,leadSpecies=101,ready=false}
    local alpha={userId=2,slot=2,leadSpecies=102,ready=false}
    local beta={userId=3,slot=3,leadSpecies=103,ready=false}
    local outsider={userId=99,slot=4,leadSpecies=104,ready=true}
    local contexts,clients={},{}
    for id=1,3 do
        local ctx={id=id,config=roster[id],present={[1]=true,[2]=true,[3]=true,[99]=true},sent={},packet={endsAt=130,members={host,alpha,outsider}}}
        contexts[id]=ctx;clients[id]=factory(ctx)
    end
    for id=1,2 do
        clients[id].coopMonitor()
        check(#contexts[id].sent==0,'Host and first Member hold Ready while named third player is missing from lobby')
    end
    contexts[3].packet={endsAt=130,members={host,beta,outsider}}
    clients[3].coopMonitor()
    check(#contexts[3].sent==0,'second Member also waits for the other named Member despite an outsider')
    for id=1,3 do contexts[id].packet={endsAt=130,members={host,alpha,beta,outsider}} end
    clients[1].coopMonitor()
    check(#contexts[1].sent==0,'Host waits for Member Ready after all named players arrive')
    clients[2].coopMonitor();clients[3].coopMonitor()
    check(contexts[2].sent[1]==true and contexts[3].sent[1]==true,'both Members can Ready without waiting for each other or Host Ready')
    alpha.ready=true;beta.ready=true
    clients[1].coopMonitor()
    check(contexts[1].sent[1]==true,'Host sends Ready after all named Members Ready')
    for id=1,2 do contexts[id].packet={endsAt=130,members={host,alpha,outsider}};clients[id].coopMonitor() end
    check(contexts[1].sent[2]==false and contexts[2].sent[2]==false,'Host and Member withdraw Ready when named teammate leaves lobby')
    contexts[2].packet={endsAt=130,members={host,alpha,beta}}
    beta.leadSpecies=nil
    clients[2].coopMonitor()
    check(#contexts[2].sent==2,'Member also waits for other Member lineup')
    beta.leadSpecies=103;beta.slot=2
    check(clients[2].coopReadyState(false)=='wait','Member rejects duplicate slots across full roster')
    beta.slot=3
    contexts[2].present[3]=nil
    check(clients[2].coopReadyState(false)=='wait','Member waits when other named Member is absent from server')
    contexts[2].packet.endsAt=102
    check(clients[2].coopReadyState(false)=='leave','missing teammate near timeout triggers retry for Member too')
    local clean=clients[2].coopSanitizeConfig(roster[2],2)
    check(clean.coopRole=='Member' and #clean.coopMembers==1 and clean.coopMembers[1].id==3,'Member full roster survives load sanitization')
    check(clients[2].coopInputText(clean)=='HostUser, Beta','Member roster input round trips with Host first')
    check(#clients[2].coopTargetList(clean)==2,'total team size derives from named teammates plus self')
    for _,bad in ipairs({
        {coopRole='Member',coopPeerId=1,coopPeerName='HostUser',coopMembers={{id=1,name='HostUser'}}},
        {coopRole='Member',coopPeerId=1,coopPeerName='HostUser',coopMembers={{id=2,name='Alpha'}}},
        {coopRole='Member',coopPeerId=1,coopPeerName='HostUser',coopMembers={{id=3,name='hostuser'}}},
        {coopRole='Member',coopPeerId=0,coopPeerName='',coopMembers={{id=3,name='Beta'}}},
    }) do
        check(clients[2].coopSanitizeConfig(bad,2).coopRole=='Off','Member rejects duplicate Host, self, duplicate username, or missing Host')
    end
    local maximum={coopRole='Member',coopPeerId=1,coopPeerName='HostUser',coopMembers={}}
    for id=3,8 do table.insert(maximum.coopMembers,{id=id,name='Member'..id}) end
    check(#clients[2].coopTargetList(maximum)==7,'eight-player team supports Host plus all other Members')
    table.insert(maximum.coopMembers,{id=9,name='Member9'})
    check(#clients[2].coopTargetList(maximum)==0,'more than eight total players is rejected')
    return {passed=checks}
end
