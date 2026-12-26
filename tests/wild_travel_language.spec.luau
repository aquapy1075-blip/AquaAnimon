return function(source)
    local count=0
    local function check(value,message)
        assert(value,message)
        count+=1
    end
    local function between(first,last)
        local start=assert(source:find(first,1,true))
        return source:sub(start,assert(source:find(last,start,true))-1)
    end
    local test=assert(loadstring([[
        local trainers={caves={"Cave 2 - Cave Depths"}}
        local opt={area="Dawn Island",farm=true}
        local active=true
        local map={Name="Map1(TimberTown)"}
        local player={GetAttribute=function() return false end}
        local recovery={}
        local function noop() end
        local updateMap,halt,restoreMove,say=noop,noop,noop,noop
        local function inBattle() return false end
        trainers.currentRoomName=noop
        trainers.caveSelected=function() return table.find(trainers.caves,opt.area) end
        local ctx={}
        local function mapPath(dest) ctx.dest=dest;return {} end
        local function travelTask(fn) fn() end
        local function followMaps(path,dest,area,heal,fn) ctx.allowed=fn;return true end
    ]]..between("trainers.wildMaps={","function trainers.encounterLabel")..
        between("function trainers.wildTravel(","function trainers.npcHomeValid(")..
        between("local vi={","local Kamio={}")..[[
        return {t=trainers,o=opt,map=map,ctx=ctx,tr=tr}
    ]]))()
    local t,o=test.t,test.o
    check(o.area=="Route 2","saved Dawn Island selection maps to Route 2")
    check(t.wildAreaName("Section(Route1)")=="Route 1","legacy route")
    for _,area in ipairs({"Nearest","Lock Area"}) do
        o.area=area
        check(not t.wildTravel({}) and not test.ctx.dest,"local farm stays local")
    end
    o.area="Route 3"
    check(t.wildTravel({}) and test.ctx.dest=="Map3(DawnIsland)" and test.ctx.allowed(),"travel to Surf")
    o.farm=false
    check(not test.ctx.allowed(),"disable cancels travel")
    o.farm=true
    o.area="Route 4"
    check(not test.ctx.allowed(),"changing destination cancels travel")
    check(t.wildTravel({}) and test.ctx.dest=="Map4(MarineOutpost)","snow route")
    test.map.Name="Map3(DawnIsland)"
    o.area="Route 3"
    check(not t.wildTravel({}),"hand off to Surf")
    o.area=t.caves[1]
    check(t.wildTravel({}) and test.ctx.dest=="Map1(Route1Cave)","travel to cave")
    test.map.Name=test.ctx.dest
    check(not t.wildTravel({}),"hand off to cave")
    o.language="Tiếng Việt"
    check(test.tr("Settings")=="Cài đặt" and test.tr("Encounter Area")=="Khu cày quái","Vietnamese labels")
    check(test.tr("Cursed King")=="Cursed King","species names unchanged")
    o.language="English"
    check(test.tr("Settings")=="Settings","English restored")
    return {passed=count}
end
