return function(source)
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function()
        local opt={shinyFilter=false,shinySpecies={}}
        local trainers={shinyNamesById={[240]='Ice Dragon Captain',[264]='Ice Queen'}}
    ]]..extract('shinySpeciesName')..'\n'..extract('shinyCatchAllowed')..'\n'..extract('shinyCatchAction')..'\n'..extract('shinyAreaSpecies')..'\n'..extract('visibleShinySelections')..'\n'..extract('mergeShinySelections')..'\n'..extract('buildCatchCatalog')..[[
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
    local catalog=api.t.buildCatchCatalog({Places={
        {name='Route 1',zones={'Grass'}},{name='Route 2',zones={'Beach'}},{name='Christmas Island',zones={'Snow'}},
    },Tables={Grass={entries={{1}}},Beach={entries={{2}}},Snow={entries={{264}}}}},
        {[1]={name='Grass Unit'},[2]={name='Beach Unit'},[264]={name='Ice Queen'},[119]={name='Cursed King',evolvesTo={{into=135}}},[135]={name='King of Curses'}})
    local all={'Beach Unit','Cursed King','Grass Unit','Ice Queen','King of Curses','Raid Only'}
    local roaming=api.t.shinyAreaSpecies(catalog,all,'Roaming')
    check(#roaming==2 and table.find(roaming,'Cursed King') and table.find(roaming,'King of Curses'),'roaming families have their own list')
    for _,area in ipairs(catalog.zones) do
        local visible=api.t.shinyAreaSpecies(catalog,all,area)
        check(table.find(visible,'Cursed King')==nil,'Cursed King separated from '..area)
        check(table.find(visible,'King of Curses')==nil,'roaming evolution separated from '..area)
        check(not table.find(visible,'Raid Only'),'raid-only units are not mislabeled as local wild')
    end
    local snow=api.t.shinyAreaSpecies(catalog,all,'Christmas Island')
    check(#snow==1 and table.find(snow,'Ice Queen') and not table.find(snow,'Beach Unit'),'region list includes only local families')
    table.insert(snow,'Mutation')
    check(not table.find(catalog.areas['Christmas Island'].species,'Mutation'),'visible arrays never mutate shared catch catalog')
    local special=api.t.shinyAreaSpecies(catalog,all,'Other / Special')
    check(#special==1 and special[1]=='Raid Only','special category preserves access to raid/quest-only units')
    local everywhere=api.t.shinyAreaSpecies(catalog,all,'All Areas')
    check(#everywhere==#all and everywhere~=all,'all areas remains an optional complete-list view')
    check(#api.t.shinyAreaSpecies(catalog,all,'Unknown')==0,'unknown region does not silently display every unit')
    local saved={'Beach Unit','Cursed King','Ice Queen'}
    local visible=api.t.shinyAreaSpecies(catalog,all,'Christmas Island')
    local selected=api.t.visibleShinySelections(saved,visible)
    check(#selected==1 and not table.find(selected,'Cursed King') and table.find(selected,'Ice Queen'),'area switch shows checkmarks from global saved selections')
    check(#saved==3,'viewing another area does not mutate saved selections')
    local merged=api.t.mergeShinySelections(saved,visible,{'Cursed King'})
    check(#merged==2 and table.find(merged,'Beach Unit') and table.find(merged,'Cursed King'),'editing snow preserves hidden Beach selection and selected Cursed King')
    check(not table.find(merged,'Ice Queen'),'deselection applies to visible units')
    merged=api.t.mergeShinySelections(saved,visible,{})
    check(#merged==2 and table.find(merged,'Beach Unit') and table.find(merged,'Cursed King'),'clearing current area never clears hidden choices')
    merged=api.t.mergeShinySelections(saved,visible,{['Ice Queen']=true,['Cursed King']=true,['Beach Unit']=true,Unknown=true})
    check(#merged==3 and not table.find(merged,'Unknown'),'keyed callbacks are normalized and hidden/unknown injected options ignored')
    merged=api.t.mergeShinySelections(saved,all,{})
    check(#merged==0,'All Areas view can intentionally clear all selections')
    check(source:find('Title="Shiny Select Area"',1,true)~=nil,'regional selector is exposed above shiny species')
    return {passed=checks}
end
