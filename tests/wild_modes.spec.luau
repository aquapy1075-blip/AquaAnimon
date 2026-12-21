-- Pass the controller source; no Roblox client or controller startup is needed.
return function(source)
    local labels={"Shiny Mode","Legend Mode","Signature Mode","Item Mode","Horde Mode"}
    local function extract(name)
        local first=assert(source:find("function trainers."..name.."(",1,true),name)
        local last=assert(source:find("\nend",first,true),name.." end")
        return source:sub(first,last+3)
    end
    local pieces={"local trainers={wild={labels={\"Shiny Mode\",\"Legend Mode\",\"Signature Mode\",\"Item Mode\",\"Horde Mode\"}}}"}
    for _,name in ipairs({"normalizeWildModes","wildModeDecision","wildMonFacts","wildGroupFacts"}) do
        table.insert(pieces,extract(name))
    end
    table.insert(pieces,"return trainers")
    local helpers=assert(loadstring(table.concat(pieces,"\n")))()
    local checks=0
    local function check(value,message)
        checks+=1
        assert(value,message)
    end
    for selected=0,31 do
        local modes={}
        for i,label in ipairs(labels) do if bit32.band(selected,2^(i-1))~=0 then table.insert(modes,label) end end
        for observed=0,31 do
            local facts={}
            for i,label in ipairs(labels) do facts[label]=bit32.band(observed,2^(i-1))~=0 end
            local expected=selected==0 and "off" or (bit32.band(selected,observed)~=0 and "keep" or "run")
            check(helpers.wildModeDecision(modes,facts)==expected,"OR combination "..selected.."/"..observed)
        end
    end
    for _,label in ipairs(labels) do
        check(helpers.wildModeDecision({label},{})=="wait","unknown must not run: "..label)
        check(helpers.wildModeDecision({label},{[label]=false})=="run","confirmed mismatch: "..label)
    end
    check(helpers.wildModeDecision({"Shiny Mode","Item Mode"},{["Item Mode"]=true})=="keep","one match overrides another unknown mode")
    check(#helpers.normalizeWildModes(nil)==0,"old configs default to no filter")
    check(#helpers.normalizeWildModes({"Unknown"})==0,"unknown mode removed")
    check(table.concat(helpers.normalizeWildModes({"Item Mode","Shiny Mode","Item Mode"}),",")=="Shiny Mode,Item Mode","normalize order and duplicates")
    check(#helpers.normalizeWildModes({["Horde Mode"]=true,["Item Mode"]=false})==1,"keyed dropdown selections")
    local normal={speciesId=17,name="Teen Vessel",shiny=false}
    local facts=helpers.wildMonFacts(normal,{})
    check(facts["Shiny Mode"]==false and facts["Legend Mode"]==false and facts["Item Mode"]==false,"ordinary encounter")
    check(helpers.wildMonFacts({},{})["Item Mode"]==nil,"incomplete payload is unknown, not itemless")
    check(helpers.wildMonFacts(normal,nil)["Legend Mode"]==nil,"missing tag metadata waits")
    local data={Anidex={[160]={ability="SniperKing"}},Abilities={IronWall={tier="common"},OtherSignature={tier="signature"}}}
    local mon={speciesId=160,name="Longnose",ability="IronWall"}
    check(helpers.wildMonFacts(mon,{},data)["Signature Mode"]==false,"live Longnose IronWall sample is not species signature SniperKing")
    mon.ability="Signature"
    check(helpers.wildMonFacts(mon,{},data)["Signature Mode"]==true,"native Signature sentinel")
    mon.ability="SniperKing"
    check(helpers.wildMonFacts(mon,{},data)["Signature Mode"]==true,"actual rolled ability equals species signature")
    mon.ability="OtherSignature"
    check(helpers.wildMonFacts(mon,{},data)["Signature Mode"]==true,"signature tier is recognized")
    for _,ability in ipairs({false,"","Unknown",12}) do
        mon.ability=ability
        check(helpers.wildMonFacts(mon,{},data)["Signature Mode"]==nil,"unknown ability waits: "..tostring(ability))
    end
    mon.ability=nil
    check(helpers.wildMonFacts(mon,{},data)["Signature Mode"]==nil,"species signature definition alone never proves the actual roll")
    check(helpers.wildGroupFacts({{["Signature Mode"]=false},{}},true)["Signature Mode"]==nil,"missing horde member ability prevents fleeing")
    check(helpers.wildGroupFacts({{["Signature Mode"]=true},{}},true)["Signature Mode"]==true,"any confirmed signature protects the horde")
    check(helpers.wildMonFacts(normal,{"legendary"})["Legend Mode"]==true,"game Legendary tag")
    check(helpers.wildMonFacts(normal,{"mythic"})["Legend Mode"]==true,"Mythic counts as Legend Mode")
    check(helpers.wildMonFacts(normal,{"limited"})["Legend Mode"]==true,"Limited counts as Legend Mode")
    for _,tags in ipairs({{"mythic"},{"limited"},{"mythic","limited"},{"legendary","prerelease"}}) do
        local legendFacts=helpers.wildMonFacts(normal,tags)
        check(helpers.wildModeDecision({"Legend Mode"},legendFacts)=="keep","expanded legend tags never flee")
        local hordeFacts=helpers.wildGroupFacts({facts,legendFacts},true)
        check(hordeFacts["Legend Mode"]==true,"expanded legend tags protect horde")
    end
    check(helpers.wildMonFacts(normal,{"prerelease","event"})["Legend Mode"]==false,"other tags do not imply legend")
    local icyHot={speciesId=243,name="Icy-Hot",shiny=false}
    local icyFacts=helpers.wildMonFacts(icyHot,{})
    check(icyFacts["Legend Mode"]==true,"Icy-Hot species override counts as legend without native tags")
    check(helpers.wildMonFacts(icyHot,nil)["Legend Mode"]==true,"Icy-Hot override does not depend on native tag availability")
    check(helpers.wildModeDecision({"Legend Mode"},icyFacts)=="keep","Legend Mode never flees Icy-Hot")
    check(helpers.wildGroupFacts({facts,icyFacts},true)["Legend Mode"]==true,"Icy-Hot protects its horde")
    check(helpers.wildMonFacts({speciesId=244,name="Icy-Hot"},{})["Legend Mode"]==false,"Icy-Hot override uses species ID, not name")
    check(helpers.wildMonFacts(normal,{"shiny"})["Shiny Mode"]==true,"shiny tag")
    for _,item in ipairs({"Haki","ShadowCell"}) do
        local mon=table.clone(normal); mon.heldItem=item
        check(helpers.wildMonFacts(mon,{})["Item Mode"]==true,"held item "..item)
    end
    check(helpers.wildMonFacts({speciesId=17,name='Teen Vessel',carriedItem='Mushroom',carriedCount=3},{})['Item Mode']==true,'visible carried loot is an Item Mode match even without held equipment')
    check(helpers.wildMonFacts({speciesId=17,name='Teen Vessel',heldItem='',carriedItem='Mushroom'},{})['Item Mode']==true,'empty heldItem cannot mask carriedItem')
    check(helpers.wildMonFacts({speciesId=17,name='Teen Vessel',heldItem='Haki',carriedItem=''},{})['Item Mode']==true,'equipment remains a match when carried loot is empty')
    check(helpers.wildMonFacts({speciesId=17,name='Teen Vessel',heldItem='None',carriedItem='None'},{})['Item Mode']==false,'both absent item sentinels permit filtering')
    for _,item in ipairs({"","None",false,0}) do
        local mon=table.clone(normal); mon.heldItem=item
        check(helpers.wildMonFacts(mon,{})["Item Mode"]==false,"empty item sentinel")
    end
    local group=helpers.wildGroupFacts({facts,helpers.wildMonFacts(normal,{"shiny"})},true)
    check(group["Horde Mode"] and group["Shiny Mode"],"aggregate any shiny in a horde")
    check(helpers.wildGroupFacts({facts},true)["Horde Mode"]==false,"one foe is not a horde")
    check(helpers.wildGroupFacts({facts,{}},true)["Item Mode"]==nil,"unknown group member cannot cause a false rejection")
    local runtime={extract("wildModeActive"),extract("wildModeStep"),extract("wildCatch"),extract("wildSignatureCatch"),extract("skipHorde")}
    local factory=assert(loadstring([[return function(ctx)
        local trainers,opt,player=ctx.trainers,ctx.opt,ctx.player
        local paused=false
        local function inBattle() return ctx.inBattle end
        local function ready() return ctx.ready end
        local function halt() end
        local function say(s) ctx.status=s end
        local function at(x,...) for i=1,select("#",...) do if not x then return end; x=x[select(i,...)] end; return x end
        local function require() return {} end
        local game={GetService=function() return {} end}
        ]]..table.concat(runtime,"\n").."\nreturn trainers end"))()
    local ctx={inBattle=true,ready=true,runs=0,reads=0,alerts=0,advances=0,attrs={BattleKind="wild"},opt={farm=true,wildModes={"Item Mode"},skipHorde=true}}
    ctx.player={GetAttribute=function(_,name) return ctx.attrs[name] end}
    ctx.model={}
    ctx.facts=facts
    ctx.trainers={wild={labels=labels},hunt={},wildModeDecision=helpers.wildModeDecision}
    ctx.trainers.wildSnapshot=function()
        ctx.reads+=1
        if ctx.noSnapshot then return end
        return {model=ctx.model,facts=ctx.facts,names="Legend target"}
    end
    ctx.trainers.advanceBattle=function() ctx.advances+=1 end
    ctx.trainers.runFromBattle=function(_,guard)
        if ctx.beforeEscape then
            ctx.facts=ctx.beforeEscape;ctx.beforeEscape=nil
            ctx.escapeBlocked=not guard()
            return true
        end
        check(guard==nil or guard(),"escape guard must still match this encounter")
        ctx.runs+=1
        return true
    end
    ctx.trainers.hordeAlert=function() ctx.alerts+=1 end
    ctx.trainers.debug=function() end
    ctx.trainers.hordeCheck=function() return "run","3" end
    local t=factory(ctx)
    check(t.wildModeStep() and ctx.runs==1,"itemless wild runs before combat")
    t.wild.session=nil; ctx.facts={["Item Mode"]=true,["Shiny Mode"]=false,["Legend Mode"]=false,["Horde Mode"]=false}
    check(not t.wildModeStep(),"item encounter enters combat")
    local reads=ctx.reads
    ctx.facts=facts
    check(not t.wildModeStep() and ctx.reads==reads,"do not flee when a held item is consumed during the accepted battle")
    t.wild.session=nil
    check(t.wildModeStep() and ctx.runs==2,"new encounter is classified again")
    ctx.facts={['Item Mode']=true}
    check(not t.wildModeStep() and ctx.runs==2,'late carried-item metadata upgrades a cached run decision to keep')
    t.wild.session=nil;ctx.facts=facts;ctx.beforeEscape={['Item Mode']=true}
    check(t.wildModeStep() and ctx.escapeBlocked and ctx.runs==2,'item arriving after classification blocks Run at the input guard')
    t.wild.session=nil; ctx.facts={}
    check(t.wildModeStep() and ctx.runs==2 and ctx.advances>0,"unknown data allows intro dialogue, not attacking or fleeing")
    t.wild.session=nil; ctx.noSnapshot=true
    check(t.wildModeStep() and ctx.runs==2,"wait for current enemy metadata")
    ctx.noSnapshot=false; t.wild.session=nil
    ctx.opt.wildModes={"Shiny Mode","Item Mode"};ctx.facts={["Shiny Mode"]=true,["Item Mode"]=false}
    check(not t.wildModeStep() and t.wildCatch(ctx.model),"shiny mode catches an unlisted species")
    check(not t.wildCatch({}),"catch guard rejects a different model")
    ctx.opt.wildModes={"Legend Mode"};t.wild.session=nil;ctx.facts={["Legend Mode"]=true,["Shiny Mode"]=false}
    check(not t.wildModeStep() and t.wildCatch(ctx.model),"legend mode catches without Target Species selection")
    ctx.attrs.BattleKind="horde";t.wild.session=nil
    check(t.wildModeStep() and ctx.alerts==1,"legend hordes pause for manual catching")
    ctx.opt.wildModes={"Horde Mode"};t.wild.session=nil
    ctx.facts={["Horde Mode"]=true,["Shiny Mode"]=false,["Legend Mode"]=false,["Item Mode"]=false}
    check(not t.wildModeStep(),"normal matching horde enters combat")
    check(not t.skipHorde(),"matching modes override the old Run from Hordes switch")
    ctx.opt.wildModes={"Shiny Mode"};t.wild.session=nil
    check(t.wildModeStep() and ctx.runs==3,"unmatched horde runs even if other horde logic could hold")
    ctx.attrs.BattleKind="trainer"
    check(not t.wildModeStep(),"trainer battles are excluded")
    ctx.attrs.BattleKind="wild"
    for _,flag in ipairs({"on","eventFight","raidDrop"}) do
        t[flag]=true
        check(not t.wildModeStep(),"exclude "..flag)
        t[flag]=nil
    end
    t.hunt.session={};check(not t.wildModeStep(),"exclude boss sessions");t.hunt.session=nil
    ctx.attrs.InRaid=true;check(not t.wildModeStep(),"exclude raids");ctx.attrs.InRaid=nil
    ctx.opt.sideQuest=true;check(not t.wildModeStep(),"exclude quests");ctx.opt.sideQuest=false
    ctx.opt.farm=false;check(not t.wildModeStep(),"do not filter manual wild battles");ctx.opt.farm=true
    ctx.opt.wildModes={};check(not t.wildModeStep(),"no selected mode preserves legacy behavior")
    ctx.opt.wildModes={"Item Mode"};ctx.ready=false
    local runs=ctx.runs
    check(t.wildModeStep() and ctx.runs==runs,"no input while focus is in a textbox or game menu")
    check(source:find("if trainers.wildModeStep() then return end",1,true)<source:find("if trainers.skipHorde() then return end",1,true),"filter precedes legacy horde decisions")
    check(source:find("automatic or opt.catch or #picks()>0 or trainers.wildCatch(enemy)",1,true)~=nil,"mode catching does not require Auto Battle")
    ctx.ready=true;ctx.opt.shinyFilter=true;ctx.opt.wildModes={"Item Mode"};ctx.attrs.BattleKind="wild"
    t.shinyCatchAllowed=function() return false end
    t.wild.session=nil;ctx.facts={["Shiny Mode"]=true,["Item Mode"]=false}
    check(t.wildModeStep() and ctx.runs==runs,"unselected shiny is held even when the active farming mode has no match")
    t.wild.session=nil;ctx.facts={["Shiny Mode"]=false,["Item Mode"]=false}
    ctx.beforeEscape={["Shiny Mode"]=true,["Item Mode"]=false};ctx.escapeBlocked=false
    check(t.wildModeStep() and ctx.escapeBlocked and ctx.runs==runs,"late shiny metadata blocks a pending Run when shiny filtering is enabled")
    ctx.attrs.BattleKind="horde";t.wild.session=nil
    check(t.wildModeStep() and ctx.runs==runs,"shiny hordes are held for manual selection, not discarded by other farming modes")
    ctx.attrs.BattleKind="wild";ctx.opt.wildModes={"Shiny Mode"};t.wild.session=nil
    t.shinyCatchAllowed=function() return true end
    check(not t.wildModeStep() and t.wildCatch(ctx.model),"selected shiny still reaches the normal catch path")
    ctx.opt.shinyFilter=false;ctx.opt.wildModes={"Signature Mode"};t.wild.session=nil
    ctx.facts={["Signature Mode"]=true,["Shiny Mode"]=false}
    check(not t.wildModeStep() and t.wildCatch(ctx.model),"signature mode catches matching single enemies without species selection")
    check(t.wildSignatureCatch(ctx.model) and not t.wildSignatureCatch({}),"only the accepted signature target bypasses weakening")
    check(source:find('rarity=="normal" and not trainers.wildSignatureCatch(enemy) and not visible(picker)',1,true)~=nil,"Signature Mode never attacks to weaken, even when Weaken is enabled")
    ctx.attrs.BattleKind="horde";t.wild.session=nil
    local alerts=ctx.alerts
    check(t.wildModeStep() and ctx.alerts==alerts+1,"signature horde pauses for manual catching")
    ctx.attrs.BattleKind="wild";t.wild.session=nil;ctx.facts={}
    local before=ctx.runs
    check(t.wildModeStep() and ctx.runs==before,"missing signature roll waits instead of running")
    t.wild.session=nil;ctx.facts={["Signature Mode"]=false};ctx.beforeEscape={["Signature Mode"]=true}
    check(t.wildModeStep() and ctx.escapeBlocked and ctx.runs==before,"late signature metadata cancels a pending flee")
    ctx.opt.wildModes={"Signature Mode","Item Mode"};t.wild.session=nil
    ctx.facts={["Item Mode"]=true}
    check(t.wildModeStep() and ctx.runs==before,"Item OR match cannot authorize an attack while signature metadata is missing")
    ctx.facts={["Signature Mode"]=true,["Item Mode"]=true,["Shiny Mode"]=false}
    check(not t.wildModeStep() and t.wildSignatureCatch(ctx.model),"cached OR keep refreshes missing signature data and switches to catch without attacking")
    local escapeFactory=assert(loadstring([[return function(ctx)
        local paused=false
        local pg=ctx.pg
        local player={GetAttribute=function(_,key) return ctx.attrs[key] end}
        local function ready() return ctx.ready end
        local function say(s) ctx.status=s end
        local function battleUI() return ctx.battle end
        local function mainUI() return ctx.main end
        local function at(x,...) for i=1,select("#",...) do if not x then return end; x=x[select(i,...)] end; return x end
        local function visible(x) return x and x.visible==true end
        local function usable(x) return visible(x) and x.enabled~=false end
        local function click(x,guard) if x and (not guard or guard()) then table.insert(ctx.clicks,x.name) end end
        local function advance() ctx.advanced+=1 end
        local function autoSwap() ctx.swapped+=1 end
        local trainers={
            continueText=function() ctx.continued+=1 end,
            advanceBattle=function() ctx.advanced+=1 end,
        }
        ]]..extract("runFromBattle").."\nreturn trainers.runFromBattle end"))()
    local ui={ready=true,attrs={},clicks={},advanced=0,swapped=0,continued=0,main={},pg={World={DialogueBubble={}}}}
    ui.battle={visible=true,Buttons={Run={name="Run",visible=true,GetAttribute=function(self,key) return self[key] end}}}
    local escape=escapeFactory(ui)
    check(escape("test") and ui.clicks[1]=="Run","click Run for rejected encounters")
    ui.clicks={};escape("test",function() return false end)
    check(#ui.clicks==0,"changed encounter blocks stale Run clicks")
    ui.attrs.BattleNoRun=true;escape("test")
    check(#ui.clicks==0,"respect the game's no-run flag")
    ui.attrs.BattleNoRun=nil
    ui.main.Box={visible=true,QuestionPanel={Question={visible=true,Text="RUN AWAY?"}},YesButton={name="Yes",visible=true}}
    escape("test")
    check(ui.clicks[1]=="Yes","accept only the Run confirmation")
    ui.clicks={};ui.main.Box.QuestionPanel.Question.Text="BUY ITEM?";escape("test")
    check(#ui.clicks==0,"never confirm an unrelated purchase or prompt")
    ui.main.Box=nil
    ui.battle.MovePanel={BackBtn={name="Back",visible=true}}
    escape("test")
    check(ui.clicks[1]=="Back","close MovePanel before trying Run")
    ui.battle.MovePanel=nil
    ui.pg.World.DialogueBubble.Bubble={visible=true,TextBox={TextClip={DialogueText={Text="A wild Animon appeared!"}}}}
    escape("test")
    check(ui.advanced==1,"do not deadlock on intro dialogue behind a visible Run button")
    ui.battle.Buttons.Run._asking=true;escape("test")
    check(ui.continued==1,"continue the Run confirmation dialogue")
    ui.ready=false;ui.clicks={};escape("test")
    check(#ui.clicks==0,"no UI input while not ready")
    return {passed=checks,modeCombinations=1024}
end
