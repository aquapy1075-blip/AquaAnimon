return function(source)
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local trainers={}
        local player={GetAttribute=function(_,key) return ctx.attrs[key] end}
        local function inBattle() return ctx.battle==true end
        local function currentMap() ctx.lookups+=1;return ctx.noFolder and {} or {Rooms={['Room(Shop)']={}}} end
        local world={SharedRooms={}}
        local function at(x,...) for i=1,select('#',...) do x=x and x[select(i,...)];end;return x end
        local side={exit=function(room) if room and not ctx.noExit then return {Position={X=1,Z=2}} end end}
        local root={Position=setmetatable({Y=1},{__add=function() return 0 end}),CFrame={LookVector=1}}
        local function rig() return not ctx.noRig and root end
        local function halt() end
        local Vector3={new=function() return 1 end}
        local os={clock=function() return ctx.clock end}
        local task={wait=function(dt) ctx.clock+=dt end}
        trainers.pawnPlace=function()
            ctx.pivots+=1
            if ctx.placeFailed then return false end
            if not ctx.noClear then ctx.attrs.CurrentRoom=nil;ctx.attrs.RestoreRoom=nil end
            return true
        end
    ]]..extract('currentRoomName')..'\n'..extract('pawnRoomName')..'\n'..extract('pawnLeave')..[[
        return {t=trainers,leave=function() return trainers.pawnLeave(function() return ctx.allowed~=false end,.3) end}
    end]]))()
    local checks=0
    local function check(v,message) checks+=1;assert(v,message) end
    local function setup(attrs)
        local ctx={attrs=attrs or {},clock=0,lookups=0,pivots=0}
        return ctx,factory(ctx)
    end
    local ctx,api=setup({InIndoorArea=true})
    check(api.leave() and ctx.lookups==0 and ctx.pivots==0,'Christmas Cave lighting region has no Room door to exit; map travel can proceed')
    check(ctx.attrs.InIndoorArea==true,'room distinction never forces native indoor flag off')
    ctx,api=setup({CurrentRoom='Room(Shop)',InIndoorArea=true})
    check(api.leave() and ctx.pivots==1,'real CurrentRoom still uses its native door')
    check(ctx.attrs.InIndoorArea==true,'room door may exit into another indoor-lighting area without hanging')
    ctx,api=setup({RestoreRoom='Room(Shop)',InIndoorArea=true})
    check(api.t.pawnRoomName()=='Room(Shop)' and api.leave() and ctx.pivots==1,'restoring room name is respected when CurrentRoom is missing')
    ctx,api=setup({CurrentRoom='Room(Shop)',RestoreRoom='Room(Other)'})
    check(api.t.pawnRoomName()=='Room(Shop)','CurrentRoom has precedence over RestoreRoom')
    ctx,api=setup({CurrentRoom='',RestoreRoom=''})
    check(api.t.pawnRoomName()==nil and api.leave(),'empty room strings mean map region, not a room')
    ctx,api=setup({CurrentRoom=17,RestoreRoom=false})
    check(api.t.pawnRoomName()==nil,'invalid room metadata is ignored')
    ctx,api=setup({CurrentRoom='Room(Shop)'})
    ctx.noExit=true;check(not api.leave() and ctx.pivots==0,'real room with missing door still blocks travel')
    ctx,api=setup({RestoreRoom='Room(Shop)'})
    ctx.noFolder=true;check(not api.leave(),'unloaded real room is not silently bypassed')
    for _,key in ipairs({'InRaid','InCutscene'}) do
        ctx,api=setup({[key]=true,InIndoorArea=true})
        check(not api.leave() and ctx.pivots==0,'active '..key..' is never bypassed')
    end
    ctx,api=setup({InIndoorArea=true});ctx.battle=true
    check(not api.leave(),'active combat cannot leave through region shortcut')
    ctx,api=setup({InIndoorArea=true});ctx.allowed=false
    check(not api.leave(),'priority/cancellation guard applies even when no room exit is needed')
    ctx,api=setup({CurrentRoom='Room(Shop)'});ctx.noClear=true
    check(not api.leave() and ctx.clock>=.3 and ctx.clock<.46,'room exit confirmation has a bounded wait')
    check(not extract('pawnLeave'):find('SetAttribute',1,true),'no forced native movement/indoor/raid attributes')
    local noteFactory=assert(loadstring([[return function(ctx)
        local status=ctx.status
        local trainers={coop={message=ctx.message,ui={SetDesc=function(_,value) ctx.ui=value end}}}
        local function say(value) status=value;ctx.status=value end
    ]]..extract('coopNote')..'\nreturn trainers end'))()
    ctx={message='Waiting for partner to finish battle, catch and rewards',status='Co-op • Waiting for partner to finish battle, catch and rewards'}
    local t=noteFactory(ctx);t.coopNote('Together in server')
    check(ctx.status=='Co-op • Together in server' and ctx.ui=='Together in server','cleared partner wait cannot remain as stale main status')
    ctx={message='Waiting for partner to finish battle, catch and rewards',status='Pawn Shop purchase pending - holding server hop'}
    t=noteFactory(ctx);t.coopNote('Together in server')
    check(ctx.status=='Pawn Shop purchase pending - holding server hop','co-op note cannot overwrite a newer shop blocker')
    check(source:find('H.message=msg\n        say(msg)',1,true)~=nil,'hunt logs publish actual current blocker to both status surfaces')
    return {passed=checks}
end
