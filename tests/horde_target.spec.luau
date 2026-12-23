return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extractLocal(name)
        local first=assert(source:find('local function '..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local helpers=table.concat({
        extractLocal('picks'),
        extractLocal('selected'),
        extractLocal('hordeModels'),
        extractLocal('selectedInGroup'),
        extractLocal('groupRarity'),
    },'\n')
    local function build(ctx)
        local code=[[
            return function(ctx)
            local opt=ctx.opt
            local trainers=ctx.trainers or {}
            local function at(x,...)
                for i=1,select('#',...) do
                    if type(x)~='table' then return nil end
                    x=x[select(i,...)]
                end
                return x
            end
            local game={GetService=function() return {Modules={BattleGuiModules={HordeFx=ctx.fxModule}}} end}
            local function require(module)
                if ctx.failRequire or module==nil then error('module unavailable') end
                return ctx.fx
            end
            local world={GetChildren=function() return ctx.worldChildren or {} end}
            local player={UserId=1}
            local function identify(model,panel)
                local r=model.attrs and model.attrs.Rarity
                if r then return r end
                return 'normal'
            end
        ]]..helpers..[[
            return {selectedInGroup=selectedInGroup,groupRarity=groupRarity}
            end
        ]]
        return assert(loadstring(code))()(ctx)
    end
    local function model(name,attrs)
        local m={Name=name,attrs=attrs or {}}
        function m:GetAttribute(key) return self.attrs[key] end
        return m
    end
    local function fx(members)
        return {member=function(slot)
            local entry=members[slot]
            if not entry then return nil end
            return {name=entry.model.Name},entry.model
        end}
    end
    local function ctxFor(members,picks)
        local own=model('King of Curses',{BattleOwner=1})
        local c={opt={zone='Route 2',targets={['Route 2']=picks or {'King of Curses'}}},fxModule={},worldChildren={own}}
        c.fx=fx(members)
        c.own=own
        for _,entry in ipairs(members) do table.insert(c.worldChildren,entry.model) end
        return c
    end

    -- Player's own active Animon must never be treated as a horde target.
    local c=ctxFor({
        {model=model('Pirate Hunter')},
        {model=model('Pirate Hunter')},
        {model=model('Pirate Hunter')},
        {model=model('Pirate Hunter')},
        {model=model('Demon Pirate Hunter')},
    })
    local api=build(c)
    check(api.selectedInGroup()==false,'own active King of Curses is not counted as a selected horde target')
    check(api.groupRarity(nil)=='normal','five normal horde enemies yield normal rarity')
    c.opt.targets['Route 2']={'Pirate Hunter'}
    check(build(c).selectedInGroup()==true,'real horde member matching Target Species still pauses')

    -- Fainted matching member does not keep the horde paused.
    local c2=ctxFor({
        {model=model('Pirate Hunter')},
        {model=model('King of Curses',{BattleFainted=true})},
    })
    check(build(c2).selectedInGroup()==false,'fainted matching horde member is ignored')

    -- HordeFx unavailable: fail safe without scanning workspace allies.
    local c3=ctxFor({{model=model('Pirate Hunter')}})
    c3.failRequire=true
    local api3=build(c3)
    check(api3.selectedInGroup()==false,'missing HordeFx never falls back to workspace ally scan')
    check(api3.groupRarity(nil)=='unknown','missing HordeFx makes group rarity unknown')

    -- Shiny detection uses horde members, not the player's own unit.
    local c4=ctxFor({{model=model('Pirate Hunter')},{model=model('Pirate Hunter')}})
    c4.own.attrs.Rarity='shiny'
    check(build(c4).groupRarity(nil)=='normal','own ally rarity does not affect horde rarity')
    local c5=ctxFor({
        {model=model('Pirate Hunter')},
        {model=model('Pirate Hunter',{Rarity='shiny'})},
    })
    check(build(c5).groupRarity(nil)=='shiny','shiny horde member is detected')
    local c6=ctxFor({{model=model('Pirate Hunter')}})
    check(build(c6).groupRarity(nil)=='unknown','single remaining horde member is not confirmed normal')
    local festive=ctxFor({{model=model('Festive Ice Mage',{ScoutSpecies=242})},{model=model('Pirate Hunter')}},{'Ice Mage'})
    festive.trainers={shinyNamesById={[242]='Ice Mage'},catchNameAliases={['Festive Ice Mage']='Ice Mage'}}
    check(build(festive).selectedInGroup(),'actual HordeFx member uses canonical species ID for a festive catch target')
    festive.fx=fx({{model=model('Festive Ice Mage')},{model=model('Pirate Hunter')}})
    check(build(festive).selectedInGroup(),'horde alias protects a festive target while its species ID is missing')

    -- The production horde guard no longer scans arbitrary workspace owners.
    check(source:find('local function selectedInGroup()\n    local models=hordeModels()',1,true)~=nil,'selectedInGroup reads HordeFx members')
    check(source:find('local function groupRarity(panel)\n    local models=hordeModels()',1,true)~=nil,'groupRarity reads HordeFx members')
    check(source:find('if kind=="horde" and selectedInGroup() then say("Selected target in horde',1,true)~=nil,'battle step keeps the selected-target horde pause')

    return {passed=checks}
end
