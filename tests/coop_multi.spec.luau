-- Multi-member co-op rules, atomic roster apply, UI sync, runtime waiting and guards.
return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end

    local pureNames={"coopFriendTarget","coopLinkTarget","coopFollowChoice","coopLobbyDecision","coopUsernameValid","normalizeCoopMembers","parseCoopNames","coopTargetList","coopSanitizeConfig","coopRequiredSlots","coopLabel","coopInputText","coopSwitchRole","coopGroupPresent","coopGroupSettled","coopGroupHopAllowed","coopHopAllowed","coopGroupLobbyDecision"}
    local pure={"local trainers={}"}
    for _,name in ipairs(pureNames) do table.insert(pure,extract(name)) end
    table.insert(pure,"return trainers")
    local rules=assert(loadstring(table.concat(pure,"\n")))()

    -- Input validation and canonical config helpers.
    check(rules.coopUsernameValid("Alpha") and rules.coopUsernameValid("A_1_b") and rules.coopUsernameValid("twenty_chars_1234567"),"valid Roblox usernames accepted")
    for _,bad in ipairs({"", "ab", "this_name_is_far_too_long", "bad name", "bad-name", "@Alpha", 123}) do
        check(not rules.coopUsernameValid(bad),"invalid username rejected")
    end
    local members={{id=2,name="Alpha"},{id=3,name="Beta"},{id=4,name="Gamma"}}
    local normalized=assert(rules.normalizeCoopMembers(members,1))
    check(#normalized==3 and normalized[2].id==3 and normalized[2].name=="Beta","member roster normalizes in order")
    normalized[1].name="Changed"
    check(members[1].name=="Alpha","normalized roster is a copy")
    check(not rules.normalizeCoopMembers(members,2),"self ID inside roster rejected")
    check(not rules.normalizeCoopMembers({{id=2,name="Alpha"},{id=2,name="Beta"}},1),"duplicate IDs rejected")
    check(not rules.normalizeCoopMembers({{id=2,name="Alpha"},{id=3,name="alpha"}},1),"duplicate usernames rejected case-insensitively")
    check(not rules.normalizeCoopMembers({{id=2,name="A"}},1),"short username rejected in roster")
    check(not rules.normalizeCoopMembers({{id=0,name="Alpha"}},1) and not rules.normalizeCoopMembers({{id=2.5,name="Alpha"}},1),"invalid IDs rejected in roster")
    local eight={}
    for i=1,8 do table.insert(eight,{id=i+1,name="Member"..i}) end
    check(not rules.normalizeCoopMembers(eight,1),"more than seven Members rejected")
    check(not rules.normalizeCoopMembers({[1]={id=2,name="Alpha"},[3]={id=3,name="Beta"}},1),"sparse roster rejected")
    local parsed=assert(rules.parseCoopNames(" Alpha, @Beta; gamma ","Host"))
    check(#parsed==3 and parsed[1]=="Alpha" and parsed[2]=="Beta" and parsed[3]=="gamma","Host input accepts 1-7 comma/space/semicolon separated usernames")
    check(not rules.parseCoopNames("Alpha, alpha","Host"),"duplicate usernames rejected before lookup")
    check(#assert(rules.parseCoopNames("Alpha, Beta","Member"))==2 and not rules.parseCoopNames("","Member"),"Member accepts Host first and other Members")
    check(not rules.parseCoopNames("","Host") and not rules.parseCoopNames("Alpha","Off"),"empty or invalid role input rejected")
    check(#assert(rules.parseCoopNames("One1, Two2, Three3, Four4, Five5, Six6, Seven7","Host"))==7,"seven Member usernames accepted")

    -- Canonical config sanitization, migration and labels.
    local rawHost={battle=true,coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers={{id=2,name="Alpha"},{id=3,name="Beta"}}}
    local cleaned=rules.coopSanitizeConfig(rawHost,1)
    check(cleaned.battle==true and cleaned.coopRole=="Host" and #cleaned.coopMembers==2,"sanitize preserves unrelated settings and valid roster")
    check(cleaned.coopPeerId==2 and cleaned.coopPeerName=="Alpha","Host peer mirror follows first Member")
    rawHost.coopMembers[1].name="Mutated"
    check(cleaned.coopMembers[1].name=="Alpha","sanitize does not alias input roster")
    local legacyHost=rules.coopSanitizeConfig({coopRole="Host",coopPeerId=9,coopPeerName="OldPal",coopMembers=nil},1)
    check(legacyHost.coopRole=="Host" and #legacyHost.coopMembers==1 and legacyHost.coopMembers[1].id==9 and legacyHost.coopMembers[1].name=="OldPal","legacy Host config migrates to one-Member roster")
    local badHost=rules.coopSanitizeConfig({coopRole="Host",coopMembers={{id=2,name="Alpha"},{id=2,name="Beta"}},note="kept"},1)
    check(badHost.coopRole=="Off" and #badHost.coopMembers==0 and badHost.coopPeerId==0 and badHost.coopPeerName=="" and badHost.note=="kept","invalid Host roster fails closed and clears targets")
    local emptyHost=rules.coopSanitizeConfig({coopRole="Host",coopPeerId=0,coopPeerName="",coopMembers={}},1)
    check(emptyHost.coopRole=="Host" and #emptyHost.coopMembers==0,"unconfigured Host role is allowed with an empty roster")
    local memberClean=rules.coopSanitizeConfig({coopRole="Member",coopPeerId=9,coopPeerName="HostPal",coopMembers={members[1]}},1)
    check(memberClean.coopRole=="Member" and #memberClean.coopMembers==1 and memberClean.coopPeerId==9,"Member config keeps Host and other Members")
    local invalidMember=rules.coopSanitizeConfig({coopRole="Member",coopPeerId=1,coopPeerName="Self"},1)
    check(invalidMember.coopRole=="Off" and invalidMember.coopPeerId==0,"Member self target fails closed")
    local unknown=rules.coopSanitizeConfig({coopRole="Unknown",coopPeerId=5,coopPeerName="Other"},1)
    check(unknown.coopRole=="Off" and unknown.coopPeerId==0 and unknown.coopPeerName=="","unknown role sanitizes to Off")
    local legacyCopy=rules.coopSwitchRole({coopRole="Off",coopPeerId=0,coopPeerName="",coopMembers={},extra=1},"Host",1)
    legacyCopy.extra=2
    check(legacyCopy.coopRole=="Host" and legacyCopy.coopPeerId==0,"switch role returns sanitized copy")
    local switched=rules.coopSwitchRole({coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers=members,keep=true},"Off",1)
    check(switched.coopRole=="Off" and #switched.coopMembers==0 and switched.coopPeerId==0 and switched.coopPeerName=="" and switched.keep==true,"actual role switch clears all co-op targets")
    local same=rules.coopSwitchRole({coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers=members},"Host",1)
    check(same.coopRole=="Host" and #same.coopMembers==3,"same role switch preserves sanitized targets")

    check(rules.coopRequiredSlots({coopRole="Host",coopMembers=members})==4,"Host reserves Host plus every Member slot")
    check(rules.coopRequiredSlots({coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers={}})==2,"legacy Host reserves two slots")
    check(rules.coopRequiredSlots({coopRole="Off"})==1 and rules.coopRequiredSlots({coopRole="Member",coopPeerId=9,coopPeerName="HostPal"})==1,"solo and Member reserve one slot")
    check(rules.coopLabel({coopRole="Host",coopMembers=members})=="Host @Alpha, @Beta, @Gamma" and rules.coopLabel({coopRole="Member",coopPeerId=9,coopPeerName="HostPal"})=="Member @HostPal","labels list full roster or Host")
    check(rules.coopLabel({coopRole="Host",coopPeerId=0,coopPeerName="",coopMembers={}})=="Host" and rules.coopLabel({coopRole="Off"})=="Off" and rules.coopLabel(nil)=="Off","empty and Off labels are stable")
    check(rules.coopInputText({coopRole="Host",coopMembers=members})=="Alpha, Beta, Gamma" and rules.coopInputText({coopRole="Member",coopPeerId=9,coopPeerName="HostPal"})=="HostPal","input field text mirrors canonical targets")
    check(rules.coopInputText({coopRole="Off"})=="" and rules.coopInputText(nil)=="","Off input is empty")

    -- Group presence, busy state and hop admission.
    local function player(busy) return {GetAttribute=function(_,key) return (key=="InRaid" or key=="InBattle") and busy or nil end} end
    local function lookup(map) return {GetPlayerByUserId=function(_,id) return map[id] end} end
    local allPresent=lookup({[2]=player(false),[3]=player(false),[4]=player(false)})
    local oneBusy=lookup({[2]=player(false),[3]=player(true),[4]=player(false)})
    local missing=lookup({[2]=player(false),[4]=player(false)})
    check(rules.coopGroupPresent("Off",{},nil)==true and rules.coopGroupPresent("Host",members,allPresent)==true,"group presence accepts complete roster")
    check(not rules.coopGroupPresent("Host",members,missing) and not rules.coopGroupPresent("Host",{{id=2,name="A"},{id=2,name="B"}},allPresent),"group presence rejects missing or duplicate IDs")
    check(rules.coopGroupPresent("Member",members,allPresent) and not rules.coopGroupPresent("Host",members,nil),"Member group presence checks all teammates and rejects missing lookup")
    check(rules.coopGroupSettled("Host",members,allPresent)==true and rules.coopGroupSettled("Off",{},nil)==true,"settled group needs all present and idle")
    check(not rules.coopGroupSettled("Host",members,oneBusy) and not rules.coopGroupSettled("Host",members,missing),"busy or missing Member keeps group unsettled")
    check(rules.coopGroupHopAllowed("Off",{},nil,true)==true,"solo hop unchanged")
    check(rules.coopGroupHopAllowed("Host",members,allPresent,true)==true and rules.coopGroupHopAllowed("Host",members,allPresent,false)==true,"all Members present unlocks auto and manual hop")
    check(rules.coopGroupHopAllowed("Host",members,missing,false)==true,"manual Host hop may proceed before Members arrive")
    check(rules.coopGroupHopAllowed("Host",members,missing,true)==false,"auto hop waits for every Member")
    check(rules.coopGroupHopAllowed("Host",members,oneBusy,false)==false and rules.coopGroupHopAllowed("Host",members,oneBusy,true)==false,"busy Member blocks every hop")
    check(rules.coopGroupHopAllowed("Host",{},allPresent,true)==false and rules.coopGroupHopAllowed("Member",{members[1]},allPresent,true)==false,"unconfigured Host and Member cannot hop")
    check(not rules.coopGroupHopAllowed("Host",{{id=1,name="A"},{id=1,name="B"}},lookup({[1]=player(false)}),false),"duplicate hop roster rejected")
    local throwing={GetPlayerByUserId=function() error("closed") end}
    check(not rules.coopGroupPresent("Host",members,throwing) and not rules.coopGroupHopAllowed("Host",members,throwing,false),"lookup errors fail closed")

    -- Multi-member lobby decision.
    local packet={endsAt=130,members={
        {userId=1,slot=1,ready=true,leadSpecies=101},
        {userId=2,slot=2,ready=true,leadSpecies=101},
        {userId=3,slot=3,ready=false,leadSpecies=101},
        {userId=4,slot=4,ready=true,leadSpecies=101},
    }}
    local action,reason=rules.coopGroupLobbyDecision("Host",1,members,packet,0,100,false)
    check(action=="wait" and reason:find("@Beta",1,true)~=nil,"Host waits for every configured Member to Ready")
    packet.members[3].ready=true
    check(rules.coopGroupLobbyDecision("Host",1,members,packet,0,100,false)=="ready","Host readies after all Members")
    packet.members[3].slot=2
    local dupAction,dupReason=rules.coopGroupLobbyDecision("Host",1,members,packet,0,100,false)
    check(dupAction=="wait" and dupReason:find("distinct group raid slots",1,true)~=nil,"duplicate group slots delay Ready")
    packet.members[3].slot=3;packet.endsAt=102;table.remove(packet.members,3)
    local leaveAction,leaveReason=rules.coopGroupLobbyDecision("Host",1,members,packet,0,100,true)
    check(leaveAction=="leave" and leaveReason:find("@Beta",1,true)~=nil,"missing Member near lobby timeout leaves with name")
    local started=rules.coopGroupLobbyDecision("Host",1,members,{finished=true,members={}},0,100,true)
    check(started=="started","battle transition still reports started")
    check(rules.coopGroupLobbyDecision("Off",1,{},nil,0,100,false)=="ready" and rules.coopGroupLobbyDecision("Host",1,{},packet,0,100,false)=="wait","solo ready and empty Host roster waits")

    -- Atomic roster apply runtime.
    local applyParts={}
    for _,name in ipairs({"coopUsernameValid","normalizeCoopMembers","parseCoopNames","coopTargetList","coopLabel","coopInputText","coopReset","coopApplyPartner"}) do table.insert(applyParts,extract(name)) end
    local applyFactory=assert(loadstring([[return function(ctx)
        local active,travelling=true,ctx.travelling==true
        local opt=ctx.opt
        local c={generation=0}
        c.inputUI={Set=function(_,value) ctx.inputSet=value end}
        local trainers={coop=c}
        local player={UserId=123,GetAttribute=function(_,key) return ctx.attrs and ctx.attrs[key] end}
        local Players={GetUserIdFromNameAsync=function(_,name)
            ctx.lookups+=1
            local value=ctx.ids and ctx.ids[name:lower()]
            if value=="hang" then coroutine.yield() end
            if value=="throw" then error("lookup failed") end
            return value
        end}
        local function inBattle() return ctx.battle==true end
        local function notify(message) ctx.notice=message end
        local file
        local http={JSONEncode=function(_,value) return value end,JSONDecode=function(_,value) return value end}
        local function readfile() return file end
        local function saveConfig()
            ctx.saves+=1
            if ctx.saveFails then error("disk full") end
            local snapshot={coopRole=opt.coopRole,coopPeerId=opt.coopPeerId,coopPeerName=opt.coopPeerName,coopMembers={}}
            for index,member in ipairs(opt.coopMembers or {}) do snapshot.coopMembers[index]={id=member.id,name=member.name} end
            if ctx.saveMismatch then snapshot.coopPeerName="Wrong" end
            file=snapshot
        end
        local queue,current={},nil
        local task={}
        task.spawn=function(fn) table.insert(queue,coroutine.create(fn)) end
        task.wait=function(seconds) ctx.now+=seconds;table.insert(queue,current);coroutine.yield() end
        local os={clock=function() return ctx.now end}
        trainers.coopNote=function(message) c.message=message;ctx.message=message end
        ]]..table.concat(applyParts,"\n")..[[
        function ctx.run()
            local guard=0
            while #queue>0 do
                guard+=1;assert(guard<200000,"unbounded roster lookup scheduler")
                local co=table.remove(queue,1);current=co
                local ok,err=coroutine.resume(co);assert(ok,err)
            end
        end
        return trainers,opt
    end]]))()

    local function applySetup(overrides)
        local ctx={now=0,lookups=0,saves=0,ids={alpha=2,beta=3,gamma=4,hostuser=10}}
        local base={coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers={{id=2,name="Alpha"},{id=3,name="Beta"}}}
        local opt=table.clone(base);opt.coopMembers=table.clone(base.coopMembers)
        for _,member in ipairs(opt.coopMembers) do end
        ctx.opt=opt;ctx.attrs={}
        for key,value in pairs(overrides or {}) do ctx[key]=value end
        local t,resultOpt=applyFactory(ctx)
        return ctx,t,resultOpt
    end
    local ctx,t,opt=applySetup()
    t.coopApplyPartner("Gamma, Alpha, Beta");ctx.run()
    check(opt.coopRole=="Host" and #opt.coopMembers==3 and opt.coopMembers[1].name=="Gamma" and opt.coopMembers[3].name=="Beta","Host apply saves resolved roster in entered order")
    check(opt.coopPeerId==4 and opt.coopPeerName=="Gamma" and ctx.saves==1 and ctx.inputSet=="Gamma, Alpha, Beta","Host apply mirrors first Member and syncs input")
    check(ctx.message:find("Host roster saved • Host @Gamma, @Alpha, @Beta",1,true)~=nil and t.coop.applyRequest==nil and t.coop.resolving==nil,"successful apply clears resolving state and reports full label")
    t.coopReset()
    check(t.coop.applyRequest==nil and t.coop.resolving==nil and t.coop.target==nil,"coopReset clears pending apply state")

    ctx,t,opt=applySetup();opt.coopRole="Member";opt.coopMembers={};t.coopApplyPartner("HostUser");ctx.run()
    check(opt.coopRole=="Member" and #opt.coopMembers==0 and opt.coopPeerId==10 and opt.coopPeerName=="HostUser","Member apply stores only the Host target")
    check(ctx.inputSet=="HostUser" and ctx.message:find("Partner @HostUser • 10",1,true)~=nil,"Member apply syncs input and reports Host lookup")

    ctx,t,opt=applySetup();opt.coopRole="Member";opt.coopMembers={};t.coopApplyPartner("HostUser, Beta, Gamma");ctx.run()
    check(opt.coopPeerId==10 and #opt.coopMembers==2 and opt.coopMembers[1].id==3 and opt.coopMembers[2].id==4,"Member apply stores Host separately and every other Member")
    check(ctx.inputSet=="HostUser, Beta, Gamma" and ctx.saves==1,"Member full roster saves and reads back atomically")

    ctx,t,opt=applySetup{ids={alpha=2,beta=2}}
    t.coopApplyPartner("Alpha, Beta");ctx.run()
    check(opt.coopRole=="Host" and opt.coopPeerId==2 and opt.coopPeerName=="Alpha" and #opt.coopMembers==2 and opt.coopMembers[2].name=="Beta","duplicate account lookup rolls back entire roster")
    check(ctx.inputSet=="Alpha, Beta" and ctx.notice:find("Duplicate Roblox account",1,true)~=nil,"duplicate account failure restores prior input and notifies")

    ctx,t,opt=applySetup{ids={alpha=123}}
    t.coopApplyPartner("Alpha");ctx.run()
    check(opt.coopPeerId==2 and #opt.coopMembers==2 and ctx.inputSet=="Alpha, Beta" and ctx.notice:find("different Roblox account",1,true)~=nil,"self lookup failure rolls back previous targets")

    ctx,t,opt=applySetup{ids={gamma="throw"}}
    t.coopApplyPartner("Gamma");ctx.run()
    check(opt.coopPeerId==2 and #opt.coopMembers==2 and ctx.inputSet=="Alpha, Beta" and ctx.notice:find("Lookup failed for @Gamma",1,true)~=nil,"lookup error rolls back previous targets")

    ctx,t,opt=applySetup{ids={beta="hang"}}
    t.coopApplyPartner("Beta");ctx.run()
    check(ctx.now>=20 and ctx.now<21 and opt.coopPeerId==2 and #opt.coopMembers==2 and ctx.notice:find("timed out",1,true)~=nil,"20-second lookup deadline rolls back previous targets")

    ctx,t,opt=applySetup();t.coopApplyPartner("Beta, bad-name")
    check(ctx.lookups==0 and opt.coopPeerId==2 and #opt.coopMembers==2 and ctx.inputSet=="Alpha, Beta" and ctx.notice:find("Roblox usernames",1,true)~=nil,"invalid input rejects before any lookup and restores input")

    ctx,t,opt=applySetup();t.coopApplyPartner("Alpha, alpha")
    check(ctx.lookups==0 and opt.coopPeerId==2 and ctx.notice:find("Duplicate username",1,true)~=nil,"duplicate input rejects before lookup")

    ctx,t,opt=applySetup{saveMismatch=true}
    t.coopApplyPartner("Gamma");ctx.run()
    check(opt.coopPeerId==2 and #opt.coopMembers==2 and ctx.inputSet=="Alpha, Beta" and ctx.notice:find("Could not save co-op targets",1,true)~=nil,"save read-back mismatch restores in-memory roster and input")

    ctx,t,opt=applySetup{saveFails=true}
    t.coopApplyPartner("Gamma");ctx.run()
    check(opt.coopPeerId==2 and #opt.coopMembers==2 and ctx.inputSet=="Alpha, Beta","save exception restores in-memory roster")

    local guardCases={
        {name="travelling",setup=function(c,a) end},
        {name="battle",setup=function(c,a) c.battle=true end},
        {name="in raid",setup=function(c,a) c.attrs.InRaid=true end},
        {name="following",setup=function(c,a) a.t.coop.following=true end},
        {name="awaiting gate",setup=function(c,a) a.t.coop.awaitingGate=true end},
        {name="round active",setup=function(c,a) a.t.coop.roundActive=true end},
        {name="pending hop",setup=function(c,a) a.t.hopPending={} end},
        {name="raid drop",setup=function(c,a) a.t.raidDrop={} end},
    }
    for _,case in ipairs(guardCases) do
        local gctx,gt,gopt
        if case.name=="travelling" then gctx,gt,gopt=applySetup{travelling=true} else gctx,gt,gopt=applySetup() end
        local api={t=gt}
        case.setup(gctx,api)
        gt.coopApplyPartner("Gamma")
        check(gctx.lookups==0 and gopt.coopPeerId==2 and #gopt.coopMembers==2 and gctx.inputSet=="Alpha, Beta" and gctx.notice:find("Finish travel, raid or co-op activity",1,true)~=nil,"apply blocked while "..case.name)
    end

    -- UI role/input callbacks and source wiring.
    local uiStart=assert(source:find('    trainers.coop.roleUI=',1,true))
    local uiEnd=assert(source:find('    trainers.coopBind()',uiStart,true))
    local uiCode=source:sub(uiStart,uiEnd-1)
    local uiParts={}
    for _,name in ipairs({"coopUsernameValid","normalizeCoopMembers","coopTargetList","coopSanitizeConfig","coopLabel","coopInputText","coopSwitchRole","coopReset"}) do table.insert(uiParts,extract(name)) end
    local uiFactory=assert(loadstring([[return function(ctx)
        local active=true
        local travelling=ctx.travelling==true
        local opt=ctx.opt
        local trainers={coop={generation=0}}
        local player={UserId=123,GetAttribute=function(_,key) return ctx.attrs and ctx.attrs[key] end}
        local function inBattle() return ctx.battle==true end
        local function notify(message) ctx.notice=message end
        local function saveConfig() ctx.saves+=1 end
        local function button(_,title,_,callback) ctx.buttons[title]=callback end
        local task={defer=function(fn) ctx.deferred=fn end}
        local page={
            Dropdown=function(_,options)
                local widget={Value=options.Value,callback=options.Callback}
                widget.Select=function(_,value) widget.callback(value);ctx.restored=value end
                ctx.roleWidget=widget
                return widget
            end,
            Input=function(_,options)
                local widget={Value=options.Value,callback=options.Callback}
                widget.Set=function(_,value) widget.Value=value;ctx.inputSet=value end
                widget.Run=function(value) widget.callback(value) end
                ctx.inputWidget=widget
                return widget
            end,
            Paragraph=function(_,options) ctx.paragraph=options end,
        }
        trainers.statusChannel=function(key,desc) ctx.channelDesc=desc;return {SetDesc=function(_,value) ctx.channelDesc=value end} end
        trainers.coopNote=function(message) trainers.coop.message=message;ctx.note=message end
        trainers.coopApplyPartner=function(text) ctx.applied=text end
        ]]..table.concat(uiParts,"\n")..'\n'..uiCode..[[
        ctx.setTravelling=function(value) travelling=value end
        return trainers,opt
    end]]))()
    local function uiSetup(opt,travelling)
        local ctx={opt=opt,attrs={},buttons={},saves=0,travelling=travelling}
        local t,resultOpt=uiFactory(ctx)
        return ctx,t,resultOpt
    end
    local uiHost={coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers={{id=2,name="Alpha"},{id=3,name="Beta"}}}
    local uctx,ut,uopt=uiSetup(uiHost,false)
    check(uctx.roleWidget.Value=="Host" and uctx.inputWidget.Value=="Alpha, Beta","UI initializes role dropdown and comma-separated roster input")
    check(uctx.channelDesc:find("Host @Alpha, @Beta",1,true)~=nil and uctx.paragraph.Desc:find("every configured Member",1,true)~=nil,"status channel and timing note mention full roster")
    uctx.inputWidget.Run("Gamma, Beta")
    check(ut.coop.candidate=="Gamma, Beta","input callback stages edited usernames")
    uctx.buttons["Apply Raid Partners"]()
    check(uctx.applied=="Gamma, Beta","Apply button passes staged text to roster apply")
    local travelCtx,travelT,travelOpt=uiSetup(uiHost,true)
    travelCtx.roleWidget.Select(travelCtx.roleWidget,"Off")
    check(travelOpt.coopRole=="Host" and #travelOpt.coopMembers==2 and travelCtx.saves==0 and travelCtx.note==nil and travelCtx.notice:find("Finish travel",1,true)~=nil,"role change rejected during travel")
    check(type(travelCtx.deferred)=="function","rejected role change defers restoring dropdown selection")
    travelCtx.deferred()
    check(travelCtx.restored=="Host" and travelOpt.coopRole=="Host","deferred dropdown restore keeps current role")
    for _,flag in ipairs({"following","awaitingGate","roundActive","resolving","applyRequest"}) do
        local gctx,gt,gopt=uiSetup({coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers=table.clone(uiHost.coopMembers)},false)
        gt.coop[flag]=flag=="applyRequest" and {} or true
        gctx.roleWidget.Select(gctx.roleWidget,"Member")
        check(gopt.coopRole=="Host" and #gopt.coopMembers==2 and gctx.saves==0 and gctx.notice:find("Finish travel, raid, link-follow or name lookup",1,true)~=nil,"role change rejected during "..flag)
    end
    local hopCtx,hopT,hopOpt=uiSetup({coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers=table.clone(uiHost.coopMembers)},false)
    hopT.hopPending={}
    hopCtx.roleWidget.Select(hopCtx.roleWidget,"Member")
    check(hopOpt.coopRole=="Host" and hopOpt.coopPeerId==2 and hopCtx.saves==0,"role change rejected during pending hop")
    local switchCtx,switchT,switchOpt=uiSetup({coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers=table.clone(uiHost.coopMembers)},false)
    switchCtx.inputWidget.Run("Gamma")
    switchCtx.roleWidget.Select(switchCtx.roleWidget,"Member")
    check(switchOpt.coopRole=="Member" and #switchOpt.coopMembers==0 and switchOpt.coopPeerId==0 and switchOpt.coopPeerName=="" and switchCtx.saves==1,"allowed role switch clears targets through pure helper")
    check(switchCtx.inputSet=="" and switchT.coop.candidate=="" and switchCtx.note:find("Member role selected",1,true)~=nil,"role switch syncs input field and status note")
    switchCtx.roleWidget.Select(switchCtx.roleWidget,"Off")
    check(switchOpt.coopRole=="Off" and switchCtx.saves==2 and switchCtx.note=="Co-op disabled","role switch Off disables co-op and saves")
    local saveBefore=switchCtx.saves
    switchCtx.roleWidget.Select(switchCtx.roleWidget,"Off")
    check(switchCtx.saves==saveBefore,"selecting the current role is a no-op")
    local memberCtx,memberT,memberOpt=uiSetup({coopRole="Member",coopPeerId=9,coopPeerName="HostPal",coopMembers={}},false)
    check(memberCtx.inputWidget.Value=="HostPal" and memberCtx.channelDesc:find("Member @HostPal",1,true)~=nil,"Member UI shows Host username")

    -- Runtime Host waiting for every Member and multi-Member lobby readiness.
    local runtimeParts={}
    for _,name in ipairs({"coopUsernameValid","normalizeCoopMembers","coopTargetList","coopLabel","coopLobbyDecision","coopTargets","coopConfigured","coopSignature","coopReset","coopReadyState","coopNote","coopBusyNote","coopTick"}) do table.insert(runtimeParts,extract(name)) end
    local runtimeFactory=assert(loadstring([[return function(ctx)
        local opt=ctx.opt
        local active,paused,travelling=true,false,false
        local status=nil
        local player={UserId=1,GetAttribute=function(_,key) return ctx.own[key] end}
        local Players={GetPlayerByUserId=function(_,id) return ctx.present[id] end}
        local world={GetServerTimeNow=function() return ctx.now end}
        local os={clock=function() return ctx.now end}
        local function inBattle() return ctx.battle==true end
        local function say(message) ctx.status=message end
        local trainers={coop={generation=0},hunt={}}
        ]]..table.concat(runtimeParts,"\n")..[[
        trainers.coopBind=function() end
        trainers.coopPollLink=function() end
        trainers.coopPollFriend=function() end
        trainers.coopFollowChoice=function() return nil end
        trainers.coopFollow=function() ctx.follows+=1 end
        trainers.coopLeave=function(reason) ctx.leaves+=1;ctx.leaveReason=reason end
        trainers.coopGroupPresent=function(role,targets,lookup) return ctx.rules.coopGroupPresent(role,targets,lookup) end
        trainers.coopGroupSettled=function(role,targets,lookup) return ctx.rules.coopGroupSettled(role,targets,lookup) end
        trainers.coopGroupLobbyDecision=function(...) return ctx.rules.coopGroupLobbyDecision(...) end
        trainers.coopLabel=function(config) return ctx.rules.coopLabel(config) end
        return trainers,opt
    end]]))()
    local function runtimeSetup()
        local opt={coopRole="Host",coopPeerId=2,coopPeerName="Alpha",coopMembers={{id=2,name="Alpha"},{id=3,name="Beta"}},huntGiant=true}
        local rctx={rules=rules,opt=opt,own={},present={},now=100,follows=0,leaves=0}
        local rt=runtimeFactory(rctx)
        return rctx,rt,opt
    end
    local rctx,rt,ropt=runtimeSetup()
    rctx.present[2]=player(false)
    check(rt.coopTick()==true and rt.coop.message:find("Waiting for @Beta to join this server",1,true)~=nil,"Host waits while any configured Member is absent")
    rctx.present[3]=player(true)
    check(rt.coopTick()==true and rt.coop.message:find("Waiting for @Beta • InBattle",1,true)~=nil,"Host waits while a Member is still busy")
    check(rt.coopTick()==true and rt.coop.message:find("Waiting for @Beta",1,true)~=nil,"repeated ticks keep the same waiting message")
    rctx.present[3]={GetAttribute=function(_,key)return key=="InRaid" end}
    check(not rt.coopBusyNote(rt.coopTargets()) and not rt.coop.busyNote,"status refresh clears stale battle wait without a hunt tick")
    check(rt.coopTick()==false and rt.coop.message:find("Together in server • Host @Alpha, @Beta",1,true)~=nil,"Host can join a teammate already waiting in the lobby")
    rt.coop.roundActive=true
    check(rt.coopTick() and rt.coop.message:find("@Beta • InRaid",1,true),"post-round still waits for raid cleanup")
    rt.coop.roundActive=true;rctx.present[3]=player(true)
    check(rt.coopTick()==true and rt.coop.roundActive==true and rt.coop.message:find("@Beta",1,true)~=nil,"round barrier waits for the busy Member by name")
    rctx.present[3]=player(false)
    check(rt.coopTick()==false and rt.coop.roundActive==nil and rctx.leaves==0,"round barrier releases after the whole group settles")
    local readyPacket={endsAt=130,members={
        {userId=1,slot=1,ready=true,leadSpecies=101},
        {userId=2,slot=2,ready=true,leadSpecies=101},
        {userId=3,slot=3,ready=false,leadSpecies=101},
    }}
    rt.coop.packet=readyPacket;rt.coop.packetAt=100
    local decision,reason=rt.coopReadyState(false)
    check(decision=="wait" and reason:find("@Beta",1,true)~=nil,"Ready gate waits for every Member")
    readyPacket.members[3].ready=true
    check(rt.coopReadyState(false)=="ready","Ready gate unlocks once every Member is ready")
    readyPacket.members[3].slot=2
    local slotDecision,slotReason=rt.coopReadyState(false)
    check(slotDecision=="wait" and slotReason:find("distinct group raid slots",1,true)~=nil,"Ready gate rejects duplicate group slots")
    readyPacket.members[3].slot=3;readyPacket.endsAt=102;table.remove(readyPacket.members,3)
    local missingDecision,missingReason=rt.coopReadyState(false)
    check(missingDecision=="leave" and missingReason:find("@Beta",1,true)~=nil,"missing Member near lobby timeout triggers leave")
    rt.coop.resolving=rctx.now
    check(select(1,rt.coopReadyState(false))=="wait","Ready gate waits while roster lookup is resolving")
    rt.coop.resolving=nil
    rt.coop.applyRequest={}
    check(select(1,rt.coopReadyState(false))=="wait","Ready gate waits while apply request is in flight")
    rt.coop.applyRequest=nil
    ropt.coopRole="Member";ropt.coopPeerId=2;ropt.coopPeerName="Alpha";ropt.coopMembers={{id=3,name="Beta"}}
    rctx.present[3]=nil
    check(rt.coopTick()==true and rt.coop.message:find("@Beta",1,true)~=nil and rctx.follows==0,"Member waits for other named Member without following a Host already in this server")
    rctx.present[3]=player(false)
    check(rt.coopTick()==false,"Member can enter a lobby once all named teammates are in this server")

    -- Status, load migration and hop wiring.
    local envStart=assert(source:find('env.AquaAnimonStatus=function()',1,true))
    local envBody=source:sub(envStart,assert(source:find('\nend',envStart,true))+3)
    check(envBody:find('coopPeer=opt.coopPeerName',1,true)~=nil and envBody:find('coopLabel=trainers.coopLabel(opt)',1,true)~=nil,"status endpoint keeps coopPeer and exposes coopLabel")
    check(envBody:find('coopMembers=coopMembers',1,true)~=nil and envBody:find('coopMemberCount=#coopMembers',1,true)~=nil,"status endpoint exposes resolved roster and count")
    check(source:find('opt.coopRole,opt.coopPeerId,opt.coopPeerName,opt.coopMembers=data.coopRole,data.coopPeerId,data.coopPeerName,data.coopMembers',1,true)~=nil,"config load copies raw co-op fields before sanitizing")
    check(source:find('local coopClean=trainers.coopSanitizeConfig(opt,player.UserId)',1,true)~=nil,"config load sanitizes roster fail-closed")
    local hopCode=extract('hop')
    check(hopCode:find('trainers.coopGroupHopAllowed(opt.coopRole,targets,Players,auto)',1,true)~=nil,"hop checks full group presence and busy state")
    check(hopCode:find('trainers.coopRequiredSlots(opt)',1,true)~=nil and hopCode:find('trainers.coopGroupHopAllowed(opt.coopRole,trainers.coopTargets(),Players,auto)',1,true)~=nil,"hop reserves slots and revalidates group before teleport")
    for _,name in ipairs({"pawnResumeFarm","pawnPurchase","pawnIdle","presentRestore","presentVisit","presentIdle"}) do
        check(extract(name):find('coopGroupSettled',1,true)~=nil,name.." respects full-group settled state")
    end
    return {passed=checks}
end

