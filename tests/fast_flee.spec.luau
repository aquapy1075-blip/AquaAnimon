return function(source)
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local code=''
    for _,name in ipairs({'fastFleeEnabled','fastFleeMark','fastFleeReady','restoreFastFleeVisuals','fastFleeRecall','fastFleeBlink','restoreFastFlee'}) do code..=extract(name)..'\n' end
    local factory=assert(loadstring([[return function(ctx)
        local active=true
        local paused=false
        local opt={fastBattle=true,farm=true}
        local trainers={on=false,hunt={}}
        local pg={}
        local player={UserId=7,Character={},GetAttribute=function(_,key) return ctx.attrs[key] end}
        local os={clock=function() return ctx.clock end}
        local task={spawn=function(callback) ctx.callbacks+=1;callback() end}
    ]]..code..[[
        local actor={}
        trainers.fastFleeActor=function() return actor end
        local function model(owner)
            local part={Parent=true,LocalTransparencyModifier=.2,IsA=function(_,class) return class=='BasePart' end}
            local m={Parent=true,attrs={BattleOwner=owner},part=part}
            function m:IsA(class) return class=='Model' end
            function m:GetAttribute(key) return self.attrs[key] end
            function m:SetAttribute(key,value) self.attrs[key]=value end
            function m:GetDescendants() return {part} end
            return m
        end
        local function original(...) ctx.original+=1;ctx.args=table.pack(...);return 'native',42 end
        return {t=trainers,opt=opt,player=player,pg=pg,actor=actor,model=model,original=original,
            pause=function(value) paused=value end,active=function(value) active=value end}
    end]]))()
    local checks=0
    local function check(v,message) checks+=1;assert(v,message) end
    local function setup()
        local ctx={attrs={BattleKind='wild',CurrentMap='Island',BattleActivityAt=1},clock=10,callbacks=0,original=0,completed=0}
        return ctx,factory(ctx)
    end
    local ctx,api=setup()
    local m=api.model(7)
    local context={model=m,holder=api.actor,onDone=function() ctx.completed+=1 end}
    local a,b=api.t.fastFleeRecall(api.original,context,'tail')
    check(a=='native' and b==42 and ctx.args[2]=='tail','before server confirmation native call and return tuple are unchanged')
    check(not m.attrs.Recalled and ctx.completed==0,'no early recall or callback from an unconfirmed Run click')
    for _,result in ipairs({'win','lose','catch','raid_win','failed','Run'}) do
        api.t.fastFleeMark(result)
        check(not api.t.fastFleeReady(),'only exact server run result enables visual shortening')
    end
    api.t.fastFleeMark('run')
    check(api.t.fastFleeReady(),'server confirms a normal wild escape')
    api.t.fastFleeRecall(api.original,context)
    check(ctx.original==1 and ctx.completed==1 and ctx.callbacks==1,'fast recall delivers native completion once without running long animation')
    check(m.attrs.Recalled and m.part.LocalTransparencyModifier==1,'native recalled marker and local-only hiding')
    check(m.Parent and m.part.Parent,'server-owned model and parts are never destroyed')
    api.t.fastFleeBlink(api.original,api.pg,.4,true)
    check(ctx.args[2]==.05 and ctx.args[3]==true,'close duration shortens with optional native flags preserved')
    api.t.fastFleeBlink(api.original,api.pg,.5)
    check(ctx.args[2]==.05,'open duration shortens too')
    api.t.fastFleeBlink(api.original,{},.5)
    check(ctx.args[2]==.5,'other screen contexts are untouched')
    api.t.fastFleeBlink(api.original,api.pg,0)
    check(ctx.args[2]==0,'already instant calls stay instant')
    api.t.restoreFastFleeVisuals()
    check(m.attrs.Recalled==nil and m.part.LocalTransparencyModifier==.2,'unload/new battle restores prior visual state')
    for _,key in ipairs({'fastBattle','farm'}) do
        api.opt[key]=false
        check(not api.t.fastFleeReady(),'toggle off restores native behavior immediately: '..key)
        api.opt[key]=true
    end
    for _,key in ipairs({'on','eventFight','raidDrop'}) do
        api.t[key]=true;check(not api.t.fastFleeReady(),'other automation excluded: '..key);api.t[key]=nil
    end
    api.t.hunt.session={};check(not api.t.fastFleeReady(),'boss hunt excluded');api.t.hunt.session=nil
    api.opt.sideQuest=true;check(not api.t.fastFleeReady(),'story excluded');api.opt.sideQuest=nil
    for _,key in ipairs({'InRaid','InTrainerBattle','WarChiefBattle','DeathGodBattle','FullMetalBattle','CuatroEspadaBattle','WingsOfDarknessBattle','BlackSwordsmanBattle'}) do
        ctx.attrs[key]=true;check(not api.t.fastFleeReady(),'special battle excluded: '..key);ctx.attrs[key]=nil
    end
    api.pause(true);check(not api.t.fastFleeReady(),'pause disables');api.pause(false)
    api.active(false);check(not api.t.fastFleeReady(),'unload disables');api.active(true)
    ctx.clock=22;check(not api.t.fastFleeReady(),'stale escape expires');ctx.clock=10
    ctx.attrs.BattleActivityAt=2
    check(api.t.fastFleeReady(),'native end acknowledgement may update activity timestamp without starting another battle')
    api.t.fastFleeGeneration=1;check(not api.t.fastFleeReady(),'new battle generation invalidates receipt');api.t.fastFleeGeneration=nil
    for _,key in ipairs({'CurrentMap'}) do
        local old=ctx.attrs[key];ctx.attrs[key]='changed';check(not api.t.fastFleeReady(),'new map/battle invalidates receipt');ctx.attrs[key]=old
    end
    ctx.attrs.BattleIntroPending=true;check(not api.t.fastFleeReady(),'next intro is never treated as an outro');ctx.attrs.BattleIntroPending=nil
    local character=api.player.Character;api.player.Character={};check(not api.t.fastFleeReady(),'respawn invalidates receipt');api.player.Character=character
    local foreign=api.model(8)
    api.t.fastFleeRecall(api.original,{model=foreign,holder=api.actor,onDone=context.onDone})
    check(not foreign.attrs.Recalled,'foreign models untouched')
    local follower=api.model(7)
    api.t.fastFleeRecall(api.original,{model=follower,holder={},onDone=context.onDone})
    check(not follower.attrs.Recalled,'overworld follower recalls untouched')
    for _,kind in ipairs({'trainer','raid','story','unknown','horde'}) do
        ctx.attrs.BattleKind=kind;api.t.fastFleeMark('run')
        check(api.t.fastFleeReady()==(kind=='horde'),'only confirmed wild/horde escape is eligible')
    end
    ctx.attrs.BattleKind=nil;api.t.fastFleeMark('run');check(not api.t.fastFleeReady(),'unknown encounter type falls back')
    local native=function() end
    local own=function() end
    local later=function() end
    local module={play=own,open=later}
    local disconnected=0
    api.t.fastFleeBindings={{module=module,key='play',wrapper=own,original=native},{module=module,key='open',wrapper=own,original=native}}
    api.t.fastFleeConnections={{Disconnect=function() disconnected+=1 end}}
    api.t.restoreFastFlee()
    check(module.play==native and module.open==later,'restore only wrappers still owned by this controller')
    check(disconnected==1 and api.t.fastFleeBindings==nil,'listeners and bindings are cleared')
    check(not code:find('FireServer',1,true) and not code:find('InBattle",false',1,true),'visual adapter never sends acknowledgements or forces battle state')
    return {passed=checks}
end
