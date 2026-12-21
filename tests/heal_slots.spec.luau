return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function recovery.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local function extractTrainers(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    -- Pure slot normalization -------------------------------------------------
    local normalize=assert(loadstring('local trainers={}\n'..extractTrainers('normalizeHealSlots')..'\nreturn trainers.normalizeHealSlots'))()
    local function same(list,expected,label)
        check(#list==#expected,label..' length')
        for i=1,#expected do check(list[i]==expected[i],label..' order') end
    end
    same(normalize(nil,3),{3},'old single-slot config migrates to a one-slot selection')
    same(normalize({},1),{1},'missing key falls back to legacy slot')
    same(normalize({3,1,5}),{1,3,5},'selected slots normalize ascending regardless of click order')
    same(normalize({1,1,2}),{1,2},'duplicate live slots are deduplicated')
    same(normalize({'2',4}),{4},'non-numeric live entries are ignored')
    same(normalize({0,6},2),{2},'out-of-range live entries fall back rather than crash')
    same(normalize({0,6},nil),{1},'invalid legacy slot clamps to slot 1')
    same(normalize({2.5},4),{4},'fractional live slot is rejected')
    same(normalize(nil,'bad'),{1},'non-numeric legacy slot falls back to 1')

    -- Shared per-test environment --------------------------------------------
    local function build(ctx)
        ctx=ctx or {}
        local trainerHelpers=extractTrainers('normalizeHealSlots')
        local body=extract('slots')..'\n'..extract('slotKey')..'\n'..extract('selectSlots')..'\n'..extract('enabled')..'\n'
            ..extract('power')..'\n'..extract('needs')..'\n'..extract('selectedNeeds')..'\n'..extract('checkParty')..'\n'
            ..extract('activeSlot')..'\n'..extract('preflight')..'\n'..extract('watch')
        local code=[[return function(ctx)
            local trainers={on=ctx.npc==true,debug=function() end}
            local opt=ctx.opt or {autoHeal=true,battle=true,healSlot=1,healSlots={1}}
            local recovery=ctx.recovery or {home=nil,last=nil,pending=false,locked=false,swap=false,waitUntil=0}
            local active=true
            local function at(x,...)
                for i=1,select('#',...) do
                    if type(x)~='table' then return nil end
                    x=x[select(i,...)]
                end
                return x
            end
            local function visible(x) return x~=nil and x.visible~=false end
            local os={clock=function() return ctx.now or 100 end}
            local player={GetAttribute=function(_,key) return ctx.attrs and ctx.attrs[key] end}
            local function inBattle() return ctx.inBattle==true end
            local function mainUI(name) return ctx.menus and ctx.menus[name] end
            local pg=ctx.pg or {}
            local function battleUI() return ctx.battle end
            local function movePP(v) return v.pp end
            local game={GetService=function(_,name)
                if name=='ReplicatedStorage' then
                    return {Remotes={AniCenterRemotes={AniCenter_GetParty={InvokeServer=function()
                        ctx.invokes=(ctx.invokes or 0)+1
                        return ctx.party
                    end}}}}
                end
                return {}
            end}
            local task={spawn=function(fn) table.insert(ctx.spawned or {},fn) end}
            local function debug() end
            ]]..trainerHelpers..'\n'..body..[[
            return recovery,opt,trainers
        end]]..'\n'
        return assert(loadstring(code))()(ctx)
    end
    local function runSpawned(ctx)
        local list=ctx.spawned or {}
        ctx.spawned={}
        for _,fn in ipairs(list) do fn() end
    end

    -- selectedNeeds and checkParty ------------------------------------------
    local ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,3}}}
    local recovery=build(ctx)
    local party={
        {hp=20, moves={{id='Tackle',power=40,pp=5}}},
        {hp=20, moves={{id='Tackle',power=40,pp=5}}},
        {hp=0, moves={{id='Tackle',power=40,pp=5}}},
    }
    local need,slot=recovery.selectedNeeds(party,{1,3})
    check(need==true and slot==3,'any selected slot at 0 HP triggers healing, reporting the failing slot')
    check(recovery.selectedNeeds(party,{1,2})==false,'unselected fainted slot does not trigger healing')
    check(recovery.selectedNeeds({{hp=20,moves={{id='A',power=40,pp=0}}}},{1})==true,'selected slot with all attack PP empty triggers healing')
    check(recovery.selectedNeeds({{hp=20,moves={{id='A',power=40,pp=3},{id='B',power=0,pp=0}}}},{1})==false,'status-only move does not count as attack PP')
    check(recovery.selectedNeeds({{hp=20,moves={{id='A',power=nil,pp=2}}}},{1})==false,'unknown move power with remaining PP is conservatively fine')
    check(recovery.selectedNeeds({{hp=20,moves={{id='A',power=nil,pp=0}}}},{1})==nil,'unknown move power with empty PP waits for data')
    check(recovery.selectedNeeds({}, {1})==nil,'empty party snapshot is unknown, not healthy')
    check(recovery.selectedNeeds(party,{4})==nil,'slot beyond snapshot is unknown')
    ctx.party=party
    local checked=recovery.checkParty({3})
    check(checked==true,'checkParty invokes the native party snapshot for selected slots')
    ctx.party=nil
    check(recovery.checkParty({1})==nil,'missing party snapshot returns unknown')
    -- preflight --------------------------------------------------------------
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,3}},now=100,party=party,spawned={}}
    recovery=build(ctx)
    check(recovery.preflight()==true,'preflight starts an asynchronous party check for selected slots')
    check(#ctx.spawned==1 and recovery.checking==100,'check runs once per key')
    runSpawned(ctx)
    check(recovery.pending==true and recovery.waitUntil==100.5,'slot 3 fainted sets pending heal from the snapshot')
    check(recovery.checkFailed==false,'known need is not a failed check')
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={3}},now=100,party=party,spawned={}}
    recovery=build(ctx)
    recovery.preflight();runSpawned(ctx)
    check(recovery.pending==true,'changing only selection order still checks current slots')
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,2}},now=100,party={{hp=20,moves={{id='A',power=40,pp=5}}},{hp=20,moves={{id='A',power=40,pp=5}}}},spawned={}}
    recovery=build(ctx)
    recovery.preflight();runSpawned(ctx)
    check(recovery.pending==false and recovery.checkFailed==false,'healthy selected slots do not pending heal')
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1}},now=100,party=nil,spawned={}}
    recovery=build(ctx)
    recovery.preflight();runSpawned(ctx)
    check(recovery.pending==false and recovery.checkFailed==true and recovery.checkAt==104,'unavailable party data fails closed and retries')
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1}},now=100,party=party,spawned={}}
    recovery=build(ctx)
    recovery.preflight()
    recovery.selectSlots({2})
    runSpawned(ctx)
    check(recovery.pending==false and recovery.checkedSlots==nil,'stale in-flight check cannot set pending after the user changes slots')
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,3}},now=100,party=party,spawned={}}
    recovery=build(ctx)
    recovery.preflight();runSpawned(ctx)
    recovery.pending=false
    check(recovery.preflight()==false,'existing pending heal is not duplicated')
    ctx={opt={autoHeal=false,battle=true,healSlot=1,healSlots={1}},now=100,party=party,spawned={}}
    recovery=build(ctx)
    check(recovery.preflight()==false,'preflight respects Auto Heal off')
    -- watch ------------------------------------------------------------------
    local function node(props)
        return setmetatable(props or {},{__index=function(_,key)
            if key=='GetAttribute' then return function(self,attr) return self[attr] end end
        end})
    end
    local function watchCtx(overrides)
        local c={now=100,spawned={},inBattle=true,attrs={}}
        c.menus={PartyV2_Ui={Main={Overview={Card1=node({Species='Alpha'}),Card2=node({Species='Beta'}),Card3=node({Species='Gamma'})}}}}
        c.battle={PlayerPanel={NameLabel={Text='Alpha'},HPNumbers={Text='20 / 20'}},MovePanel={
            Move1=node({MoveId='Tackle',MovePower=40,pp=5}),Move2=node({visible=false})}}
        c.opt={autoHeal=true,battle=true,healSlot=1,healSlots={1}}
        for k,v in pairs(overrides or {}) do c[k]=v end
        return c
    end
    ctx=watchCtx();recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==false and recovery.swap==false,'selected healthy active unit does not request healing')
    ctx=watchCtx();ctx.battle.PlayerPanel.HPNumbers.Text='0 / 20';recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==true,'selected active unit showing 0 HP requests healing')
    ctx=watchCtx({opt={autoHeal=true,battle=true,healSlot=2,healSlots={2}}});ctx.battle.PlayerPanel.HPNumbers.Text='0 / 20';recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==false,'unselected active unit at 0 HP does not request healing')
    ctx=watchCtx();ctx.battle.MovePanel.Move1.pp=0;recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==true and recovery.swap==true,'selected active unit with empty attack PP requests swap heal')
    ctx=watchCtx({opt={autoHeal=true,battle=true,healSlot=2,healSlots={2}}});ctx.battle.MovePanel.Move1.pp=0;recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==false and recovery.swap==false,'unselected active unit with empty PP does not request swap')
    ctx=watchCtx({opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,2}}});ctx.battle.MovePanel.Move1=node({MoveId='Growl',MovePower=0,pp=0});recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==false,'only status moves empty does not count as attack PP exhaustion')
    ctx=watchCtx();ctx.battle.PlayerPanel.NameLabel.Text='Alpha';ctx.menus.PartyV2_Ui.Main.Overview.Card2.Species='Alpha';recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==false and recovery.swap==false,'duplicate species on screen cannot guess which slot is active')
    ctx=watchCtx({pg={Battle={SwapBattle={Main={Overview={
        Card1=node({Fainted=true,SwapIndex=1}),Card2=node({Fainted=false,SwapIndex=2}),Card3=node({Fainted=true,SwapIndex=3}),
    }}}}},opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,2}}});recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==true,'fainted faint-overview card in a selected slot requests healing')
    ctx=watchCtx({pg={Battle={SwapBattle={Main={Overview={
        Card1=node({Fainted=false,SwapIndex=1}),Card2=node({Fainted=false,SwapIndex=2}),Card3=node({Fainted=true,SwapIndex=3}),
    }}}}},opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,2}}});recovery=build(ctx)
    recovery.watch()
    check(recovery.pending==false,'fainted unselected slot does not request healing')
    ctx=watchCtx({party=party,opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,3}}});recovery=build(ctx)
    recovery.watch();runSpawned(ctx)
    check(recovery.pending==true and (ctx.invokes or 0)==1,'battle watch schedules a native party snapshot')
    ctx=watchCtx({party={{hp=0,moves={{id='A',power=40,pp=5}}}},opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,2}}});recovery=build(ctx)
    recovery.watch();runSpawned(ctx)
    check(recovery.pending==true,'party snapshot catches a fainted selected bench slot during battle')
    ctx=watchCtx({attrs={InRaid=true},party=party,opt={autoHeal=true,battle=true,healSlot=1,healSlots={1,2}}});recovery=build(ctx)
    recovery.watch()
    check(#ctx.spawned==0,'raid lobby does not run battle snapshot scheduling')
    ctx=watchCtx({inBattle=false});ctx.recovery=recovery;recovery=build(ctx)
    recovery.battleCheck='x';recovery.watch()
    check(recovery.swap==false and recovery.battleCheck==nil,'outside battle clears battle snapshot ownership')

    -- selectSlots resets caches but not an active visit ----------------------
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1}}}
    recovery=build(ctx)
    recovery.pending=true;recovery.checkFailed=true;recovery.checkedSlots='1';recovery.battleCheck={};recovery.battleSlots='1';recovery.battleCheckAt=99
    recovery.selectSlots({2,4})
    check(recovery.checkedSlots==nil and recovery.battleCheck==nil and recovery.battleSlots==nil and recovery.checkFailed==nil,'slot selection invalidates cached checks')
    check(ctx.opt.healSlot==2 and #ctx.opt.healSlots==2 and ctx.opt.healSlots[2]==4,'legacy field mirrors first selected slot for old readers')
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1}}}
    recovery=build(ctx)
    recovery.running=true;recovery.locked=true
    recovery.selectSlots({3,5})
    check(ctx.opt.healSlots[1]==3 and ctx.opt.healSlots[2]==5,'changing slots while a heal visit runs is stored without touching visit state')
    ctx={opt={autoHeal=true,battle=true,healSlot=1,healSlots={1}}}
    recovery=build(ctx)
    recovery.pending=true
    recovery.selectSlots({3})
    check(recovery.pending==false,'changing slots cancels an unstarted pending heal so new slots are re-evaluated')

    -- Config import/export ----------------------------------------------------
    local prepCode={'local trainers={raidBosses={},wild={labels={}}}'}
    for _,name in ipairs({'normalizeHealSlots','buildRaidProfile','normalizeWildModes','normalizeRaidTargets','exportConfigData','prepareConfigImport'}) do
        table.insert(prepCode,extractTrainers(name))
    end
    table.insert(prepCode,'return trainers')
    local helpers=assert(loadstring(table.concat(prepCode,'\n')))()
    local function config()
        return {battle=true,healSlot=1,healSlots={1},coopRole='Off',coopPeerId=0,coopPeerName='',paused=false,
            dropWebhook='private',rollAbilities={},wildModes={},raidTargets={},dropTargets={},
            npcChoices={},targets={},huntVisited={},healLocations={},raidProfiles={},
            pawnAuto=false,pawnMode='Remote',pawnItems={},pawnRarities={},pawnQuantity=1,pawnReserve=0,
            pawnDone={},pawnLedger={},pawnRetryAfter=0}
    end
    local current=config()
    local function docWith(settings)
        local doc=helpers.exportConfigData(config(),123,'v2.2.62')
        doc.settings=settings
        return doc
    end
    local imported=assert(helpers.prepareConfigImport(docWith({healSlot=1,healSlots={3,5}}),current,123))
    check(imported.healSlot==3 and imported.healSlots[1]==3 and imported.healSlots[2]==5,'same-account import restores multiple selected heal slots')
    imported=assert(helpers.prepareConfigImport(docWith({healSlot=4,healSlots={4}}),current,123))
    check(imported.healSlot==4 and imported.healSlots[1]==4,'single-slot selection imports unchanged')
    imported=assert(helpers.prepareConfigImport(docWith({healSlot=4}),current,123))
    check(imported.healSlot==4 and imported.healSlots[1]==4,'older export without healSlots migrates its single slot')
    for _,bad in ipairs({{}, {1,1}, {0}, {6}, {1.5}, {'1'}, {1,7}, {1,2,3,4,5,6}}) do
        check(not helpers.prepareConfigImport(docWith({healSlot=1,healSlots=bad}),current,123),'invalid healSlots import rejected: '..tostring(#bad))
    end
    check(not helpers.prepareConfigImport(docWith({healSlot=1,healSlots=true}),current,123),'non-table healSlots import rejected')
    local exported=helpers.exportConfigData(config(),123,'v2.2.62')
    check(exported.settings.healSlots[1]==1 and exported.settings.healSlots~=current.healSlots,'export clones the slot list without sharing live state')

    -- UI dropdown -------------------------------------------------------------
    local uiStart=assert(source:find('    local labels={"Slot 1","Slot 2","Slot 3","Slot 4","Slot 5"}',1,true))
    local uiEnd=assert(source:find('\n    updating=false\nend',uiStart,true))+24
    local uiCode=assert(source:sub(uiStart,uiEnd-1):gsub('\nend\n?$','\n'))
    local uiFactory=assert(loadstring([[return function(ctx)
        local recovery=ctx.recovery
        local function notify(message) ctx.notice=message end
        local farm={Dropdown=function(_,options)
            local picker={options=options,current=options.Value}
            function picker:Select(value)
                self.current=value
                if ctx.bypassGuard then return end
                options.Callback(value)
            end
            ctx.picker=picker
            return picker
        end}
        ]]..uiCode..[[
        return ctx.picker
    end]]))()
    local picked=nil
    local uiCtx={recovery={slots=function() return {1} end,selectSlots=function(slots) picked=slots end}}
    local picker=uiFactory(uiCtx)
    check(picker.options.Multi==true and picker.options.AllowNone==false,'Auto Heal slot picker allows multiple selections and no empty state')
    check(picker.options.Title=='Auto Heal Slots' and #picker.options.Values==5,'picker lists all five party slots')
    check(picker.options.Value[1]=='Slot 1','picker shows the existing single-slot selection')
    picker.options.Callback({'Slot 1','Slot 3','Slot 5'})
    check(picked and picked[1]==1 and picked[2]==3 and picked[3]==5,'multi-selection converts labels to party slot numbers')
    picked=nil
    picker.options.Callback({'Slot 2','Slot 4'})
    check(picked[1]==2 and picked[2]==4,'replacing the selection uses only currently chosen slots')
    picked=nil;uiCtx.notice=nil
    picker.options.Callback({})
    check(picked==nil and uiCtx.notice~=nil and picker.current[1]=='Slot 1','clearing every slot is refused and the previous visible selection restored')
    picked=nil
    picker.options.Callback('Slot 2')
    check(picked==nil,'malformed non-table selection is ignored')
    check(source:find('toggle(farm,"Auto Heal","autoHeal","Return after battle if ANY selected party slot faints or runs out of attack PP.',1,true)~=nil,'Auto Heal description explains multi-slot semantics')
    check(source:find('slider(farm,"Party Slot","healSlot"',1,true)==nil,'old single-slot slider is removed')
    return {passed=checks}
end
