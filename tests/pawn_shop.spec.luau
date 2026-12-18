return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local helpers=assert(loadstring('local trainers={}\n'..extract('pawnDue')..'\n'..extract('pawnPlan')..'\nreturn trainers'))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local definitions={A={name='Item A',rarity='rare'},B={name='Item B',rarity='common'}}
    local function options()
        return {pawnAuto=true,pawnMode='Remote',pawnItems={'A'},pawnRarities={'rare'},pawnQuantity=2,pawnReserve=0,pawnDone={},pawnLedger={},pawnRetryAfter=0}
    end
    local function state()
        return {now=5000,rare={endsAt=86400,items={{id='A',price=100,left=5}}},quick={endsAt=7200,items={{id='B',price=10,left=5}}},deals={endsAt=7200,items={{id='A',price=1,left=5}}}}
    end
    local opt=options()
    local plan=helpers.pawnPlan(state(),opt,definitions,{},1000,5000)
    check(#plan==1 and plan[1].id=='A' and plan[1].kind=='rare' and plan[1].quantity==2,'only explicitly selected item and rarity are bought; Deals are not purchases')
    opt.pawnItems={};check(#helpers.pawnPlan(state(),opt,definitions,{},1000,5000)==0,'empty selected items cannot buy anything')
    opt=options();opt.pawnRarities={'common'}
    check(#helpers.pawnPlan(state(),opt,definitions,{},1000,5000)==0,'hidden rarity selections cannot trigger purchases')
    opt=options();opt.pawnReserve=950
    check(#helpers.pawnPlan(state(),opt,definitions,{},1000,5000)==0,'Berry reserve is respected')
    opt.pawnReserve=850;plan=helpers.pawnPlan(state(),opt,definitions,{},1000,5000)
    check(#plan==1 and plan[1].quantity==1,'quantity is reduced to the affordable amount above reserve')
    opt=options();plan=helpers.pawnPlan(state(),opt,definitions,{A=98},1000,5000)
    check(plan[1].quantity==1,'inventory capacity 99 is respected')
    opt.pawnLedger['rare:86400:A']={bought=2,endsAt=86400,pending=false}
    check(#helpers.pawnPlan(state(),opt,definitions,{},1000,5000)==0,'confirmed quantity receipt prevents repeat buying after a hop')
    opt.pawnLedger['rare:86400:A']={bought=0,endsAt=86400,pending=true}
    check(#helpers.pawnPlan(state(),opt,definitions,{},1000,5000)==0,'unconfirmed purchase is not blindly retried')
    opt=options();opt.pawnDone={rare=86400,quick=7200}
    check(not helpers.pawnDue(opt.pawnDone,5000) and #helpers.pawnPlan(state(),opt,definitions,{},1000,5000)==0,'completed rotation flags skip a whole stock check across servers')
    check(helpers.pawnDue(opt.pawnDone,7201),'an hourly reset makes the shop eligible again')
    local duplicate=state();table.insert(duplicate.rare.items,duplicate.rare.items[1])
    check(#helpers.pawnPlan(duplicate,options(),definitions,{},1000,5000)==1,'duplicate stock rows cannot cause double buying')

    local runtime=assert(loadstring([[return function(ctx,helpers)
        local opt=ctx.opt
        local active,paused=true,false
        local recovery={}
        local trainers={pawn={definitions=ctx.definitions},pawnDue=helpers.pawnDue,pawnPlan=helpers.pawnPlan}
        local world={GetServerTimeNow=function() return ctx.now or 5000 end}
        local player={GetAttribute=function(_,key) if key=='Money' then return 1000 end end}
        local function inBattle() return false end
        local function currentMap() return nil end
        local side={exit=function() return nil end}
        local function halt() end
        local function saveConfig()
            ctx.saves=(ctx.saves or 0)+1
            if ctx.failSave then error('write failed') end
            if ctx.interruptOnSave then ctx.allowed=false end
        end
        local file='config'
        local function readfile() return 'saved' end
        local http={JSONDecode=function() return ctx.readbackFail and {} or {pawnLedger=opt.pawnLedger} end}
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local game={GetService=function() return {Remotes={PawnShopRemotes={PawnShop_Get='get',PawnShop_Buy='buy'},MenuRemotes={Menu_GetInventory='inventory'}}} end}
        local task={wait=function() end}
        trainers.pawnNote=function(message) ctx.message=message end
        trainers.pawnVisit=function(allowed) ctx.visits=(ctx.visits or 0)+1;return allowed(),'interrupted' end
        trainers.pawnCall=function(remote,allowed,kind,id,quantity)
            if remote=='get' then ctx.gets=(ctx.gets or 0)+1;if ctx.interruptAfterGet then ctx.allowed=false end;return true,ctx.stock end
            if remote=='inventory' then return true,{} end
            ctx.buys=(ctx.buys or 0)+1
            ctx.sent={kind=kind,id=id,quantity=quantity}
            assert(opt.pawnLedger[kind..':'..ctx.stock[kind].endsAt..':'..id].pending,'receipt must be saved before request')
            if ctx.timeoutBuy then return false,'timeout' end
            if ctx.reject then return true,{ok=false,message='far'} end
            return true,{ok=true}
        end
        ]]..extract('pawnPurchase')..[[
        return {run=function() return trainers.pawnPurchase(function() return ctx.allowed~=false end) end,p=trainers.pawn}
    end]]))()
    local function context()
        return {opt=options(),stock=state(),definitions=definitions,allowed=true}
    end
    local ctx=context();local api=runtime(ctx,helpers);api.run()
    check(ctx.buys==1 and ctx.sent.kind=='rare' and ctx.sent.id=='A' and ctx.sent.quantity==2,'runtime sends the native buy protocol only for planned items')
    check(ctx.opt.pawnDone.rare==86400 and ctx.opt.pawnDone.quick==7200,'successful pass persists both reset markers')
    check(ctx.opt.pawnLedger['rare:86400:A'].bought==2 and not ctx.opt.pawnLedger['rare:86400:A'].pending,'server confirmation commits the purchase quantity')
    api.run();check(ctx.gets==1 and ctx.buys==1,'repeated scheduler passes do not even fetch processed stock')
    api=runtime(ctx,helpers);api.run();check(ctx.buys==1,'new controller with persisted flags cannot repeat the purchase')
    ctx=context();ctx.opt.pawnMode='Visit Pawn Shop';api=runtime(ctx,helpers);api.run()
    check(ctx.visits==1 and ctx.buys==1 and not api.p.busy,'Visit mode completes the visit before buying and releases ownership')
    ctx=context();ctx.reject=true;api=runtime(ctx,helpers);api.run()
    check(ctx.buys==1 and not ctx.opt.pawnDone.rare and not ctx.opt.pawnLedger['rare:86400:A'].pending,'explicit refusal is not marked as purchased')
    check(ctx.opt.pawnRetryAfter==5060 and ctx.message:find('far',1,true)~=nil,'remote distance rejection is visible and backs off')
    ctx=context();ctx.timeoutBuy=true;api=runtime(ctx,helpers);api.run()
    check(ctx.opt.pawnLedger['rare:86400:A'].pending and not ctx.opt.pawnDone.rare,'ambiguous timeout retains a pending receipt')
    ctx.now=5061;ctx.timeoutBuy=false;api.run()
    check(ctx.buys==1,'a timed-out transaction cannot buy the same item again later in the same rotation')
    ctx=context();ctx.interruptAfterGet=true;api=runtime(ctx,helpers);local result=api.run()
    check(not ctx.buys and not ctx.opt.pawnDone.rare and result=='interrupted','new boss/event after stock query interrupts before purchase and preserves eligibility')
    ctx=context();ctx.interruptOnSave=true;api=runtime(ctx,helpers);api.run()
    check(not ctx.buys and not ctx.opt.pawnLedger['rare:86400:A'].pending,'priority is rechecked after receipt persistence before dispatch')
    ctx=context();ctx.failSave=true;api=runtime(ctx,helpers);api.run()
    check(not ctx.buys and not api.p.busy,'config failure aborts spending and releases busy state')
    ctx=context();ctx.readbackFail=true;api=runtime(ctx,helpers);api.run()
    check(not ctx.buys and not api.p.busy,'a write that cannot be verified by read-back cannot dispatch a purchase')
    ctx=context();ctx.opt.pawnAuto=false;api=runtime(ctx,helpers);api.run()
    check(not ctx.gets and not ctx.buys,'disabled Auto Buy cannot query or spend')

    local visitFactory=assert(loadstring([[return function(ctx)
        local trainers={pawn={}}
        local mt={};local function v(n) return setmetatable({n=n},mt) end
        mt.__add=function(a,b) return v(a.n+b.n) end
        mt.__sub=function(a,b) return v(a.n-b.n) end
        mt.__mul=function(a,b) return v(a.n*b) end
        mt.__index=function(a,key) if key=='Magnitude' then return math.abs(a.n) end end
        local root={Position=v(0)}
        local target={Position=v(50),CFrame={LookVector=v(1)}}
        local npc={IsA=function(_,kind) return kind=='Model' end,GetAttribute=function() return true end,FindFirstChild=function() return target end}
        local room={GetDescendants=function() return {npc} end}
        local map={Name='other',Rooms={['Room(PawnShop)']=room}}
        local door={Position=v(10),CFrame=setmetatable({}, {__mul=function() return 'outside' end})}
        local player={Character={PivotTo=function(_,cf) assert(cf=='outside');table.insert(ctx.events,'outside-door') end},GetAttribute=function(_,key)
            if key=='CurrentMap' then return map.Name end
            if key=='CurrentRoom' then return ctx.inside and 'Room(PawnShop)' end
            if key=='InIndoorArea' then return ctx.inside end
        end}
        local function currentMap() return map end
        local function rig() return root end
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local side={exit=function() return nil end,door=function() assert(map.Name=='Map2(Shibuya)');return door end}
        local function mapPath() table.insert(ctx.events,'route-shibuya');return {} end
        local function followMaps() if ctx.failTravel then return false end;map.Name='Map2(Shibuya)';table.insert(ctx.events,'shibuya');return true end
        local CFrame={new=function() return {} end}
        local game={GetService=function() return {PawnShop_Open={IsA=function() return true end,Fire=function() table.insert(ctx.events,'npc-shop-open') end}} end}
        local task={wait=function() end}
        trainers.pawnNote=function() end
        trainers.pawnWalk=function(position,arrived)
            if position==door.Position then ctx.inside=true;table.insert(ctx.events,'gate-entered')
            else assert(ctx.inside);root.Position=position;table.insert(ctx.events,'walk-npc') end
            return arrived()
        end
        ]]..extract('pawnVisit')..[[
        return trainers.pawnVisit
    end]]))()
    ctx={events={}}
    check(visitFactory(ctx)(function() return true end),'actual visit orchestration completes using the Shibuya room gate')
    check(table.concat(ctx.events,',')=='route-shibuya,shibuya,outside-door,gate-entered,walk-npc,npc-shop-open','Visit order is Shibuya -> outside gate -> native room entry -> walk to NPC -> shop, never teleport into room')
    ctx={events={},failTravel=true}
    check(not visitFactory(ctx)(function() return true end) and #ctx.events==1,'failed Shibuya travel cannot interact with an unloaded entrance or NPC')
    check(source:find('trainers.pawnPage=win:Tab({Title="Pawn Shop"',1,true)~=nil,'Pawn Shop has its own dedicated tab')
    check(source:find('button(trainers.pawnPage,"Teleport to Pawn Shop"',1,true)~=nil and not source:find('button(travelPage,"Teleport to Pawn Shop"',1,true),'Pawn Shop teleport is moved out of Travel')
    local setupFirst=assert(source:find('function trainers.pawnSetup()',1,true))
    local setupLast=assert(source:find('\nend',setupFirst,true))
    local setup=source:sub(setupFirst,setupLast)
    check(not setup:find('travelPage',1,true) and setup:find('trainers.pawnPage',1,true)~=nil,'all Pawn Shop controls are routed to the dedicated tab')
    local rail=assert(source:match('rail%.ScrollingDirection=Enum%.ScrollingDirection%.Y\nlocal groups=%b{}'))
    local iconList=assert(source:match('local icons=%b{}'))
    check(rail:find('"Pawn Shop"',1,true)~=nil,'the sidebar tab rail links the dedicated Pawn Shop page')
    check(select(2,iconList:gsub('"[^"]+"',''))==select(2,rail:gsub('"[^"]+"',''))-3,'sidebar icon slots align with every tab link after group headers')
    check(source:find('["Pawn Shop"]={{"Shop",1}',1,true)~=nil,'Pawn Shop controls have a section routing entry')
    return {passed=checks}
end
