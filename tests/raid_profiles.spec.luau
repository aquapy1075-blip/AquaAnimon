-- Per-boss storage, config read-back and selector refresh without touching real config files.
return function(source)
    source=source:gsub("\r\n","\n")
    local function extract(name)
        local first=assert(source:find("function trainers."..name.."(",1,true),name)
        local last=assert(source:find("\nend",first,true),name.." end")
        return source:sub(first,last+3)
    end
    local helpers=assert(loadstring("local trainers={}\n"..extract("buildRaidProfile").."\n"..extract("raidProfilesEqual").."\n"..extract("raidProfileText").."\nreturn trainers"))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local ids={"a1","a2"}
    local units={{name="Alpha",moves={{id="MoveA"},{id="MoveB"}}},{name="Beta",moves={{id="MoveC"}}}}
    local team=assert(helpers.buildRaidProfile(ids,units))
    check(team.ids~=ids and team.units[1]~=units[1],"snapshot does not alias game tables")
    check(team.units[1].moves[1]=="MoveA","persist move IDs, not live move objects")
    ids[1]="changed";units[1].moves[1].id="changed"
    check(team.ids[1]=="a1" and team.units[1].moves[1]=="MoveA","future game updates cannot mutate saved snapshots")
    team.units[1].order="121"
    local copy=assert(helpers.buildRaidProfile(team.ids,team.units,team))
    check(copy.units[1].order=="121","same PID and moves preserve per-boss macro")
    copy.units[1].order="2"
    check(team.units[1].order=="121","macro edits do not mutate the previous saved team")
    copy.units[1].moves[1]="Different"
    local changed=assert(helpers.buildRaidProfile(copy.ids,copy.units,team))
    check(changed.units[1].order==nil,"changed moves reset old macro")
    copy.ids[1]="new-unit"
    check(helpers.buildRaidProfile(copy.ids,team.units,team).units[1].order==nil,"different PID does not inherit a macro")
    check(helpers.buildRaidProfile({},{} )==nil,"empty party rejected")
    check(helpers.buildRaidProfile({"a"},units)==nil,"incomplete snapshot rejected")
    check(helpers.buildRaidProfile({1,"1"},team.units)==nil,"duplicate persistent IDs rejected")
    check(helpers.buildRaidProfile({"a"},{{name="No moves",moves={}}})==nil,"missing moves rejected")
    check(helpers.buildRaidProfile({"a"},{{name="Bad move",moves={{}}}})==nil,"incomplete move metadata rejected")
    check(helpers.buildRaidProfile({"a"},{{name="Valid",moves={"MoveA"}}},{ids={"a"},units={false}})~=nil,"malformed old profile cannot break a new save")
    local roundTrip=assert(helpers.buildRaidProfile(team.ids,team.units,team))
    check(helpers.raidProfilesEqual(team,roundTrip),"structural config round-trip equality")
    for _,field in ipairs({"name","order"}) do
        local other=assert(helpers.buildRaidProfile(team.ids,team.units,team))
        other.units[1][field]="different"
        check(not helpers.raidProfilesEqual(team,other),"verify saved "..field)
    end
    roundTrip.ids[1]="wrong"
    check(not helpers.raidProfilesEqual(team,roundTrip),"verify saved persistent IDs")
    roundTrip=assert(helpers.buildRaidProfile(team.ids,team.units,team));roundTrip.units[1].moves[1]="wrong"
    check(not helpers.raidProfilesEqual(team,roundTrip),"verify saved move IDs")
    check(not helpers.raidProfilesEqual(team,{}),"missing saved data fails verification")
    check(helpers.raidProfileText("Raid/Blood Commander",team):find("Raid/Blood Commander",1,true)~=nil,"summary identifies the selected boss")
    check(helpers.raidProfileText("Raid/Goliath",nil)=="Raid/Goliath • No party saved","unsaved boss never shows another boss's team")
    local teamB=assert(helpers.buildRaidProfile({"b1"},{{name="Other Team",moves={"MoveX"}}}))
    local initial={["Raid/Blood Commander"]=team,["Raid/Beast King"]=teamB,["Dabura/1"]=team,["Giant/1"]=teamB}
    local ctx={opt={raidProfiles=table.clone(initial)},writes=0,reads=0}
    local persistFactory=assert(loadstring([[return function(ctx,helpers)
        local trainers={raidProfilesEqual=helpers.raidProfilesEqual}
        local opt=ctx.opt
        local file="isolated-test.json"
        local function saveConfig()
            ctx.writes+=1
            if ctx.writeError then error("write failed") end
            local profiles={}
            for key,profile in pairs(opt.raidProfiles) do profiles[key]=assert(helpers.buildRaidProfile(profile.ids,profile.units,profile)) end
            ctx.disk={raidProfiles=profiles}
            if ctx.mismatch then ctx.disk.raidProfiles[ctx.mismatch]=nil end
        end
        local function readfile(path)
            assert(path==file)
            ctx.reads+=1
            if ctx.readError then error("read failed") end
            return "test JSON"
        end
        local http={JSONDecode=function() return ctx.disk end}
        ]]..extract("persistRaidProfile").."\nreturn trainers.persistRaidProfile end"))()
    local persist=persistFactory(ctx,helpers)
    check(persist("Raid/Ant King",teamB),"save a separate Ant King team")
    check(ctx.writes==1 and ctx.reads==1,"success requires writing and reading config back")
    check(ctx.opt.raidProfiles["Raid/Blood Commander"]==team,"Ant King save preserves Blood Commander")
    check(ctx.opt.raidProfiles["Raid/Beast King"]==teamB,"preserve Beast King")
    check(ctx.opt.raidProfiles["Dabura/1"]==team and ctx.opt.raidProfiles["Giant/1"]==teamB,"preserve Giant and Dabura")
    check(ctx.disk.raidProfiles["Raid/Ant King"]~=teamB and helpers.raidProfilesEqual(ctx.disk.raidProfiles["Raid/Ant King"],teamB),"read-back is structural, not table identity")
    local reloaded=ctx.disk.raidProfiles
    check(reloaded["Raid/Ant King"].units[1].name=="Other Team" and reloaded["Raid/Blood Commander"].units[1].name=="Alpha","reloading retains distinct boss teams")
    ctx.writeError=true
    check(not persist("Raid/Blood Commander",teamB) and ctx.opt.raidProfiles["Raid/Blood Commander"]==team,"write failure restores the previous boss team")
    ctx.writeError=false;ctx.readError=true
    check(not persist("Raid/Blood Commander",teamB) and ctx.opt.raidProfiles["Raid/Blood Commander"]==team,"read failure is not reported as saved")
    ctx.readError=false;ctx.mismatch="Raid/Goliath"
    check(not persist("Raid/Goliath",teamB) and ctx.opt.raidProfiles["Raid/Goliath"]==nil,"missing config entry fails verification and rolls back")
    ctx.mismatch=nil
    local captured="Raid/Ant King"
    ctx.opt.RaidLoader="Beast King"
    check(persist(captured,team),"save uses the boss selected at click time")
    check(ctx.opt.raidProfiles["Raid/Ant King"]==team and ctx.opt.raidProfiles["Raid/Beast King"]==teamB,"changing selection cannot redirect the in-flight save")
    local first=assert(source:find("local function choice(page,title,k,vals)",1,true))
    local last=assert(source:find("\nend",first,true))
    local choiceCode=source:sub(first,last+3)
    local choiceCtx={opt={RaidLoader="Blood Commander"},renders=0,saves=0}
    local choiceFactory=assert(loadstring([[return function(ctx)
        local opt=ctx.opt
        local trainers={hunt={RaidRender=function() ctx.renders+=1;ctx.shown=opt.RaidLoader end}}
        local function saveConfig() ctx.saves+=1 end
        local function notify() end
        ]]..choiceCode.."\nreturn choice end"))()
    local choose=choiceFactory(choiceCtx)
    choose({Dropdown=function(_,options) choiceCtx.callback=options.Callback end},"Raid Loader","RaidLoader",{})
    choiceCtx.callback("Ant King")
    check(choiceCtx.shown=="Ant King" and choiceCtx.renders==1 and choiceCtx.saves==1,"selecting boss immediately loads its saved team and persists selection")
    choiceCtx.callback({"Beast King"})
    check(choiceCtx.shown=="Beast King" and choiceCtx.renders==2,"array-style dropdown values refresh the correct team")
    choiceCtx.callback("Beast King")
    check(choiceCtx.saves==2,"initial/same-value callbacks do not rewrite config unnecessarily")
    check(source:find('H[b.."Render"]=render\n        render()',1,true)~=nil,"all saved teams render on script load")
    check(source:find('H.GiantRender(); H.DaburaRender(); H.KrampusRender(); H.RaidRender()',1,true)~=nil,"Raid and Krampus participate in periodic selection refresh")
    check(source:find('opt.raidProfiles[targetKey] or profile',1,true)==nil,"detected bosses never fall back to another boss's selected team")
    check(source:find('opt.raidProfiles[profileKey]==profile',1,true)~=nil,"lineup verification uses the detected boss's actual saved key")
    local firstParty=assert(source:find('    local function confirmParty(',1,true))
    local endParty=assert(source:find('    local function key(b)',firstParty,true))
    local confirmCode=source:sub(firstParty,endParty-1)
    local confirmFactory=assert(loadstring([[return function(ctx)
        local function ids() return ctx.poll<ctx.acceptAt and {'old'} or {'saved'} end
        local function party() return {{name='PartnerUnit',moves={{id=ctx.move}}}} end
        local function same(a,b) return a[1]==b[1] end
        local function matches(profile,units) return profile.units[1].moves[1]==units[1].moves[1].id end
        local function waitUntil(test,seconds,valid)
            for i=0,seconds*4 do
                if not valid() then return end
                ctx.poll=i
                local result=test()
                if result then return result end
            end
        end
        ]]..confirmCode..[[
        return function(valid)
            return confirmParty({ids={'saved'},units={{moves={'Mock'}}}},valid or function() return true end)
        end
    end]]))()
    local pending={poll=0,acceptAt=8,move='Mock'}
    check(confirmFactory(pending)()~=nil and pending.poll>=8,'party replication delayed two seconds is awaited instead of falsely reporting changed moves')
    pending={poll=0,acceptAt=99,move='Mock'}
    local confirmed,reason=confirmFactory(pending)()
    check(not confirmed and reason:find('not acknowledged',1,true)~=nil and pending.poll==32,'party switch acknowledgement wait is bounded with a distinct error')
    pending={poll=0,acceptAt=0,move='JudgementVoidSlash'}
    confirmed,reason=confirmFactory(pending)()
    check(not confirmed and reason:find('saved Mock, current JudgementVoidSlash',1,true)~=nil,'real move mismatch reports the precise saved/current values without overwriting team')
    check(not confirmFactory({poll=0,acceptAt=0,move='Mock'})(function() return false end),'cancelled verification cannot confirm a party')
    return {passed=checks}
end
