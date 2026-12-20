return function(source)
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local api=assert(loadstring('local trainers={}\n'..extract('updateRoutes')..'\n'..extract('buildCatchCatalog')..'\nreturn trainers'))()
    local checks=0
    local function check(v,message) checks+=1;assert(v,message) end
    local christmas='Map(Christmas)'
    local timber='Map1(TimberTown)'
    local shibuya='Map2(Shibuya)'
    local dawn='Map3(DawnIsland)'
    local lab='Map3(SubmarineLab)'
    local places={}
    for _,map in ipairs({timber,shibuya,dawn}) do
        table.insert(places,{fromMap=map,toMap=christmas,triggerPath={'ChristmasPortal','ChristmasPortalTrigger'}})
        table.insert(places,{fromMap=christmas,toMap=map,returnOnly=map~=timber,returnDefault=map==timber,triggerPath={'Teleporter','ChristmasPortal','ChristmasPortalTrigger'}})
    end
    table.insert(places,{fromMap=christmas,toMap=christmas,triggerPath={'EventCave','CaveGates','ChristmasCaveOutside'}})
    table.insert(places,{fromMap=dawn,toMap=lab,surf=true,triggerPath={'Surf','ToSubmarineLab'}})
    table.insert(places,{fromMap=lab,toMap=dawn,surf=true,triggerPath={'Surf','SubLabExit'}})
    for _,origin in ipairs({timber,shibuya,dawn,'Unknown'}) do
        local graph={}
        api.updateRoutes(graph,places,christmas,lab,origin)
        local expected=origin=='Unknown' and timber or origin
        for _,map in ipairs({timber,shibuya,dawn}) do
            check((graph[christmas][map]~=nil)==(map==expected),'one physical portal returns only to actual origin/default')
        end
        check(graph[christmas][christmas]==nil,'same-map cave transitions are not map edges')
    end
    local graph={}
    api.updateRoutes(graph,places,dawn,christmas,nil)
    check(graph[dawn][christmas][1]=='ChristmasPortal','native event entrance')
    check(graph[christmas]==nil,'event cannot be transit shortcut with a fictional exit')
    check(graph[dawn][lab].surf and graph[lab][dawn].surf,'both lab legs retain Surf requirement')
    check(graph[dawn][lab]~=places[#places-1].triggerPath,'route metadata never mutates native tables')
    graph={}
    api.updateRoutes(graph,places,timber,lab,nil)
    check(graph[timber]==nil,'no Christmas shortcut to the submarine')
    api.updateRoutes({},nil,timber,lab,nil)
    local encounters={Places={{name='Christmas Island',map=christmas,zones={'ChristmasSnow'}}},Tables={ChristmasSnow={entries={{240,25,30,33},{264,28,30,.04}}}}}
    local dex={[240]={name='Festive Ice Dragon Captain',evolvesTo={{into=241}}},[241]={name='Festive Evolution'},[264]={name='Snow Rare'},[265]={name='Fishing Only'},[266]={name='Reset Only'}}
    local catalog=api.buildCatchCatalog(encounters,dex)
    check(catalog.areas['Christmas Island']~=nil,'new island catalog without hard-coded IDs')
    check(catalog.aliases[catalog.key('ChristmasSnow')]=='Christmas Island','snow alias uses native place')
    local species=catalog.areas['Christmas Island'].species
    check(table.find(species,'Festive Ice Dragon Captain') and table.find(species,'Snow Rare'),'common and rare entries included')
    check(table.find(species,'Festive Evolution'),'evolution family included')
    check(not table.find(species,'Fishing Only') and not table.find(species,'Reset Only'),'non-wild acquisitions excluded')
    check(source:find('leg.path.surf and not (player.Character',1,true)~=nil,'travel checks Surf before moving to ocean gates')
    check(source:find('bushes[x]=trainers.encounterLabel',1,true)~=nil,'world patches use native encounter labels')
    local labels=assert(loadstring([[return function(data)
        local trainers={caveLabel=function(id) if id=='Cave1' then return 'Cave Entrance' end end}
        local require=function() return data end
        local game={GetService=function() return {Data={EncounterTables=true}} end}
    ]]..extract('encounterLabel')..'\nreturn trainers end'))()(encounters)
    check(labels.encounterLabel('ChristmasSnow','Section(Snow)')=='Christmas Island','snow patch movement label is canonical')
    check(labels.encounterLabel('Route2Grass','Old')=='Dawn Island','legacy movement selection preserved')
    check(labels.encounterLabel('Cave1','Old')=='Cave Entrance','separate cave floor labels preserved')
    check(labels.encounterLabel('Unknown','Section(Route1)')=='Section(Route1)','unknown patch fallback preserved')
    local old=assert(loadstring([[return function()
        local trainers={caveLabel=function() end}
        local require=function() return {Places={{name='Route 1',zones={'Bush1'}}}} end
        local game={GetService=function() return {Data={EncounterTables=true}} end}
    ]]..extract('encounterLabel')..'\nreturn trainers end'))()()
    check(old.encounterLabel('Bush1','Section(Route1)')=='Section(Route1)','existing saved farm label is not renamed')
    local npcFactory=assert(loadstring([[return function(ctx)
        local trainers={}
        local os={clock=function() return ctx.time end}
        local function at(x,...)
            for i=1,select('#',...) do x=x and x:FindFirstChild(select(i,...)) end
            return x
        end
    ]]..extract('groups')..'\nreturn trainers end'))()
    local function node(name,parent)
        local n={Name=name,Parent=parent,children={}}
        if parent then table.insert(parent.children,n) end
        function n:FindFirstAncestor(wanted)
            local p=self.Parent
            while p do if p.Name==wanted then return p end;p=p.Parent end
        end
        function n:IsDescendantOf(ancestor)
            local p=self.Parent
            while p do if p==ancestor then return true end;p=p.Parent end
            return false
        end
        function n:FindFirstChild(wanted)
            for _,child in ipairs(self.children) do if child.Name==wanted then return child end end
        end
        function n:GetDescendants()
            local result={}
            for _,child in ipairs(self.children) do
                table.insert(result,child)
                for _,descendant in ipairs(child:GetDescendants()) do table.insert(result,descendant) end
            end
            return result
        end
        return n
    end
    local m=node('Island')
    local original=node('Trainers',node('NPCs',m))
    node('Trainers',original)
    local extra=node('Trainers',node('Restaurant',m))
    node('Trainers',node('BattleScenes',m))
    node('Trainers',node('Unspawned',m))
    local ctx={time=0};local npc=npcFactory(ctx)
    local groups=npc.groups(m)
    check(#groups==2 and table.find(groups,original) and table.find(groups,extra),'nested trainer folders discovered, hidden copies and overlaps excluded')
    node('Trainers',node('StreamedSection',m))
    check(npc.groups(m)==groups,'full map discovery is cached instead of running every frame')
    ctx.time=6
    check(#npc.groups(m)==3,'streamed trainers appear after bounded cache refresh')
    check(#npc.groups(node('OtherMap'))==0,'map changes invalidate trainer cache')
    return {passed=checks}
end
