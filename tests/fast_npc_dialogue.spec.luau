return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local active,paused,travelling=ctx.active~=false,ctx.paused==true,ctx.travelling==true
        local opt=ctx.opt
        local recovery=ctx.recovery or {}
        local trainers={on=ctx.on~=false,target=ctx.npc,zone='Map1(TimberTown)',hunt=ctx.hunt or {},pawn=ctx.pawn,
            eventFight=ctx.eventFight,eventLoot=ctx.eventLoot,raidDrop=ctx.raidDrop}
        trainers.belongs=function()
            ctx.belongsCalls=(ctx.belongsCalls or 0)+1
            return ctx.belongs~=false and not (ctx.changeOnRecheck and ctx.belongsCalls>=2)
        end
        trainers.label=function() return 'Trainers / Bob' end
        local os={clock=function() return ctx.now end}
        local player={GetAttribute=function(_,key) return ctx.attrs[key] end}
        local function inBattle() return ctx.battle==true end
        local function ready() return ctx.ready~=false end
        local function currentMap() return ctx.map end
        local function rig() return ctx.root end
        local function visible(x) return x and x.visible~=false end
        local function usable(x) return visible(x) and x.usable~=false end
        local function mainUI() return ctx.confirm end
        local function at(x,...) for i=1,select('#',...) do if not x then return end;x=x[select(i,...)] end;return x end
        local close={IsA=function(_,kind) return kind==(ctx.eventType or 'BindableEvent') end,Fire=function()
            if ctx.fireError then error('event removed') end
            ctx.fires+=1
            if ctx.nativeTyping then ctx.nativeTyping=false
            elseif ctx.nativeWaiting then ctx.advances=(ctx.advances or 0)+1 end
        end}
        local rs={Dialogue_ForceClose=not ctx.noEvent and close or nil}
        local game={GetService=function() return rs end}
        local pg={World={DialogueBubble={Bubble=ctx.bubble}}}
        ]]..extract('fastNPCAllowed')..'\n'..extract('fastNPCStep')..[[
        return trainers
    end]]))()
    local function context()
        local ctx={now=100,fires=0,attrs={DialogueOpen=true},npcAttrs={Talking=true,TrainerParty='Bob'},
            opt={fastNPCDialogue=true,npcChoices={['Map1(TimberTown)']={'Trainers / Bob'}}},map={Name='Map1(TimberTown)'},confirm={}}
        local position=setmetatable({},{__sub=function() return {Magnitude=ctx.distance or 4} end})
        ctx.root={Position=position}
        ctx.npc={Parent=true,IsA=function(_,kind) return kind=='Model' end,GetAttribute=function(_,key) return ctx.npcAttrs[key] end,
            FindFirstChild=function() return not ctx.noNpcRoot and {Position=position} or nil end}
        ctx.bubble={Parent={GetDescendants=function() return ctx.buttons or {} end}}
        return ctx
    end
    local ctx=context();local t=factory(ctx)
    check(t.fastNPCAllowed(ctx.bubble),'selected Auto NPC trainer with native Talking ownership is eligible')
    check(t.fastNPCStep() and ctx.fires==1,'native dialogue event is used without virtual mouse input')
    ctx.now=100.1
    check(t.fastNPCStep() and ctx.fires==1,'pulse cooldown suppresses duplicate heartbeat/main-loop calls')
    ctx.now=100.16
    check(t.fastNPCStep() and ctx.fires==2,'a later pulse wakes a click waiter missed during typewriter completion')
    ctx.now=113
    check(not t.fastNPCStep() and ctx.fires==2,'continuous dialogue acceleration is bounded to twelve seconds then normal input can resume')
    ctx=context();t=factory(ctx);t.fastNPCStep();t.fastNPCSession.pulses=60;ctx.now+=.2
    check(not t.fastNPCStep() and ctx.fires==1,'sixty-pulse ceiling bounds native-event requests')
    ctx=context();ctx.nativeTyping=true;t=factory(ctx);t.fastNPCStep()
    check(not ctx.nativeTyping and not ctx.advances,'first native event reveals text without falsely claiming the dialogue advanced')
    ctx.nativeWaiting=true;ctx.now+=.16;t.fastNPCStep()
    check(ctx.advances==1,'second native pulse advances only after the native click waiter is listening')
    local cases={
        {'manual NPC interaction',function(c) c.on=false end},
        {'paused',function(c) c.paused=true end},
        {'unloaded',function(c) c.active=false end},
        {'option disabled',function(c) c.opt.fastNPCDialogue=false end},
        {'textbox/menu focus',function(c) c.ready=false end},
        {'travel',function(c) c.travelling=true end},
        {'active battle',function(c) c.battle=true end},
        {'raid lobby',function(c) c.attrs.InRaid=true end},
        {'no native dialogue',function(c) c.attrs.DialogueOpen=false end},
        {'story dialogue',function(c) c.attrs.StoryScene='StoryOne' end},
        {'side quest',function(c) c.opt.sideQuest=true end},
        {'pending heal',function(c) c.recovery={pending=true} end},
        {'running heal',function(c) c.recovery={running=true} end},
        {'heal lock',function(c) c.recovery={locked=true} end},
        {'boss preparation',function(c) c.hunt={busy=true} end},
        {'boss session',function(c) c.hunt={session={}} end},
        {'raid catch',function(c) c.raidDrop={} end},
        {'event battle',function(c) c.eventFight=true end},
        {'event rewards',function(c) c.eventLoot={} end},
        {'Pawn Shop',function(c) c.pawn={busy=true} end},
        {'wrong native speaker',function(c) c.npcAttrs.Talking=false end},
        {'nurse',function(c) c.npcAttrs.NurseHeal=true end},
        {'shop NPC',function(c) c.npcAttrs.PawnShopNPC=true end},
        {'nontrainer',function(c) c.npcAttrs.TrainerParty=nil end},
        {'unselected trainer',function(c) c.opt.npcChoices[c.map.Name]={} end},
        {'different map',function(c) c.map.Name='OtherMap' end},
        {'outside trainer group',function(c) c.belongs=false end},
        {'distant trainer',function(c) c.distance=40 end},
        {'missing root',function(c) c.root=nil end},
        {'missing NPC root',function(c) c.noNpcRoot=true end},
        {'hidden bubble',function(c) c.bubble.visible=false end},
        {'confirmation',function(c) c.confirm.Box={} end},
        {'Yes choice',function(c) c.buttons={{Name='YesButton'}} end},
        {'No choice',function(c) c.buttons={{Name='NoButton'}} end},
        {'missing native event',function(c) c.noEvent=true end},
        {'wrong event class',function(c) c.eventType='RemoteEvent' end},
    }
    for _,case in ipairs(cases) do
        ctx=context();case[2](ctx);t=factory(ctx)
        check(not t.fastNPCStep() and ctx.fires==0,'no acceleration for '..case[1])
    end
    ctx=context();ctx.changeOnRecheck=true;t=factory(ctx)
    check(not t.fastNPCStep() and ctx.fires==0,'speaker/target ownership is rechecked immediately before the native event')
    ctx=context();ctx.fireError=true;t=factory(ctx)
    check(not t.fastNPCStep(),'removed native event falls back to normal dialogue input')
    ctx=context();t=factory(ctx);t.fastNPCStep();ctx.npcAttrs.Talking=false
    check(not t.fastNPCStep() and t.fastNPCSession==nil,'native dialogue closing clears the acceleration session')
    ctx=context();ctx.npcAttrs.TrainerParty=nil;ctx.npcAttrs.TrainerSpeciesId=17;t=factory(ctx)
    check(t.fastNPCStep(),'species-based trainers are supported like party-based trainers')
    check(source:find('toggle(npcPage,"Fast NPC Dialogue","fastNPCDialogue"',1,true)~=nil,'feature is visible only under Trainers settings')
    check(source:find('pcall(trainers.fastNPCStep)',1,true)~=nil,'heartbeat errors cannot stop the farming scheduler')
    check(not extract('fastNPCStep'):find('FireServer',1,true),'fast dialogue does not start a battle or skip server handoff itself')
    check(not extract('fastNPCStep'):find('SetAttribute',1,true),'native flags and global text-speed preferences are never forced')
    check(extract('rematch'):find('REMATCH%s*%?%s*$',1,true)~=nil,'Yes still requires the native rematch prompt')
    return {passed=checks}
end
