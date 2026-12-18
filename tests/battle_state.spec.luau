return function(source)
    source=source:gsub("\r\n","\n")
    local first=assert(source:find("local function inBattle()",1,true))
    local last=assert(source:find("\nend",first,true))
    local factory=assert(loadstring([[return function(ctx)
        local player={GetAttribute=function(_,name) return ctx[name] end}
        local function battleUI() return {} end
        local function visible() return ctx.visible end
        local function raidInCombat() return ctx.raidFighting end
        ]]..source:sub(first,last+3).."\nreturn inBattle end"))()
    local passed=0
    for _,raid in ipairs({false,true}) do
        for _,declared in ipairs({false,true,"absent"}) do
            for _,visible in ipairs({false,true}) do
                for _,fighting in ipairs({false,true}) do
                    local ctx={InRaid=raid,visible=visible,raidFighting=fighting}
                    if declared~="absent" then ctx.InBattle=declared end
                    local expected=declared==true or (raid and fighting) or (not raid and visible)
                    assert(factory(ctx)()==expected,"raid combat uses own server fighting state, not a stale screen or missing InBattle attribute")
                    passed+=1
                end
            end
        end
    end
    local packetFirst=assert(source:find("function trainers.raidPacketFighting(",1,true))
    local packetLast=assert(source:find("\nend",packetFirst,true))
    local fighting=assert(loadstring("local trainers={}\n"..source:sub(packetFirst,packetLast+3).."\nreturn trainers.raidPacketFighting"))()
    for _,finished in ipairs({false,true}) do
        for _,battling in ipairs({false,true}) do
            for _,own in ipairs({false,true}) do
                for _,peer in ipairs({false,true}) do
                    local packet={finished=finished,battling=battling,members={{userId=1,fighting=own},{userId=2,fighting=peer}}}
                    assert(fighting(packet,1)==(finished and battling and own),"another member's ongoing fight cannot block our ceremony")
                    passed+=1
                end
            end
        end
    end
    assert(not fighting(nil,1) and not fighting({finished=true,battling=true,members='invalid'},1),"invalid packets cannot start combat")
    passed+=1
    return {passed=passed}
end
