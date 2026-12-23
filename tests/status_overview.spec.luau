return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local status,paused=ctx.status,ctx.paused
        local opt,recovery=ctx.opt,ctx.recovery
        local trainers={statusBoard={fields={},times={}},hunt=ctx.hunt,coop=ctx.coop,pawn=ctx.pawn}
        local os={clock=function() return ctx.now end}
        local player={GetAttribute=function(_,key) return ctx.attrs[key] end}
        local world={GetAttribute=function(_,key) return ctx.worldAttrs[key] end,FindFirstChild=function(_,key) return ctx.worldObjects[key] end}
        local rs={FindFirstChild=function(_,key) return ctx.assets[key] end}
        local game={GetService=function() return rs end}
        local drops={presentSummary=function() return ctx.presents end}
        ]]..extract('coopUsernameValid')..'\n'..extract('normalizeCoopMembers')..'\n'..extract('coopTargetList')..'\n'..extract('coopLabel')..'\n'..extract('statusChannel')..'\n'..extract('formatStatusBoard')..'\n'..extract('statusRefresh')..[[
        trainers.statusBoard.activityUI={SetDesc=function(_,value) ctx.activity=value end}
        trainers.statusBoard.eventsUI={SetDesc=function(_,value) ctx.events=value end}
        return trainers
    end]]))()
    local function context()
        return {now=100,status='Pawn Shop • processing stock',paused=false,opt={coopRole='Host',coopPeerId=555,coopPeerName='Partner',huntKrampus=true,pawnAuto=true},
            recovery={},hunt={message='Checking Krampus'},coop={message='Together in server'},pawn={busy=true,message='Buying selected stock'},
            attrs={CurrentMap='Map(Christmas)'},worldAttrs={},worldObjects={},assets={},presents='Christmas Presents: 3 collectible / 11 loaded spots'}
    end
    local ctx=context();local t=factory(ctx)
    local channel=t.statusChannel('hunt','Idle')
    check(t.statusBoard.fields.hunt=='Idle','status adapters store initial values without creating another widget')
    channel:SetDesc('Checking Krampus');ctx.now=120;channel:SetDesc('Checking Krampus')
    check(t.statusBoard.times.hunt==100,'repeated ticks do not make an unchanged hunt note look fresh')
    t.statusRefresh()
    check(ctx.activity:find('Now: Buying selected stock',1,true)~=nil,'current active shop operation takes precedence over a stale hunt note')
    check(ctx.activity:find('Co-op: Host @Partner • Together in server',1,true)~=nil,'co-op role, partner and state share the same panel')
    local multi=context()
    multi.opt.coopMembers={{id=555,name='Partner'},{id=556,name='Buddy'},{id=557,name='Pal'}}
    multi.opt.coopPeerId=555;multi.opt.coopPeerName='Partner'
    local multiUi=factory(multi);multiUi.statusRefresh()
    check(multi.activity:find('Co-op: Host @Partner, @Buddy, @Pal • Together in server',1,true)~=nil,'overview lists every configured Member and the shared state')
    check(multiUi.statusBoard.snapshot.coop:find('Host @Partner, @Buddy, @Pal',1,true)~=nil,'status snapshot carries the full roster label')
    check(ctx.activity:find('Hunt note: Checking Krampus (20s ago)',1,true)~=nil,'older subsystem note is explicitly aged, not presented as a current blocker')
    check(ctx.events:find('3 collectible / 11 loaded spots',1,true)~=nil,'current gifts appear beside world and boss states')
    check(ctx.events:find('Snowfall (Route 1): not observed',1,true)~=nil,'missing replicated event is not claimed active')
    check(t.statusBoard.snapshot.activity=='Buying selected stock','diagnostic snapshot matches visible current activity')
    ctx.assets.SnowfallEventAssets=true;ctx.assets.SantaEventAssets=true
    ctx.worldAttrs.ActiveEvent='Death Note';ctx.worldObjects.StarEventFX=true
    t.statusRefresh()
    check(ctx.events:find('Snowfall (Route 1): observed',1,true)~=nil and ctx.events:find('Santa Flyover: observed',1,true)~=nil,'verified native assets show Christmas events')
    check(ctx.events:find('Death Note: observed',1,true)~=nil and ctx.events:find('Comet Shower: observed',1,true)~=nil,'world event ID and native FX use existing event detectors')
    ctx.opt.coopRole='Off';ctx.opt.huntKrampus=false;ctx.opt.pawnAuto=false;ctx.pawn.busy=false
    t.statusRefresh()
    check(ctx.activity:find('Co-op: Off',1,true)~=nil and ctx.activity:find('Together in server',1,true)==nil,'disabled co-op hides stale partner messages')
    check(ctx.activity:find('Hunt note: Off',1,true)~=nil and ctx.activity:find('Checking Krampus',1,true)==nil,'disabled hunts hide stale hunt messages')
    check(ctx.activity:find('Shop note:',1,true)==nil,'disabled inactive shop does not clutter the status card')
    ctx=context();ctx.paused=true;t=factory(ctx);t.statusRefresh()
    check(ctx.activity:find('Now: Paused • F8 to resume',1,true)~=nil,'pause is always the primary visible state')
    ctx=context();ctx.recovery={running=true,phase='Raid Heal • walking to nurse'};t=factory(ctx);t.statusRefresh()
    check(ctx.activity:find('Now: Raid Heal • walking to nurse',1,true)~=nil,'running heal overrides checking-team or shop notes')
    ctx.recovery.running=false;ctx.recovery.retry={at=105};t.statusRefresh()
    check(ctx.activity:find('retry in 5s',1,true)~=nil,'recovery retry countdown is visible in the same card')
    check(not extract('statusRefresh'):find('InvokeServer',1,true),'overview rendering never polls inventory or invokes game remotes')
    local overview=assert(source:find('Title="Overview"',1,true))
    check(overview<assert(source:find('Title="Farming"',overview,true)),'Overview is the first content tab')
    for _,title in ipairs({'Hunt status','Co-op status','Pawn Shop status'}) do
        check(not source:find('Paragraph({Title="'..title..'"',1,true),'remove scattered duplicate status card: '..title)
    end
    check(source:find('trainers.coop.ui=trainers.statusChannel("coop"',1,true)~=nil,'co-op writers route into central state')
    check(source:find('p.ui=trainers.statusChannel("shop"',1,true)~=nil,'shop writers route into central state')
    check(source:find('local info=trainers.statusChannel("hunt"',1,true)~=nil,'healing/hunt writers route into central state')
    check(source:find('pcall(trainers.statusRefresh)',1,true)~=nil,'status refresh errors cannot abort farming')
    return {passed=checks}
end
