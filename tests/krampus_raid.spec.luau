return function(source)
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local helpers=assert(loadstring('local trainers={}\n'..extract('krampusDefinition')..'\n'..extract('krampusAvailability')..'\nreturn trainers'))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local native={standing=true,map='Map(Christmas)',layout='KrampusRaid',bossSpot='Krampus',walkTo='KrampusRaidWalkTo'}
    local def=helpers.krampusDefinition({EventRaids={Krampus=native}})
    check(def.map==native.map and def.layout==native.layout and def.spot==native.bossSpot and def.walk==native.walkTo,'native standing raid fields supply all Krampus navigation paths')
    check(def.flag=='huntKrampus' and def.standing=='Krampus','Krampus is a dedicated physical hunt, not the Remote Raid Pass')
    check(native.flag==nil,'native RaidConfig table is never modified')
    check(helpers.krampusDefinition({})==nil and helpers.krampusDefinition(nil)==nil,'missing raid data remains unknown')
    for _,key in ipairs({'standing','map','layout','bossSpot','walkTo'}) do
        local copy=table.clone(native);copy[key]=nil
        check(helpers.krampusDefinition({EventRaids={Krampus=copy}})==nil,'incomplete native definition rejected: '..key)
    end
    check(helpers.krampusAvailability(def,100,nil,150)=='available','replicated StartedAt confirms a live standing raid')
    check(helpers.krampusAvailability(def,100,200,150)=='available','live StartedAt wins over old respawn metadata like native standingRec')
    check(helpers.krampusAvailability(def,nil,200,150)=='unavailable','future replicated respawn time confirms cooldown')
    check(helpers.krampusAvailability(def,nil,nil,150)=='unknown','missing attributes never authorize a hop')
    check(helpers.krampusAvailability(def,nil,100,150)=='unknown','expired cooldown waits for a new spawn token')
    check(helpers.krampusAvailability(nil,100,200,150)=='unknown','missing native definition cannot authorize entry')
    local start=assert(source:find('    local function scan(b)',1,true))
    local finish=assert(source:find('    local function prepare(',start,true))
    local scanFactory=assert(loadstring([[return function(ctx,definition)
        local defs={Krampus=definition}
        local H={krampusState=function() return ctx.state end}
        local function currentMap() return ctx.map end
        local function clockText() end
    ]]..source:sub(start,finish-1)..'\nreturn scan end'))()
    local function node(name,class,parent)
        local n={Name=name,class=class,children={}}
        if parent then parent.children[name]=n end
        function n:FindFirstChild(wanted,recursive)
            if self.children[wanted] then return self.children[wanted] end
            if recursive then for _,child in pairs(self.children) do local found=child:FindFirstChild(wanted,true);if found then return found end end end
        end
        function n:IsA(wanted) return self.class==wanted or wanted=='PVInstance' and (self.class=='Model' or self.class=='BasePart') end
        return n
    end
    local map=node(native.map,'Model')
    local layout=node(native.layout,'Model',map)
    local walk=node(native.walkTo,'BasePart',layout)
    local target=node(native.bossSpot,'Model',layout)
    local detector=node('RaidPadClick','ClickDetector',walk);detector.MaxActivationDistance=90
    local ctx={map=map,state='available'}
    local scan=scanFactory(ctx,def)
    local found=scan('Krampus')
    check(found and found.walk==walk and found.detector==detector,'native Krampus layout pad detector selected')
    walk.children.RaidPadClick=nil
    local bossClick=node('RaidBossClick','ClickDetector',target);bossClick.MaxActivationDistance=90
    check(scan('Krampus').detector==bossClick,'native holder detector is a valid alternate')
    bossClick.MaxActivationDistance=0
    check(scan('Krampus')==nil,'disabled interaction is loading/unavailable, never assumed clickable')
    target.children.RaidBossClick=nil
    check(scan('Krampus')==nil,'missing click target does not become false absence')
    ctx.state='unavailable';check(scan('Krampus')==false,'confirmed cooldown does not inspect old geometry')
    ctx.state='unknown';check(scan('Krampus')==nil,'unknown spawn metadata cannot use leftover model')
    ctx.state='available';ctx.map=node('OtherMap','Model');check(scan('Krampus')==nil,'wrong map cannot enter another raid')
    ctx.map=map;map.children.KrampusRaid=nil
    node('KrampusRaid','Model',node('BattleScenes','Folder',map))
    check(scan('Krampus')==nil,'nested battle-scene copy is not mistaken for the actual map layout')
    check(source:find('huntKrampus=false,catchKrampus=true,KrampusLoader="1"',1,true)~=nil,'new hunt defaults off with independent team/catch settings')
    check(source:find('"|KrampusSpawn="',1,true)~=nil,'new Krampus spawn invalidates stale scheduler and hop signatures')
    check(source:find('H.KrampusRender()',1,true)~=nil,'Krampus team summary refreshes with loader changes')
    check(source:find('local order={"Dabura","Krampus","Raid","Giant"}',1,true)~=nil,'Krampus stays below Dabura and above normal raid in the raid tier')
    return {passed=checks}
end
