return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local first=assert(source:find('    function H.pick(panel,list)',1,true))
    local last=assert(source:find('    local function signature()',first,true))
    local picker=source:sub(first,last-1)
    local factory=assert(loadstring([[return function(orders)
        local H={session={profile={units={}},steps={}}}
        local os={clock=function() return H.now or 0 end}
        local panels={}
        for i,order in ipairs(orders) do
            local unit={name='Unit'..i,moves={},order=order~='Auto' and order or nil}
            local panel={}
            for j=1,4 do
                local id='Unit'..i..'Move'..j
                unit.moves[j]=id
                panel['Move'..j]={pp=10,enabled=true,GetAttribute=function() return id end}
            end
            H.session.profile.units[i]=unit;panels[i]=panel
        end
        local requests={}
        local recovery={requestSwap=function(index) table.insert(requests,index) end,empty=function(panel)
            for j=1,4 do if panel['Move'..j].pp>0 then return false end end
            return true
        end}
        local function at(x,k) return x and x[k] end
        local function movePP(button) return button and button.pp end
        local function usable(button) return button and button.enabled end
        local function bestMove(list) return list[1] end
        local function log(message) H.message=message end
        ]]..picker..[[
        return H,panels,requests
    end]]))()
    local h,p,requests=factory({'11111','22'})
    for i=1,5 do
        local button,sent=h.pick(p[1],{})
        check(button==p[1].Move1,'five configured actions use exactly move one')
        sent()
        check(h.pick(p[1],{})==nil and #requests==0,'submitted action waits for a real PP decrement without double-counting')
        button.pp-=1
    end
    check(h.pick(p[1],{})==nil and requests[1]==1 and h.session.steps[1].done,'fifth acknowledged action completes the sequence and requests next unit')
    check(p[1].Move1.pp==5 and h.session.steps[1].pos==6,'remaining PP does not restart a completed sequence')
    h.session.profile.units[2].moves[2]="42"
    p[2].Move2.GetAttribute=function() return 42 end
    local button,sent=h.pick(p[2],{})
    check(button==p[2].Move2,'second unit starts its own sequence at position one')
    sent();button.pp-=1
    button,sent=h.pick(p[2],{});sent();button.pp-=1
    check(h.pick(p[2],{})==nil and h.session.macroFinished and #requests==1,'last configured unit stops rather than cycling back to unit one')
    h,p,requests=factory({'121','11'})
    p[1].Move1.pp=0
    check(h.pick(p[1],{})==nil and requests[1]==1,'empty configured move switches even when other moves still have PP')
    check(h.session.steps[1].done and p[1].Move2.pp==10,'do not substitute an unrequested move or skip ahead in the same macro')
    h,p,requests=factory({'12','1'})
    button,sent=h.pick(p[1],{})
    check(h.pick(p[1],{})==button and not h.session.steps[1].last,'failed click without sent callback does not consume a step')
    sent();button.pp-=2
    check(h.pick(p[1],{})==p[1].Move2 and h.session.steps[1].pos==2,'one acknowledged use consuming two PP is one action, not two')
    h,p,requests=factory({'33313','1'})
    button,sent=h.pick(p[1],{});sent();button.pp-=1
    button,sent=h.pick(p[1],{});sent()
    check(h.session.steps[1].pos==2 and button.pp==9,'one confirmed CrossFang use preserves remaining sequence and nine PP')
    h.now=2
    check(h.pick(p[1],{})==nil and h.session.steps[1].pos==2,'unchanged PP briefly waits for confirmation')
    h.now=3
    button,sent=h.pick(p[1],{})
    check(button==p[1].Move3 and h.session.steps[1].pos==2 and #requests==0,'unaccepted click retries same configured move instead of waiting forever or exhausting macro')
    sent();local oldSent=sent;button.pp-=1
    button,sent=h.pick(p[1],{});sent();oldSent()
    check(h.session.steps[1].pos==3 and h.session.steps[1].pp==8,'late sent callback cannot overwrite a later macro step')
    h,p,requests=factory({'Auto','1'})
    local best={}
    check(h.pick(p[1],{best})==best and #requests==0,'Auto mode retains automatic move choice')
    for j=1,4 do p[1]['Move'..j].pp=0 end
    check(h.pick(p[1],{})==nil and requests[1]==1,'Auto mode still switches when all its attacks run out of PP')

    local availableFirst=assert(source:find('function recovery.available(card)',1,true))
    local availableLast=assert(source:find('\nend',availableFirst,true))+3
    local swapFirst=assert(source:find('local function autoSwap()',1,true))
    local swapLast=assert(source:find('\nlocal function advance(root)',swapFirst,true))
    local swapFactory=assert(loadstring([[return function(ctx)
        local view={}
        view.Parent={Header={Close={close=true}}};view.Swap={submit=true}
        for i,entry in pairs(ctx.cards) do
            local card={Parent=view,Hit={slot=entry.slot}}
            card.GetAttribute=function(_,key)
                if key=='SwapIndex' then return entry.slot end
                if key=='Fainted' then return entry.fainted==true end
                if key=='Species' then return 'Unit'..entry.slot end
            end
            view['Card'..i]=card
        end
        local pg={Battle={SwapBattle={Main={Overview=view}}}}
        local trainers={hunt={session={steps=ctx.steps or {}}},debug=function() end}
        local recovery={pp={macroFrom=ctx.from,untilTime=15}}
        local chosenSwap,swapAt=nil,0
        local opt={}
        local soften={swap=function() return false end}
        local os={clock=function() return ctx.now or 0 end}
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local function visible(x) return x~=nil and not ctx.closed end
        local function usable(x) return x~=nil end
        local function battleUI() return {} end
        local function say(message) ctx.status=message end
        local function click(button)
            if not button then return false end
            if button.slot then ctx.selected=button.slot end
            if button.submit then ctx.submitted=true end
            return true
        end
        ]]..source:sub(availableFirst,availableLast)..'\n'..source:sub(swapFirst,swapLast-1)..[[
        return {run=autoSwap,session=trainers.hunt.session,recovery=recovery}
    end]]))()
    local ctx={from=1,cards={[1]={slot=1},[2]={slot=3},[5]={slot=2}},steps={[1]={done=true}}}
    local swap=swapFactory(ctx);swap.run()
    check(ctx.selected==2,'macro switch chooses the next party index, not first visible card')
    ctx.now=2;swap.run()
    check(ctx.submitted and swap.recovery.pp.submitted,'selected next unit is confirmed through the existing Swap button')
    check(swap.session.pendingSlot==2 and not swap.session.activeSlot,'do not switch macro while the swap UI is still open')
    ctx.closed=true;swap.run()
    check(swap.session.activeSlot==2 and not swap.session.pendingSlot,'closed swap records the real party slot instead of card position')
    h,p,requests=factory({'1','32'})
    h.session.profile.units[2].moves=table.clone(h.session.profile.units[1].moves)
    h.session.activeSlot=1
    button,sent=h.pick(p[1],{})
    check(button==p[1].Move1,'identical movesets start with lead sequence')
    sent();button.pp-=1;h.pick(p[1],{})
    h.session.activeSlot=swap.session.activeSlot
    button,sent=h.pick(p[1],{})
    check(button==p[1].Move3,'second teammate uses its own sequence even with identical buttons and moves')
    sent();button.pp-=1
    check(h.pick(p[1],{})==p[1].Move2 and h.session.steps[1].done,'PP confirmation advances only the second sequence')
    h.session.activeSlot=nil
    check(not h.pick(p[1],{}),'ambiguous resumed raid never guesses a macro')
    ctx={from=1,cards={[1]={slot=1},[2]={slot=2,fainted=true},[3]={slot=4},[4]={slot=3}},steps={[3]={done=true}}}
    swap=swapFactory(ctx);swap.run()
    check(ctx.selected==4,'skip fainted and already-completed units')
    ctx={from=3,now=16,cards={[1]={slot=3},[2]={slot=1},[3]={slot=2}}}
    swap=swapFactory(ctx);swap.run()
    check(swap.session.macroFinished and not ctx.selected and not swap.recovery.pp,'no later living teammate ends the macro instead of returning to earlier units')
    check(source:find('if not macro and visible(moves) and recovery.empty(moves)',1,true)~=nil,'generic all-attack PP handling cannot override explicit raid sequences')
    return {passed=checks}
end
