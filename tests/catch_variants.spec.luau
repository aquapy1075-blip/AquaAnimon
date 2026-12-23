return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name,prefix)
        local first=assert(source:find((prefix or 'function trainers.')..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local indexFirst=assert(source:find('    local names,seen={},{}\n    trainers.shinyNamesById={}',1,true))
    local indexLast=assert(source:find('    table.sort(names)',indexFirst,true))
    local battleFirst=assert(source:find('local function battleStep()',1,true))
    local fightFirst=assert(source:find('    if not automatic then',battleFirst,true))
    local watchFirst=assert(source:find('watchCatch=function(enemy)',1,true))
    local watch=source:sub(watchFirst,assert(source:find('\nend',watchFirst,true))+3)
    local factory=assert(loadstring([[return function(ctx)
        local opt=ctx.opt
        local active,paused=true,false
        local player={UserId=1,GetAttribute=function(_,key) return ctx.attrs[key] end}
        local trainers={hunt={},wild={},cellLabels={AniCell='AniCell'}}
        local game={GetService=function() return ctx.rs end}
        local function require() return {Anidex=ctx.dex} end
        ]]..source:sub(indexFirst,indexLast-1)..'\n'
        ..extract('picks','local function ')..'\n'..extract('selected','local function ')..'\n'
        ..extract('shinySpeciesName')..'\n'..extract('shinyCatchAllowed')..'\n'
        ..extract('shinyCatchAction')..'\n'..extract('decision','local function ')..[[
        local function at(x,...) for i=1,select('#',...) do if not x then return end;x=x[select(i,...)] end;return x end
        local function visible(x) return x and x.visible==true end
        local function usable(x) return x~=nil end
        local function battleUI() return ctx.ui end
        local function mainUI() return nil end
        local function currentTarget() return ctx.enemy end
        local function opponent() return ctx.enemy end
        local function inBattle() return true end
        local function selectedInGroup() return ctx.attrs.BattleKind=='horde' and selected(ctx.enemy) end
        local function identify() return ctx.rarity or 'normal' end
        local function groupRarity() return ctx.rarity or 'normal' end
        local function ready() return true end
        local function say(message) ctx.status=message end
        local function getgenv() return {} end
        local function saveConfig() ctx.saves+=1 end
        local function notify(message) ctx.notice=message end
        local function chooseSoftMove() error('weaken is off; no attack may be attempted') end
        local os={clock=function() return 100 end}
        local seenAt,lastBattle,verified=0,1,ctx.enemy
        local throwHistory={}
        local pendingThrow
        local soften={}
        trainers.quietBattleIntro=function() end
        trainers.wildCatch=function() return false end
        trainers.wildModeActive=function() return false end
        trainers.wildSignatureCatch=function() return false end
        trainers.shinySeen=function() end
        trainers.catchBall=function() if ctx.noBalls then return nil,'No selected balls' end;return 'AniCell' end
        local watched={}
        local unitPicker,watchCatch
        ]]..watch..'\n'..source:sub(battleFirst,fightFirst-1)..[[
            ctx.fightFallback=true
        end
        return {run=battleStep,selected=selected,name=trainers.shinySpeciesName,watch=watchCatch,trainers=trainers}
    end]]))()
    local checks=0
    local function check(v,message) checks+=1;assert(v,message) end
    local function setup(name,id)
        local c={attrs={BattleKind='wild',BattleActivityAt=1},balls=0,saves=0,
            opt={battle=true,weaken=false,catchHP=60,zone='Christmas Island',targets={['Christmas Island']={'Ice Mage','Ice Dragon Captain'}},catchOnce=false},
            dex={
                [241]={name='Ice Mage'},
                [242]={name='Ice Mage',model='Festive Ice Mage',variantName='Festive Ice Mage'},
                [240]={name='Ice Dragon Captain',model='Festive Ice Dragon Captain',variantName='Festive Ice Dragon Captain'},
                [244]={name='Winter Warrior'},
            }}
        c.enemy={Name=name,attrs={ScoutSpecies=id},GetAttribute=function(self,key) return self.attrs[key] end,
            GetAttributeChangedSignal=function() return {Connect=function(_,fn) c.caughtListener=fn;return {} end} end}
        c.ui={visible=true,EnemyPanel={visible=true,GetAttribute=function() return nil end},Buttons={Catch={}},MovePanel={}}
        c.rs={Data={AnimonData={}},Remotes={BattleRemotes={Battle_ThrowBall={
            IsA=function() return true end,FireServer=function(_,ball) c.balls+=1;c.ball=ball end}}}}
        return c,factory(c)
    end
    local c,a=setup('Festive Ice Mage',242)
    check(a.selected(c.enemy) and a.name(c.enemy)=='Ice Mage','Festive species ID resolves the selected base name')
    a.run()
    check(c.balls==1 and not c.fightFallback,'actual catch branch throws instead of reaching fight with Weaken disabled')
    check(c.ball=='AniCell','variant catch still uses the selected ball path')
    c,a=setup('Festive Ice Mage (Shiny)',242)
    check(a.selected(c.enemy),'shiny festive model remains selected')
    c,a=setup('Festive Ice Mage',nil)
    check(a.selected(c.enemy),'known native model alias protects while ScoutSpecies is not replicated')
    a.run();check(c.balls==1 and not c.fightFallback,'missing ID cannot briefly authorize a fight against a known festive alias')
    c,a=setup('Festive Ice Mage (Shiny)',nil)
    check(a.selected(c.enemy),'shiny suffix removal precedes alias matching')
    c,a=setup('Festive Ice Dragon Captain',240);a.run()
    check(c.balls==1 and not c.fightFallback,'fix covers other native variants, not just Ice Mage')
    c,a=setup('Ice Mage',241);a.run()
    check(c.balls==1 and not c.fightFallback,'ordinary base species catches remain unchanged')
    c,a=setup('Ice Mage',244)
    check(not a.selected(c.enemy),'authoritative ID takes precedence over a misleading model name')
    c,a=setup('Festive Ice Mage',242);c.opt.targets['Christmas Island']={'Winter Warrior'};a.run()
    check(c.balls==0 and c.fightFallback,'unselected variant is not accidentally added to saved catch choices')
    c,a=setup('Fake Festive Ice Mage',nil)
    check(not a.selected(c.enemy),'unknown prefixes are not stripped using a broad fuzzy match')
    c,a=setup('Festive Ice Mage',242);c.attrs.BattleKind='horde';a.run()
    check(c.balls==0 and not c.fightFallback and c.status:find('catch manually',1,true),'horde variant protection stops attacks and preserves manual catching')
    c,a=setup('Festive Ice Mage',242);c.noBalls=true;a.run()
    check(c.balls==0 and not c.fightFallback,'exhausted balls pause variant catching instead of falling through to attack')
    c,a=setup('Festive Ice Mage',242);c.opt.catchOnce=true;a.watch(c.enemy)
    check(#c.opt.targets['Christmas Island']==2 and c.saves==0,'Catch Once does not remove targets before native confirmation')
    c.enemy.attrs.BattleCaught=true;c.caughtListener()
    check(table.concat(c.opt.targets['Christmas Island'],',')=='Ice Dragon Captain' and c.saves==1,'Catch Once removes the canonical selection only after confirmed variant capture')
    c,a=setup('Festive Ice Mage',242);c.opt.zone='Route 1';c.opt.targets['Route 1']={}
    check(not a.selected(c.enemy),'canonical resolution preserves per-area selections')
    return {passed=checks}
end
