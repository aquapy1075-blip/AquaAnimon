return function(source)
    source=source:gsub("\r\n","\n")
    local first=assert(source:find("local function inBattle()",1,true))
    local last=assert(source:find("\nend",first,true))
    local factory=assert(loadstring([[return function(ctx)
        local player={GetAttribute=function(_,name) return ctx[name] end}
        local function battleUI() return {} end
        local function visible() return ctx.visible end
        ]]..source:sub(first,last+3).."\nreturn inBattle end"))()
    local passed=0
    for _,raid in ipairs({false,true}) do
        for _,declared in ipairs({false,true,"absent"}) do
            for _,visible in ipairs({false,true}) do
                local ctx={InRaid=raid,visible=visible}
                if declared~="absent" then ctx.InBattle=declared end
                local expected=declared==true or (not raid and visible)
                assert(factory(ctx)()==expected,"raid lobby/ceremony must not count as a battle just because old UI is mounted")
                passed+=1
            end
        end
    end
    return {passed=passed}
end
