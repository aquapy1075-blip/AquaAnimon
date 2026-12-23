return function(source)
    local a=assert(source:find("function trainers.fleeBossDrop(",1,true))
    local code=source:sub(a,assert(source:find("\nend",a,true))+3)
    local run=assert(loadstring([[return function(ctx)
        local trainers={raidDrop=ctx.drop,hunt={session=ctx.session}}
        local opt=ctx.opt
        local os={clock=function()return 10 end}
        local seenAt=0
        local function inBattle() return true end
        local function say()end
        local function currentTarget()return ctx.enemy end
        local opponent=currentTarget
        local function battleUI()end
        local function at()end
        local function identify()return ctx.rarity end
        function trainers.runFromBattle(label,guard)
            if ctx.late then ctx.rarity="shiny" end
            ctx.sent=guard()
            return true
        end
    ]]..code..[[
        return trainers.fleeBossDrop(ctx.drop,ctx.session)
    end]]))()
    for _,b in ipairs({"Raid","Giant","Dabura","Krampus"}) do
        local c={opt={["catch"..b]=true},enemy={GetAttribute=function()return false end},rarity="normal",
            session={boss=b,seen=true},drop={boss=b,seen=true}}
        assert(not run(c))
        c.opt["flee"..b]=true
        assert(run(c) and c.sent)
        c.sent=nil;c.rarity="unknown"
        assert(run(c) and not c.sent)
        c.rarity="shiny"
        assert(not run(c) and not c.sent)
        c.rarity="normal";c.late=true
        assert(run(c) and not c.sent)
        c.drop=nil
        assert(not run(c))
    end
    return {passed=24}
end
