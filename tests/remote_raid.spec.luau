return function(source)
    source=source:gsub("\r\n","\n")
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local first=assert(source:find("function trainers.raidBossKey(",1,true))
    local last=assert(source:find("\nend",first,true))
    local bosses=assert(source:match("trainers%.raidBosses=(%b{})"))
    local helpers=assert(loadstring("local trainers={raidBosses="..bosses.."}\n"..source:sub(first,last+3).."\nreturn trainers"))()
    for _,name in ipairs(helpers.raidBosses) do check(helpers.raidBossKey(name)=="Raid/"..name,"canonical boss key") end
    check(helpers.raidBossKey("Igris")=="Raid/Blood Commander","legacy Igris name")
    check(helpers.raidBossKey("Beru")=="Raid/Ant King","legacy Beru name")
    check(helpers.raidBossKey("unknown")==nil and helpers.raidBossKey(nil)==nil,"unknown boss cannot borrow a selected team")
    local lineupFirst=assert(source:find("function trainers.raidLineupMatches(",1,true))
    local lineupLast=assert(source:find("\nend",lineupFirst,true))
    local lineup=assert(loadstring("local trainers={}\n"..source:sub(lineupFirst,lineupLast+3).."\nreturn trainers.raidLineupMatches"))()
    for count=1,5 do
        local refs={}
        for i=1,count do refs[i]="p"..i end
        check(lineup({lineup=table.clone(refs)},refs),"server accepts exact saved party size "..count)
        local extra=table.clone(refs);table.insert(extra,"box-extra")
        check(not lineup({lineup=extra},refs),"unsaved recommended units cannot enter the actual lineup")
    end
    check(not lineup({lineup={"p2","p1"}},{"p1","p2"}),"server lineup order must match saved party")
    local availabilityFirst=assert(source:find("function trainers.remoteRaidAvailability(",1,true))
    local availabilityLast=assert(source:find("\nend",availabilityFirst,true))
    helpers.remoteRaidAvailability=assert(loadstring("local trainers={}\n"..source:sub(availabilityFirst,availabilityLast+3).."\nreturn trainers.remoteRaidAvailability"))()
    first=assert(source:find("    local function remoteBossKey()",1,true))
    last=assert(source:find("\n    local function closeRemote",first,true))
    local factory=assert(loadstring([[return function(ctx,trainers)
        local workspace={FindFirstChild=function(_,name) return ctx.objects[name] end}
        local use={IsA=function(_,class) return class=="BindableEvent" end,Fire=function() ctx.opens+=1;ctx.visible=true end}
        local storage={FindFirstChild=function() if not ctx.missingUse then return use end end}
        local game={GetService=function() return storage end}
        local function inspectButton() return {} end
        local function remoteRaidState() return ctx.state end
        local function visible() return ctx.visible end
        local function waitUntil(test) return test() end
        ]]..source:sub(first,last-1)..[[
        return {key=remoteBossKey,open=openRemote}
    end]]))()
    local function model(name)
        return {GetAttribute=function() return name end}
    end
    local ctx={objects={RemoteRaidView={FindFirstChild=function() return model("Ant King") end}},visible=true,opens=0}
    local api=factory(ctx,helpers)
    check(api.key()=="Raid/Ant King","read RaidSpecies from actual scene, not King of Dragons dropdown")
    check(api.open(function() return true end)=="Raid/Ant King" and ctx.opens==0,"reuse existing remote preview")
    ctx.visible=false
    check(api.open(function() return true end)=="Raid/Ant King" and ctx.opens==1,"open preview and wait for actual boss")
    ctx.objects.RaidArenaOverlay={FindFirstChild=function() return model("Beast King") end}
    check(api.key()=="Raid/Beast King","active arena boss overrides an old preview")
    check(api.open(function() return false end)==nil and ctx.opens==1,"cancelled work cannot open another preview")
    ctx.objects={};ctx.visible=true
    check(api.open(function() return true end)==nil,"unknown scene fails closed without using another saved boss")
    ctx.visible=false;ctx.missingUse=true
    check(api.open(function() return true end)==nil and ctx.opens==1,"missing pass UI cannot look like successful entry")
    ctx.state={active=false}
    local key,reason,state=api.open(function() return true end)
    check(key==nil and state=="unavailable" and reason=="No raid right now" and ctx.opens==1,"confirmed absent raid skips preview even when UI is unavailable")
    ctx.state={active=true,kind="event"}
    key,reason,state=api.open(function() return true end)
    check(key==nil and state=="unavailable","event raid alone is not a Remote Raid Pass target")
    ctx.state={noticeOnly=true,active=false}
    key,reason,state=api.open(function() return true end)
    check(key==nil and state==nil,"notice-only packet cannot authorize hopping")
    local prepareFirst=assert(source:find("local function prepare(b,profile,valid",1,true))
    local prepareLast=assert(source:find("function H.pick",prepareFirst,true))
    local prepare=source:sub(prepareFirst,prepareLast-1)
    check(not prepare:find('defs[b].remote and opt.coopRole=="Off"',1,true),"solo and co-op remote raids use the same verified Battle/Ready path")
    check(prepare:find('actualKey~=profileKey',1,true)~=nil,"recheck the actual boss after team preparation")
    check(prepare:find('Raid_Lineup:FireServer(refs,true)',1,true)~=nil,"remote raids submit Ready after verifying lineup")
    check(not source:find("pressButton(",1,true),"no undefined legacy Join-button helper")
    local tickFirst=assert(source:find("    function H.tick()",1,true))
    local tickLast=assert(source:find("\n    H.signature=signature",tickFirst,true))
    local tick=source:sub(tickFirst,tickLast-1)
    local recovery=tick:sub(1,assert(tick:find("if trainers.raidDrop then",1,true))-1)
    check(not recovery:find("prepare(",1,true) and not recovery:find("waitUntil(",1,true),"battle recovery never re-enters a raid or blocks the update loop")
    check(prepare:find("trainers.raidLineupMatches(snapshot,refs)",1,true)<prepare:find("Raid_Lineup:FireServer(refs,true)",1,true),"verify the exact server lineup before Ready")
    return {passed=checks}
end
