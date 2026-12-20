return function(source)
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function()
        local opt={shinyFilter=false,shinySpecies={}}
        local trainers={shinyNamesById={[240]='Ice Dragon Captain',[264]='Ice Queen'}}
    ]]..extract('shinySpeciesName')..'\n'..extract('shinyCatchAllowed')..'\n'..extract('shinyCatchAction')..[[
        local function enemy(name,id)
            return {Name=name,GetAttribute=function(_,key) if key=='ScoutSpecies' then return id end end}
        end
        return {t=trainers,opt=opt,enemy=enemy}
    end]]))()
    local checks=0
    local function check(v,message) checks+=1;assert(v,message) end
    local api=factory()
    local queen=api.enemy('Ice Queen (Shiny)',264)
    local captain=api.enemy('Visual Alias',240)
    check(api.t.shinyCatchAllowed(queen),'default preserves catch-all behavior')
    check(api.t.shinyCatchAction('catch','shiny',queen)=='catch','default permits shiny catches')
    api.opt.shinyFilter=true
    check(not api.t.shinyCatchAllowed(queen),'empty enabled selection catches no shinies')
    check(api.t.shinyCatchAction('catch','shiny',queen)=='protect','empty selection protects, never attacks')
    api.opt.shinySpecies={'Ice Queen'}
    check(api.t.shinyCatchAllowed(queen),'selected shiny is eligible')
    check(not api.t.shinyCatchAllowed(captain),'unselected shiny is not eligible')
    check(api.t.shinySpeciesName(captain)=='Ice Dragon Captain','native species ID resolves visual names')
    check(api.t.shinySpeciesName(api.enemy('Raid Boss (Shiny)'))=='Raid Boss','raid/no-ID name fallback removes shiny suffix')
    check(not api.t.shinyCatchAllowed(nil),'unidentified model is not caught with filter on')
    for _,action in ipairs({'fight','catch','verify','protect'}) do
        check(api.t.shinyCatchAction(action,'shiny',captain)=='protect','other automation cannot override filter: '..action)
        check(api.t.shinyCatchAction(action,'normal',captain)==action,'normal target behavior unchanged: '..action)
    end
    api.opt.shinySpecies={'Ice Dragon Captain'}
    check(api.t.shinyCatchAction('catch','shiny',captain)=='catch','updated selections apply immediately')
    check(api.t.shinyCatchAction('catch','shiny',queen)=='protect','previously selected unit immediately becomes protected')
    api.opt.shinySpecies={'Ice Queen'}
    check(not api.t.shinyCatchAllowed(api.enemy('Ice Queen Evolution')),'evolution forms require explicit selection')
    api.opt.shinyFilter=false
    check(api.t.shinyCatchAllowed(captain),'disabling filter restores all shiny species without clearing selections')
    check(api.opt.shinySpecies[1]=='Ice Queen','toggle preserves saved selection')
    check(source:find('action=trainers.shinyCatchAction(action,rarity,enemy)',1,true)~=nil,'final catch action is gated after raid/wild/target overrides')
    check(source:find('if readRarity()=="shiny" and not trainers.shinyCatchAllowed(enemy) then return false end',1,true)~=nil,'throw input guard rechecks live selection and shiny metadata')
    check(source:find('Catch Selected Shinies Only',1,true) and source:find('Shiny Species To Catch',1,true),'toggle and per-species selector exposed')
    check(extract('prepareConfigImport'):find('"shinySpecies"',1,true)~=nil,'import validates saved shiny selection as a string list')
    return {passed=checks}
end
