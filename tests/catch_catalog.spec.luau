-- Pass the controller source to the returned function; the controller is never executed.
return function(source)
    local function extract(name)
        local first=assert(source:find("function trainers."..name.."(",1,true),name)
        local last=assert(source:find("\nend",first,true),name.." end")
        return source:sub(first,last+3)
    end
    local chunk,err=loadstring("local trainers={}\n"..extract("buildCatchCatalog").."\n"..extract("migrateCatchTargets").."\nreturn trainers")
    assert(chunk,err)
    local helpers=chunk()
    local checks=0
    local function check(condition,message)
        checks+=1
        assert(condition,message)
    end
    local encounters={
        Places={
            {name="Route 1",zones={"Bush1","Bush2"}},
            {name="Cursed King's Cave",zones={"Cave1","Cave2","Cave3"}},
            {name="Shibuya",zones={"ShibuyaBush1"}},
            {name="Shibuya Shrine",zones={"ShrineBush"}},
            {name="Shibuya Sewers",zones={"Sewers1"}},
            {name="Route 2",zones={"Route2Grass"}},
            {name="Route 3",zones={"Seaweed Grass"}},
            {name="Route 4",zones={"Snow Pile"}},
            {name="Route 1",zones={"MissingPool"}},
        },
        Tables={
            Bush1={entries={{1,2,4,100},{1,2,4,5},{3,2,4,5,"night"},{999,2,4,1}}},
            Bush2={entries={{4,2,4,10}}},
            Cave1={entries={{5,12,15,10}}},
            ShibuyaBush1={entries={{6,8,11,10}}},
            ShrineBush={entries={{7,9,13,10}}},
            Sewers1={entries={{8,9,13,10}}},
            Route2Grass={entries={{9,13,16,10}}},
            ["Seaweed Grass"]={entries={{10,15,18,10}}},
            ["Snow Pile"]={entries={{11,16,19,10}}},
        },
    }
    local dex={
        [1]={name="Base",evolvesTo={{into=2}}},
        [2]={name="Evolved",evolvesTo={{into=1},{into=4}}},
        [3]={name="Night Unit"},
        [4]={name="Evolved"},
        [5]={name="Brother"},
        [6]={name="Ratio Teacher"},
        [7]={name="Weak Student"},
        [8]={name="Sorcerer Killer"},
        [9]={name="Navigator"},
        [10]={name="Sea Knight"},
        [11]={name="Nightbeard"},
    }
    local catalog=helpers.buildCatchCatalog(encounters,dex)
    check(#catalog.zones==8,"all eight regions, without duplicate places")
    for _,place in ipairs(encounters.Places) do
        check(catalog.areas[place.name]~=nil,"missing region "..place.name)
        check(catalog.aliases[catalog.key(place.name)]==place.name,"region alias "..place.name)
    end
    check(table.concat(catalog.areas["Route 1"].species,",")=="Base,Evolved,Night Unit","deduplication, cycles, missing IDs, night entries and sorting")
    check(catalog.aliases[catalog.key("Section(ShibuyaShrine)")]=="Shibuya Shrine","shrine section alias")
    check(catalog.aliases[catalog.key("Route2Grass")]=="Route 2","route 2 patch alias")
    check(catalog.aliases[catalog.key("Seaweed Grass (G2)")]==nil,"only known patch IDs are mapped")
    check(catalog.aliases[catalog.key("Seaweed Grass")]=="Route 3","route 3 patch alias")
    check(catalog.aliases[catalog.key("Snow Pile")]=="Route 4","route 4 patch alias")
    check(catalog.aliases[catalog.key("Dawn Island")]=="Route 2","legacy island alias")
    check(catalog.aliases[catalog.key("Sukuna Cave")]=="Cursed King's Cave","legacy cave alias")
    local old={
        ["Dawn Island"]={"Navigator","Sea Knight","Nightbeard","Navigator","Unknown"},
        ["Sukuna Cave"]={"Brother"},
        ["Route 3"]={},
        Shibuya={"Ratio Teacher"},
    }
    local migrated=helpers.migrateCatchTargets(catalog,old)
    check(migrated~=old,"migration copies the config map")
    check(old["Route 2"]==nil and old["Cursed King's Cave"]==nil,"input config is not mutated")
    check(table.concat(migrated["Route 2"],",")=="Navigator","split legacy island targets by region")
    check(table.concat(migrated["Route 4"],",")=="Nightbeard","preserve legacy route 4 targets")
    check(#migrated["Route 3"]==0,"do not re-add intentionally cleared targets")
    check(migrated.Shibuya==old.Shibuya,"preserve existing canonical selections")
    check(migrated["Dawn Island"]==old["Dawn Island"],"keep legacy selections")
    check(migrated["Cursed King's Cave"][1]=="Brother","migrate cave targets")
    local again=helpers.migrateCatchTargets(catalog,migrated)
    check(#again["Route 2"]==1 and #again["Route 3"]==0,"migration is idempotent")
    check(#helpers.buildCatchCatalog({},{}).zones==0,"empty data is handled")
    local roamingDex=table.clone(dex)
    roamingDex[119]={name="Cursed King",evolvesTo={{into=135}}}
    roamingDex[135]={name="King of Curses"}
    local roaming=helpers.buildCatchCatalog(encounters,roamingDex)
    for _,zone in ipairs(roaming.zones) do
        local area=roaming.areas[zone]
        check(area.names['Cursed King'] and area.ids[119],'story-unlocked Cursed King is selectable in every encounter area: '..zone)
        check(area.names['King of Curses'] and area.ids[135],'roaming evolution follows existing family-selection rules: '..zone)
        local count=0
        for _,name in ipairs(area.species) do if name=='Cursed King' then count+=1 end end
        check(count==1,'duplicate zones cannot duplicate the roaming target: '..zone)
    end
    local preserved=helpers.migrateCatchTargets(roaming,{['Dawn Island']={'Cursed King'},['Sukuna Cave']={'Cursed King'}})
    check(preserved['Route 2'][1]=='Cursed King' and preserved['Route 3'][1]=='Cursed King' and preserved['Route 4'][1]=='Cursed King','legacy island target migration preserves global roaming selections in every split region')
    check(preserved["Cursed King's Cave"][1]=='Cursed King','legacy cave migration preserves the roaming target')
    return {passed=checks,regions=#catalog.zones}
end
