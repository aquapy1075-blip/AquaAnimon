return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function recovery.'..name..'(',1,true))
        local last=assert(source:find('\nend',first,true))
        return source:sub(first,last+3)
    end
    local helperFirst=assert(source:find('function trainers.currentRoomName(',1,true))
    local roomHelper=source:sub(helperFirst,assert(source:find('\nend',helperFirst,true))+3)
    local full=assert(loadstring('local recovery={}\n'..extract('full')..'\nreturn recovery.full'))()
    local function party() return {{hp=20,maxHp=20,moves={{pp=5,maxPp=5},{pp=10,maxPp=10}}}} end
    check(full(party()),'full HP and PP accepted')
    for _,value in ipairs({false,{},'unknown'}) do check(not full(value),'unknown party never counts as healed') end
    local data=party();data[1].hp=19
    check(not full(data),'partial HP is not recovered')
    data=party();data[1].moves[1].pp=4
    check(not full(data),'one usable move is not full PP')
    data=party();data[1].maxHp=nil
    check(not full(data),'missing HP cap cannot confirm healing')
    data=party();data[1].moves[1].maxPp=nil
    check(not full(data),'missing PP cap cannot confirm healing')
    data=party();data[1].moves={}
    check(not full(data),'missing move snapshot cannot confirm healing')
    data=party();table.insert(data,{hp=0,maxHp=30,moves={{pp=5,maxPp=5}}})
    check(not full(data),'all party members must recover, not just the selected slot')

    local factory=assert(loadstring([[return function(ctx)
        local active,paused=true,ctx.paused or false
        local opt={healZone='Town',healLocations={}}
        local recovery={pending=true,home=ctx.home,enabled=function() return ctx.enabled~=false end}
        local clock=0
        local os={clock=function() return clock end}
        local mt={}
        local function vec(n) return setmetatable({X=n,Y=0,Z=0},mt) end
        mt.__add=function(a,b) return vec(a.X+b.X) end
        mt.__sub=function(a,b) return vec(a.X-b.X) end
        mt.__mul=function(a,b) return type(a)=='number' and vec(a*b.X) or vec(a.X*b) end
        mt.__index=function(a,k) if k=='Magnitude' then return math.abs(a.X) end end
        local function cf(n) return setmetatable({Position=vec(n)},{__mul=function(a,b) return cf(a.Position.X+b.Position.X) end}) end
        if ctx.savedReturn then recovery.visit={owner='raid',home={cf=cf(ctx.savedReturn),zone='origin'}} end
        local CFrame={new=function(x) return cf(x) end,lookAt=function(pos) return cf(pos.X) end}
        local Vector3={zero=vec(0)}
        local function flat(a,b) return math.abs(a.X-b.X) end
        local root={Position=vec(ctx.staleDialogue and 1024 or ctx.startInside and 1000 or -100),Anchored=false}
        local hum={WalkSpeed=ctx.walkSpeed or 16,Health=100}
        ctx.indoor=ctx.startInside or false
        ctx.currentMap='origin'
        ctx.events={};ctx.clicks=0
        local function event(name) table.insert(ctx.events,name) end
        hum.MoveTo=function(_,pos)
            if pos.X==1032 then assert(hum.WalkSpeed<=16,'indoor walking must not use farm speed boost') end
            if not ctx.blockWalk then root.Position=pos end
            if pos.X==1000 and ctx.indoor and ctx.full then ctx.indoor=false;root.Position=vec(0);event('exit') end
            if pos.X==1032 then event('walk-nurse') end
        end
        local nurse={Position=vec(1030),CFrame={LookVector=vec(1)}}
        local detector={MaxActivationDistance=10}
        local door={Position=vec(1000)}
        local entrance={Parent=true,CFrame=cf(0),Position=vec(0)}
        local world={SharedRooms={['Room(AniCenter)']={Nurse={HumanoidRootPart=nurse,ClickDetector=detector},AniDoor=door}},FindFirstChild=function() return nil end}
        local player={Character={GetPivot=function() return cf(root.Position.X) end}}
        player.GetAttribute=function(_,name)
            if name=='InIndoorArea' then return ctx.indoor or ctx.regionLighting end
            if name=='CurrentRoom' then return ctx.room or (ctx.indoor and 'Room(AniCenter)' or nil) end
            if name=='RestoreRoom' then return ctx.restoreRoom end
            if name=='CurrentMap' then return ctx.currentMap end
            if name=='InRaid' then return ctx.raid end
        end
        player.Character.PivotTo=function(_,target)
            assert(not ctx.indoor,'no teleport allowed inside the healing room')
            if target.Position.X==0 then
                event('entrance')
                if not ctx.noEntry then ctx.indoor=true;root.Position=vec(1000);event('entered') end
            elseif target.Position.X==1033 then root.Position=target.Position;event('direct-nurse')
            else root.Position=target.Position;event('home') end
        end
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local function rig() return root,hum end
        local function currentMap() return {Name=ctx.currentMap} end
        local function inBattle() return false end
        local function halt() event('halt') end
        local function say(message) ctx.status=message end
        local function notify(message) ctx.notice=message end
        local function mainUI() return nil end
        local function visible(x) return x~=nil and ctx.dialogue==true end
        local bubble={FindFirstChild=function()
            return {IsA=function(_,kind) return kind=='TextLabel' end,Text=ctx.refused and "I couldn't heal your Animon just now. Please talk to me again." or 'Your Animon are all healed up!'}
        end}
        local pg={World={DialogueBubble={Bubble=bubble}}}
        local game={GetService=function() return {Dialogue_ForceClose={IsA=function(_,kind) return kind=='BindableEvent' end,Fire=function()
            if ctx.dialogue and not ctx.refused then
                ctx.advanced=true
                event('dialogue')
                if ctx.staleDialogue then ctx.staleDialogue=false;ctx.dialogue=false;hum.WalkSpeed=16 end
                return
            end
            ctx.closeCalls=(ctx.closeCalls or 0)+1
            if ctx.closeCalls<=(ctx.missedCloses or 0) then return end
            ctx.refused=false;ctx.dialogue=false;hum.WalkSpeed=16;event('refusal-closed')
        end}} end}
        local trainers={hunt={recoveryStatus=function(message) ctx.huntStatus=message end},debug=function(_,_,message) ctx.message=message end,continueText=function()
            event('dialogue')
            if ctx.staleDialogue then ctx.staleDialogue=false;ctx.dialogue=false;hum.WalkSpeed=16 end
        end}
        local task={wait=function(seconds)
            clock+=seconds or 0
            if ctx.clickedAt and (not ctx.requireAdvance or ctx.advanced) and not ctx.refused and ctx.clicks>=(ctx.healAttempt or 1) and clock-ctx.clickedAt>=(ctx.healDelay or 5) and not ctx.neverHeal then
                if not ctx.full then event('healed') end
                ctx.full=true;ctx.dialogue=false
            end
        end}
        recovery.confirmed=function(huntCheck) return ctx.full==true and (not huntCheck or huntCheck()) end
        local function fireclickdetector()
            assert((ctx.indoor or ctx.noRoute) and math.abs(root.Position.X-nurse.Position.X)<=4.5,'server heal distance is stricter than ClickDetector activation distance')
            ctx.clicks+=1;ctx.clickedAt=clock;ctx.dialogue=true;event('nurse')
            if ctx.clicks<=(ctx.refuseAttempts or 0) then ctx.refused=true;hum.WalkSpeed=0 end
        end
        local healMaps={Town='town'}
        local function mapPath(dest) if ctx.noRoute then return nil end;return {} end
        local function followMaps() error('healing must not route through map gates') end
        local function healDoor() if not ctx.noRoute then return entrance end end
        local Paths={CreatePath=function()
            if ctx.pathError then error('simulated path service failure') end
            return {Status='success',ComputeAsync=function() end,GetWaypoints=function() return {{Position=vec(ctx.indoor and (ctx.full and 1000 or 1032) or 0)}} end,Destroy=function() end}
        end}
        local Enum={PathStatus={Success='success'},PathWaypointAction={Jump='jump'}}
        player.Character.GetAttribute=function()return nil end
        world.SharedRooms['Room(AniCenter)'].FindFirstChild=function()return nil end
        local function travelTask(fn)fn()end

        recovery.nurseFallback=function() return false end
        ]]..roomHelper..'\n'..extract('nurseStep')..'\n'..extract('nurseRefused')..'\n'..extract('settleNurse')..'\n'..extract('directNurse')..'\n'..extract('perform')..'\n'..extract('run')..'\n'..extract('instant')..[[
        ctx.isPaused=function()return paused end
        return {run=function() return recovery.run(ctx.hunt and function() return true end or nil,ctx.hunt and function() return ctx.full end or nil) end,recovery=recovery}
    end]]))()
    local function index(events,name)
        for i,event in ipairs(events) do if event==name then return i end end
    end
    local direct={enabled=false,noRoute=true,requireAdvance=true}
    local visit=factory(direct)
    visit.recovery.instant()
    check(direct.advanced and direct.full and index(direct.events,'home') and not direct.indoor,'direct manual visit advances nurse greeting without indoor flag and returns')
    local manual={enabled=false,paused=true}
    local apiManual=factory(manual)
    apiManual.recovery.pending=false
    apiManual.recovery.last=0
    apiManual.recovery.instant()
    check(manual.full and index(manual.events,'home') and manual.isPaused(),'button heals and returns even with auto off, paused and cooldown active')
    check(not apiManual.recovery.retry and not apiManual.recovery.manual,'one-shot visit releases state')
    local raid={raid=true}
    factory(raid).recovery.instant()
    check(#raid.events==0,'button cannot leave a raid')
    local ctx={hunt=true}
    local api=factory(ctx)
    check(api.run(),'raid heal completes through actual entry, walking, nurse and exit')
    check(index(ctx.events,'entrance')<index(ctx.events,'entered') and index(ctx.events,'entered')<index(ctx.events,'walk-nurse'),'enter before walking, never teleport to nurse')
    check(index(ctx.events,'walk-nurse')<index(ctx.events,'nurse'),'walk before requesting dialogue')
    check(index(ctx.events,'healed')<index(ctx.events,'exit') and index(ctx.events,'exit')<index(ctx.events,'home'),'confirmed heal precedes exit and direct return to raid')
    check(not api.recovery.running and not ctx.indoor,'lock released only after the flow exits')
    check(ctx.huntStatus=='Raid Heal • returning directly','Hunt status updates during recovery rather than remaining at checking team')
    ctx={hunt=true,refuseAttempts=1,healAttempt=2};api=factory(ctx)
    check(api.run() and ctx.clicks==2 and index(ctx.events,'refusal-closed'),'explicit nurse failure closes only that failed dialogue and retries nearby')
    check(index(ctx.events,'refusal-closed')<index(ctx.events,'healed') and index(ctx.events,'healed')<index(ctx.events,'home'),'nurse refusal cannot count as recovery or trigger premature return')
    ctx={hunt=true,refuseAttempts=1,healAttempt=2,missedCloses=2};api=factory(ctx)
    check(api.run() and ctx.closeCalls==3 and ctx.clicks==2,'force-close missed during typewriter is retried until the nurse unlocks movement')
    ctx={hunt=true,startInside=true,dialogue=true,refused=true,walkSpeed=0,missedCloses=2};api=factory(ctx)
    check(api.run() and ctx.closeCalls==3,'retry entering with a stale refusal drains it instead of looping on indoor movement forever')
    ctx={hunt=true,startInside=true,dialogue=true,staleDialogue=true,walkSpeed=0};api=factory(ctx)
    check(api.run() and index(ctx.events,'dialogue')<index(ctx.events,'walk-nurse'),'old nurse dialogue is advanced before attempting to walk')
    ctx={hunt=true,startInside=true,dialogue=true,refused=true,walkSpeed=0,missedCloses=100};api=factory(ctx)
    check(not api.run() and ctx.clicks==0 and api.recovery.retry and not index(ctx.events,'home'),'unresponsive dialogue remains bounded and cannot fake a heal or return to raid')
    ctx={hunt=true,startInside=true,walkSpeed=0};api=factory(ctx);api.recovery.nurseClosing=true
    check(api.run() and index(ctx.events,'refusal-closed')<index(ctx.events,'walk-nurse'),'hidden refusal lock is closed through the native event before retrying movement')
    ctx={hunt=true,healDelay=30};api=factory(ctx)
    check(api.run() and ctx.clicks==1,'slow heal waits for actual completion rather than leaving and retrying outside')
    ctx={hunt=true,neverHeal=true};api=factory(ctx)
    check(not api.run() and ctx.indoor and not index(ctx.events,'exit') and not index(ctx.events,'home'),'failed heal stays inside and cannot return to raid')
    check(api.recovery.retry.owner=='raid' and not api.recovery.failed and not api.recovery.running,'raid failure schedules its own retry, not farm Auto Heal toggle')
    ctx.neverHeal=false
    check(api.run() and index(ctx.events,'home')~=nil and api.recovery.retry==nil,'retry resumes inside and returns to original outside snapshot')
    ctx={hunt=true,noEntry=true};api=factory(ctx)
    check(not api.run() and ctx.clicks==0 and not index(ctx.events,'walk-nurse'),'unconfirmed door entry never touches nurse')
    ctx={hunt=true,blockWalk=true};api=factory(ctx)
    check(not api.run() and ctx.clicks==0 and ctx.indoor,'blocked walking never falls back to teleport')
    ctx={hunt=true,startInside=true};api=factory(ctx)
    check(api.run() and not index(ctx.events,'entrance'),'already inside resumes without going outside first')
    ctx={hunt=true,startInside=true,full=true};api=factory(ctx)
    check(api.run() and ctx.clicks==0 and index(ctx.events,'exit'),'already healed inside still exits before returning to raid')
    ctx={};api=factory(ctx)
    check(api.run() and not api.recovery.pending,'ordinary autoheal without home reports success and releases pending')
    ctx={hunt=true,noRoute=true};api=factory(ctx)
    check(api.run() and ctx.clicks==1 and not index(ctx.events,'entrance') and index(ctx.events,'direct-nurse'),'cave without an AniCenter restores direct nurse healing, not an unstreamed entrance')
    check(index(ctx.events,'healed')<index(ctx.events,'home'),'direct cave heal confirms full party before returning to the original raid point')
    ctx={hunt=true,noRoute=true,neverHeal=true};api=factory(ctx)
    check(not api.run() and not index(ctx.events,'home'),'direct nurse timeout never returns an unhealed team to raid')
    ctx={hunt=true};api=factory(ctx);api.recovery.running=true
    check(not api.run() and #ctx.events==0,'second healer cannot start during the first')
    ctx={hunt=true,pathError=true};api=factory(ctx)
    check(not api.run() and not api.recovery.running and api.recovery.retry.owner=='raid','path exceptions release the owner and schedule raid retry')
    ctx={hunt=true,raid=true};api=factory(ctx)
    check(not api.run() and #ctx.events==0 and not api.recovery.running,'cannot enter a healing flow during a raid')
    check(not api.recovery.visit and not api.recovery.retry,'lobby heal rejection does not capture the arena or schedule a post-lobby heal')
    ctx={hunt=true,full=true,savedReturn=500};api=factory(ctx)
    check(api.run() and index(ctx.events,'home') and not api.recovery.visit,'already healed retry restores original saved return instead of stranding at nurse')
    ctx={hunt=true,full=true};api=factory(ctx)
    check(api.run() and #ctx.events==0,'already full outdoors does not enter nurse house unnecessarily')
    ctx={hunt=true,enabled=false,walkSpeed=60};api=factory(ctx)
    check(api.run(),'raid healing runs with farm Auto Heal off and normalizes indoor walk speed')
    ctx={hunt=true,regionLighting=true};api=factory(ctx)
    check(api.run() and index(ctx.events,'entrance') and index(ctx.events,'healed') and index(ctx.events,'home'),'post-Krampus cave lighting does not block AniCenter entry, confirmed healing and exact return')
    check(ctx.regionLighting==true and not ctx.indoor and api.recovery.visit==nil,'return accepts the native cave lighting flag without forcing it off')
    ctx={hunt=true,regionLighting=true,neverHeal=true};api=factory(ctx)
    check(not api.run() and ctx.indoor and not index(ctx.events,'home'),'lighting-region fix cannot bypass full HP/PP verification')
    ctx={hunt=true,regionLighting=true,full=true};api=factory(ctx)
    check(api.run() and ctx.clicks==0 and #ctx.events==0,'already full in a cave lighting region skips nurse like other map areas')
    ctx={hunt=true,regionLighting=true,noRoute=true};api=factory(ctx)
    check(api.run() and index(ctx.events,'direct-nurse') and index(ctx.events,'home'),'cave without streamed center retains direct nurse flow and saved return')
    ctx={hunt=true,startInside=true,regionLighting=true};api=factory(ctx)
    check(api.run() and index(ctx.events,'exit'),'leaving nurse into an indoor-lighting region does not wait forever for InIndoorArea=false')
    ctx={hunt=true,room='Room(Other)',regionLighting=true};api=factory(ctx)
    check(not api.run() and ctx.clicks==0 and not index(ctx.events,'entrance'),'a real non-nurse CurrentRoom still blocks healing')
    ctx={hunt=true,restoreRoom='Room(Other)',noRoute=true};api=factory(ctx)
    check(not api.run() and not index(ctx.events,'direct-nurse'),'RestoreRoom also blocks the direct fallback from another actual room')
    check(not extract('perform'):find('SetAttribute',1,true),'heal never clears native room, indoor or raid flags')

    local prepareFirst=assert(source:find('local function prepare(b,profile,valid',1,true))
    local prepare=source:sub(prepareFirst,assert(source:find('function H.pick',prepareFirst,true))-1)
    check(not prepare:find('PivotTo(home)',1,true),'raid prepare cannot duplicate or prematurely perform the healing return teleport')
    local updateFirst=assert(source:find('local function update()',1,true))
    local update=source:sub(updateFirst)
    check(update:find('if recovery.running then return end',1,true)<update:find('if trainers.hunt.tick()',1,true),'heal owns movement before hunt, dialogue and farming updates')
    check(update:find('if not trainers.currentRoomName() and (not recovery.home',1,true)~=nil,'actual room metadata excludes nurse rooms while preserving cave-area return positions')
    check(not extract('perform'):find('directHeal',1,true),'no remote-only heal fallback outside a real AniCenter visit')
    check(not extract('perform'):find('followMaps(',1,true),'healing outbound and return never visit a chain of map gates')
    check(not update:find('staying inside; toggle Auto Heal',1,true),'raid errors never demand the unrelated farm Auto Heal toggle')
    check(not extract('perform'):find('opt.healLocations[',1,true),'cached coordinates cannot substitute for a loaded and confirmed heal map')
    local statusStart=assert(source:find('    local timer=trainers.statusChannel(',1,true))
    local statusEnd=assert(source:find('    trainers.coop.roleUI=',statusStart,true))
    local statusCode=source:sub(statusStart,statusEnd-1)
    local statusFactory=assert(loadstring([[return function(ctx)
        local H={}
        local trainers={statusChannel=function(key)
            return {SetDesc=function(_,message)
                if ctx.destroyed then error('destroyed status widget') end
                ctx[key]=message
            end}
        end}
        ]]..statusCode..[[
        return H
    end]]))()
    local ui={}
    local actualStatus=statusFactory(ui)
    check(pcall(actualStatus.recoveryStatus,'Raid Heal • walking to nurse'),'real setup callback resolves local describe instead of a nil global')
    check(ui.hunt=='Raid Heal • walking to nurse' and actualStatus.message==ui.hunt,'actual recovery callback updates both Hunt state and centralized status channel')
    ui.destroyed=true
    check(pcall(actualStatus.recoveryStatus,'Raid Heal • retrying'),'destroyed UI cannot abort party healing')
    return {passed=checks}
end
