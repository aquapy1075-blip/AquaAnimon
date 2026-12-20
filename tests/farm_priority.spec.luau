return function(source)
    source=source:gsub('\r\n','\n')
    local first=assert(source:find('function trainers.farmMode(mode)',1,true))
    local last=assert(source:find('\nend',first,true))+3
    local factory=assert(loadstring([[return function(ctx)
        local opt={farm=true}
        local trainers={on=true,wild={session={}},weed={},seaFarm={}}
        trainers.stop=function() trainers.on=false;ctx.stops=(ctx.stops or 0)+1 end
        local anchor,bush,avoid,lockedArea={},{},{},{}
        local switches={farm={value=true},npc={value=true}}
        for key,switch in pairs(switches) do
            switch.ui={Set=function(_,value) ctx[key]=value end}
        end
        ]]..source:sub(first,last)..[[
        return trainers,opt,switches
    end]]))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local ctx={};local t,o,s=factory(ctx)
    t.farmMode('npc')
    check(not o.farm and not s.farm.value and ctx.farm==false,'enabling NPC disables Wild state and its UI switch')
    check(not t.wild.session and not t.weed and not t.seaFarm,'NPC selection clears old Wild navigation state')
    check(t.on and not ctx.stops,'switching to NPC does not stop NPC itself')
    ctx={};t,o,s=factory(ctx);t.farmMode('wild')
    check(not t.on and not s.npc.value and ctx.npc==false and ctx.stops==1,'enabling Wild stops NPC and clears its UI switch')
    check(o.farm,'switching to Wild does not turn Wild off')
    check(source:find('if k=="farm" and v then trainers.farmMode("wild") end',1,true)~=nil,'Wild toggle invokes exclusive mode selection')
    local npcFirst=assert(source:find('switches.npc.ui=npcPage:Toggle(',1,true))
    local npcLast=assert(source:find('toggle(npcPage,"Repeat NPC"',npcFirst,true))
    local npc=source:sub(npcFirst,npcLast)
    check(select(2,npc:gsub('trainers%.farmMode%("npc"%)',''))==2,'NPC toggle and resumed NPC startup both disable Wild')
    check(source:find('local order={"Dabura","Krampus","Raid","Giant"}',1,true)~=nil,'Krampus joins the raid tier while retaining Dabura above normal Raid above Giant')
    local updateFirst=assert(source:find('local function update()',1,true))
    local update=source:sub(updateFirst)
    check(assert(update:find('if drops.runPriority()',1,true))<assert(update:find('if trainers.hunt.tick()',1,true)),'event actions keep priority above all boss checks')
    check(assert(update:find('if trainers.hunt.tick()',1,true))<assert(update:find('if trainers.on then trainers.step',1,true)),'idle NPC work is reached only after the boss scheduler yields')
    return {passed=checks}
end
