return function(source)
    source=source:gsub("\r\n","\n")
    local function extract(name)
        local first=assert(source:find("function drops."..name.."(",1,true))
        local last=assert(source:find("\nend",first,true))
        return source:sub(first,last+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local opt=ctx.opt
        local os={clock=function() return ctx.now end}
        local world={GetAttribute=function() return ctx.event end,FindFirstChild=function(_,name) return ctx.fx[name] end}
        local drops={done={},attempts={},retry={}}
        local trainers={hunt={},eventUntil=ctx.eventUntil}
        local healMaps={Shibuya="Shibuya",["Route 1"]="Route1"}
        local player={GetAttribute=function() return nil end}
        local active,paused,travelling=true,false,false
        local function inBattle() return false end
        local function visible() return false end
        local function at() return nil end
        local function advance() return false end
        local function currentMap() return {Name="Elsewhere"} end
        local function rig() return {},{} end
        local function mapPath() return nil end
        local function say() end
        ]]..extract("watch").."\n"..extract("runPriority")..[[
        return drops
    end]]))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    for _,note in ipairs({false,true}) do
        for _,star in ipairs({false,true}) do
            local ctx={now=100,opt={huntNote=note,huntStar=star},fx={}}
            local d=factory(ctx)
            check(d.watch()==nil,"enabled event toggles alone do not create work")
            check(d.runPriority()==false,"absent Death Note/Comet must not block raid, NPC or farming")
            ctx.event="Death Note"
            check(d.watch()==(note and "Note" or nil),"Death Note activates only when spawned and enabled")
            ctx.event="Comet Shower"
            check(d.watch()==(star and "Star" or nil),"Comet activates only when spawned and enabled")
            ctx.event=nil;ctx.fx={DeathNoteEventFX=true,StarEventFX=true}
            check(d.watch()==(note and "Note" or (star and "Star" or nil)),"spawned Death Note precedes Comet")
            ctx.fx={}
            check(d.runPriority()==false,"despawned events immediately release the scheduler")
            ctx.eventUntil=ctx.now+5
            check(factory(ctx).runPriority()==false,"reward tracking alone cannot block movement after despawn")
        end
    end
    return {passed=checks}
end
