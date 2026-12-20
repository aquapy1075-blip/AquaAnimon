return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local first=assert(source:find('watchCatch=function(enemy)',1,true))
    local last=assert(source:find('\nend',first,true))+3
    local watch=source:sub(first,last)
    local factory=assert(loadstring([[return function(ctx)
        ctx.alerts={};ctx.clock=0;ctx.notifications=0;ctx.watches=0
        local active=true
        local opt={catchOnce=false,zone='Area',targets={Area={}},dropWebhook='unchanged-rewards-url'}
        local trainers={webhook='https://discord.com/api/webhooks/1/test'}
        trainers.eventAlert=function(message,ping,test,receipt,url)
            table.insert(ctx.alerts,{message=message,ping=ping,url=url})
        end
        local player={UserId=1,GetAttribute=function(_,key) if key=='CurrentMap' then return 'Map1(TimberTown)' end end}
        local world={GetChildren=function() return ctx.enemies or {} end}
        local function inBattle() return ctx.battle~=false end
        local os={clock=function() return ctx.clock end}
        local function identify(enemy) return enemy.rarity or 'normal' end
        local function notify() ctx.notifications+=1 end
        local function saveConfig() ctx.saves=(ctx.saves or 0)+1 end
        local watched=setmetatable({},{__mode='k'})
        local unitPicker
        local watchCatch
        ]]..extract('shinySpeciesName')..'\n'..extract('shinySeen')..'\n'..extract('hordeAlert')..'\n'..watch..'\n'..extract('watchShinyEncounters')..[[
        local function enemy(name,attrs)
            local model={Name=name,attrs=attrs or {},callbacks={}}
            model.IsA=function(_,class) return class=='Model' end
            model.GetAttribute=function(_,key) return model.attrs[key] end
            model.GetAttributeChangedSignal=function(_,key)
                return {Connect=function(_,callback)
                    ctx.watches+=1;model.callbacks[key]=callback
                    return {Disconnect=function() model.callbacks[key]=nil end}
                end}
            end
            model.set=function(key,value) model.attrs[key]=value;if model.callbacks[key] then model.callbacks[key]() end end
            return model
        end
        return {t=trainers,opt=opt,enemy=enemy,watch=watchCatch}
    end]]))()
    local checks=0
    local function check(v,s) checks+=1;assert(v,s) end
    local ctx={};local api=factory(ctx)
    local shiny=api.enemy('Teen Vessel (Shiny)',{Shiny=true,BattleOwner=1})
    check(api.t.shinySeen(shiny) and #ctx.alerts==1,'a confirmed shiny appearance reports before capture')
    api.watch(shiny);api.watch(shiny)
    check(ctx.watches==1,'only one confirmation listener per enemy')
    shiny.set('BattleCaught',true)
    check(#ctx.alerts==1 and ctx.alerts[1].message:find('Shiny appeared',1,true) and ctx.alerts[1].message:find('Teen Vessel',1,true),'capture does not produce a second report or claim a catch')
    check(ctx.alerts[1].url==api.t.webhook and ctx.alerts[1].ping==false and api.opt.dropWebhook=='unchanged-rewards-url','shiny webhook uses its own URL with no ping and does not replace boss rewards URL')
    shiny.set('BattleCaught',true);api.t.shinySeen(shiny)
    check(#ctx.alerts==1,'repeated catch observations cannot duplicate the webhook')
    local second=api.enemy('Teen Vessel',{IsShiny=true,BattleOwner=1});api.t.shinySeen(second)
    check(#ctx.alerts==2,'a distinct shiny appearance of the same species is not suppressed')
    local normal=api.enemy('Teen Vessel',{BattleOwner=1});api.t.shinySeen(normal)
    check(#ctx.alerts==2,'normal encounters never emit shiny webhooks')
    local uncertain=api.enemy('Unknown',{BattleOwner=1});uncertain.rarity='unknown';api.t.shinySeen(uncertain)
    check(#ctx.alerts==2,'unverified rarity cannot claim a shiny appearance')
    api.t.webhook=nil
    check(not api.t.shinySeen(api.enemy('Shiny Unit',{Shiny=true,BattleOwner=1})),'clearing URL disables shiny notifications')
    api.t.webhook='https://discord.com/api/webhooks/1/test'
    api.t.hordeAlert('Shiny horde');api.t.hordeAlert('Shiny horde')
    check(#ctx.alerts==2 and ctx.notifications==1,'generic horde alerts stay local; shiny appearances are reported separately')
    ctx={};api=factory(ctx)
    api.opt.catchOnce=true;api.opt.targets.Area={'Rare Unit'}
    local selected=api.enemy('Rare Unit',{Shiny=true});api.watch(selected)
    check(#api.opt.targets.Area==1 and #ctx.alerts==0,'Catch Once target remains until capture confirmation')
    selected.set('BattleCaught',true)
    check(#api.opt.targets.Area==0 and #ctx.alerts==0 and ctx.saves==1,'Catch Once still requires capture and never sends a capture webhook')
    ctx={};api=factory(ctx)
    local a=api.enemy('A',{BattleOwner=1,ScoutSpecies=17,Shiny=true})
    local b=api.enemy('B',{BattleOwner=1,ScoutSpecies=18})
    local foreign=api.enemy('Foreign',{BattleOwner=2,ScoutSpecies=19,Shiny=true})
    ctx.enemies={a,b,foreign}
    api.t.watchShinyEncounters();api.t.watchShinyEncounters()
    check(#ctx.alerts==1 and ctx.watches==0 and foreign.callbacks.BattleCaught==nil,'own shiny horde members report immediately; normal and foreign members do not')
    a.set('BattleCaught',true)
    check(#ctx.alerts==1,'capture of an already reported horde member never duplicates notification')
    b.rarity='shiny';ctx.clock=.3;api.t.watchShinyEncounters()
    check(#ctx.alerts==2,'late-confirmed shiny metadata is rechecked after observer throttle')
    ctx.battle=false
    check(not api.t.shinySeen(api.enemy('Outside',{Shiny=true,BattleOwner=1})),'overworld models do not report')
    ctx.battle=true
    check(not api.t.shinySeen(foreign),'foreign battle model cannot report even through direct calls')
    check(not api.t.shinySeen(api.enemy('Caught',{Shiny=true,BattleOwner=1,BattleCaught=true})),'already-caught model is not a new encounter')
    api.opt.shinyFilter=true;api.opt.shinySpecies={}
    check(api.t.shinySeen(api.enemy('Unselected',{Shiny=true,BattleOwner=1})),'catch filtering never filters appearance webhooks')
    check(source:find('Discord Webhook • Shiny Caught',1,true)==nil and source:find('Discord Webhook • Shiny Encounter',1,true)~=nil,'UI describes appearances rather than confirmed catches')
    check(extract('eventAlert'):find('destination or opt.dropWebhook',1,true)~=nil,'shared sender supports an explicit shiny destination without changing default rewards behavior')
    ctx={};api=factory(ctx);api.t.webhook=nil;api.opt.catchOnce=true;api.opt.targets.Area={'A'}
    local target=api.enemy('A',{BattleOwner=1,ScoutSpecies=17});ctx.enemies={target}
    api.t.watchShinyEncounters()
    check(ctx.watches==1 and #api.opt.targets.Area==1,'manual horde Catch Once still watches capture without a webhook URL')
    target.set('BattleCaught',true)
    check(#api.opt.targets.Area==0 and ctx.saves==1 and #ctx.alerts==0,'manual capture still removes its target without sending a caught notification')
    return {passed=checks}
end
