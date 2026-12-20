return function(source)
    source=source:gsub('\r\n','\n')
    local pieces={}
    for _,name in ipairs({'fastWildIntroAllowed','fastWildIntroEntry','fastWildIntroPlay','restoreFastWildIntro','bindFastWildIntro'}) do
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        table.insert(pieces,source:sub(first,assert(source:find('\nend',first,true))+3))
    end
    local factory=assert(loadstring([[return function(ctx)
        ctx.events={};ctx.clock=0;ctx.attrs={BattleKind='wild'}
        local active,paused=true,false
        local opt={fastBattle=true,farm=true}
        local trainers={hunt={}}
        local player={GetAttribute=function(_,key) return ctx.attrs[key] end}
        local pg={}
        local Enum={CameraType={Scriptable='scriptable'}}
        local Color3={new=function() return 'black' end}
        local os={clock=function() return ctx.clock end}
        local function event(s) table.insert(ctx.events,s) end
        local originals={play=function(_,arg) event('original-play');return 'original',arg end,
            playEntry=function(_,arg) event('original-entry');return 'entry',arg end}
        local wild={play=originals.play,playEntry=originals.playEntry,entryBusy=true}
        local city={play=originals.play}
        local blink={clear=function(value) assert(value==pg);event('blink-clear') end}
        local objects={WildIntroCutscene=wild,CityWildIntro=city,BattleBlink=blink}
        local modules={FindFirstChild=function(_,name) return objects[name] end}
        local game={GetService=function() return {Modules={BattleGuiModules=modules}} end}
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local function require(value) return value end
        ]]..table.concat(pieces,'\n')..[[
        return {t=trainers,opt=opt,wild=wild,city=city,originals=originals,
            pause=function(v) paused=v end,active=function(v) active=v end,
            context=function() return {camera={},character={},overlay={},battleCamCF='home',
                onReveal=function() event('reveal');if ctx.revealError then error('cosmetic error') end end,
                onArrive=function() event('native-arrive');return 'arrived' end} end}
    end]]))()
    local checks=0
    local function check(v,s) checks+=1;assert(v,s) end
    local ctx={};local api=factory(ctx);api.t.bindFastWildIntro()
    check(api.wild.play~=api.originals.play and api.wild.playEntry~=api.originals.playEntry,'install actual wild-entry and reveal adapters, not just waiting camera cancellation')
    local wrapper=api.wild.play;ctx.clock=4;api.t.bindFastWildIntro()
    check(api.wild.play==wrapper and #api.t.fastWildBindings==3,'rebinding never stacks adapters')
    local c=api.context();api.wild.playEntry(c)
    check(not api.wild.entryBusy and c.overlay.BackgroundTransparency==0 and #ctx.events==0,'fast entry completes without starting the flash/alert animation')
    check(api.wild.play(c)=='arrived','fast visual path retains native completion return')
    check(table.concat(ctx.events,',')=='blink-clear,reveal,native-arrive','clear visual cover, reveal enemy, then invoke native handoff exactly once')
    check(c.camera.CFrame=='home' and c.overlay.BackgroundTransparency==1,'fast path restores battle camera and uncovers the screen')
    ctx.events={};api.city.play(api.context())
    check(table.concat(ctx.events,',')=='blink-clear,reveal,native-arrive','legacy city wild intro uses the same guarded handoff')
    ctx.events={};api.opt.fastBattle=false
    local result,arg=api.wild.play(api.context(),123)
    check(result=='original' and arg==123 and ctx.events[1]=='original-play','Fast Battle off delegates to the exact original with arguments preserved')
    api.opt.fastBattle=true
    for _,kind in ipairs({'raid','horde','trainer','story','double'}) do
        ctx.attrs.BattleKind=kind
        check(not api.t.fastWildIntroAllowed(),'do not skip '..kind..' introductions')
    end
    ctx.attrs.BattleKind='wild'
    ctx.attrs.BattleKind=nil;ctx.attrs.BattleIntroPending=true
    check(api.t.fastWildIntroAllowed(),'native wild intro can be shortened before the game assigns BattleKind')
    ctx.attrs.BattleIntroPending=nil
    check(not api.t.fastWildIntroAllowed(),'absent battle kind without an intro pending marker is not accelerated')
    ctx.attrs.BattleKind='wild'
    for _,flag in ipairs({'WarChiefBattle','DeathGodBattle','FullMetalBattle','CuatroEspadaBattle','WingsOfDarknessBattle','BlackSwordsmanBattle'}) do
        ctx.attrs[flag]=true
        check(not api.t.fastWildIntroAllowed(),'preserve special encounter '..flag)
        ctx.attrs[flag]=nil
    end
    api.opt.farm=false;check(not api.t.fastWildIntroAllowed(),'manual wild encounters retain their presentation');api.opt.farm=true
    api.pause(true);check(not api.t.fastWildIntroAllowed(),'paused controller cannot accelerate intro');api.pause(false)
    api.t.hunt.session={};check(not api.t.fastWildIntroAllowed(),'active boss session takes precedence');api.t.hunt.session=nil
    ctx.events={};c=api.context();c.onArrive=nil
    check(api.wild.play(c)=='original' and #ctx.events==1,'unknown native callback protocol falls back without firing reveal')
    ctx.events={};ctx.revealError=true
    check(api.wild.play(api.context())=='arrived' and ctx.events[#ctx.events]=='native-arrive','cosmetic reveal errors cannot lose the completion callback')
    api.t.restoreFastWildIntro()
    check(api.wild.play==api.originals.play and api.wild.playEntry==api.originals.playEntry and api.city.play==api.originals.play,'unload restores the original native functions')
    check(not api.t.fastWildBindings and not api.t.fastWildBlink,'unload releases module references')
    ctx.clock=8;api.t.bindFastWildIntro();local foreign=function() end;api.wild.play=foreign;api.t.restoreFastWildIntro()
    check(api.wild.play==foreign,'cleanup cannot overwrite a later third-party edit')
    check(source:find('if trainers.wildModeStep() then return end',1,true)~=nil,'encounter classification still runs before ordinary battle inputs')
    return {passed=checks}
end
