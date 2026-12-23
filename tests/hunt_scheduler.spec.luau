-- Execute the actual scheduler with isolated game/travel stubs.
return function(source)
    source=source:gsub("\r\n","\n")
    local first=assert(source:find("    function H.tick()",1,true))
    local last=assert(source:find("\n    H.signature=signature",first,true))
    local tick=source:sub(first,last-1)
    local factory=assert(loadstring([[return function(ctx)
        local opt=ctx.opt
        local H={refresh=math.huge,lastSig="test",next=0,busy=ctx.busy}
        local trainers={coopTick=function() return false end,hop=function(sig) ctx.hops=(ctx.hops or 0)+1;ctx.hopSignature=sig end}
        local active,paused,travelling=true,false,false
        local player={GetAttribute=function() return nil end}
        local function signature() return "test" end
        local function meteorActive() return ctx.meteor end
        local function currentMap() return {Name="Map2(Shibuya)"} end
        local function inBattle() return false end
        local function rig() return true end
        local function log(message) ctx.message=message end
        local function travelTask(callback) ctx.scheduled+=1 end
        local function cycle() end
        ]]..tick..[[
        return H
    end]]))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    for _,dabura in ipairs({false,true}) do
        for _,giant in ipairs({false,true}) do
            for _,raid in ipairs({false,true}) do
                for _,meteor in ipairs({false,true}) do
                    for _,farm in ipairs({false,true}) do
                        for _,hop in ipairs({false,true}) do
                            for _,busy in ipairs({false,true}) do
                              for _,krampus in ipairs({false,true}) do
                                local ctx={opt={huntDabura=dabura,huntGiant=giant,huntRaid=raid,huntKrampus=krampus,huntHop=hop,farm=farm},meteor=meteor,busy=busy,scheduled=0}
                                local h=factory(ctx)
                                local claimsMovement=h.tick()
                                local enabled=dabura or giant or raid or krampus
                                local waitOnly=dabura and not giant and not raid and not krampus and not meteor and not hop and not busy
                                local scheduled=enabled and not waitOnly and not busy
                                check(ctx.scheduled==(scheduled and 1 or 0),"scheduler: enabled bosses must not be blocked by an idle Dabura watcher")
                                check(claimsMovement==(enabled and not waitOnly),"disabled or event-only waiting hunts must release farming")
                              end
                            end
                        end
                    end
                end
            end
        end
    end
    local ctx={opt={huntRaid=true,huntDabura=false,huntHop=false},meteor=false,scheduled=0}
    local h=factory(ctx)
    h.meteor=false;h.idle=true;h.next=os.clock()+60
    check(h.tick()==false and ctx.scheduled==0,'confirmed idle hunt releases Auto NPC between boss checks')
    h.next=0
    check(h.tick()==true and ctx.scheduled==1 and not h.idle,'due boss recheck takes priority back before NPC movement')
    ctx={opt={huntDabura=true,huntRaid=true,huntHop=false},meteor=false,scheduled=0}
    h=factory(ctx);h.meteor=false;h.idle=true;h.next=os.clock()+60
    ctx.meteor=true
    check(h.tick()==true and ctx.scheduled==1 and not h.idle,'new Meteor Crash immediately revokes idle NPC fallback')
    ctx={opt={huntRaid=true,huntDabura=false,huntHop=false},meteor=false,scheduled=0}
    h=factory(ctx);h.meteor=false;h.idle=true;h.next=os.clock()+60;h.lastSig='old'
    check(h.tick()==true and ctx.scheduled==1 and not h.idle,'changed boss selections recheck priorities instead of trusting old idle state')
    ctx={opt={huntRaid=true,huntDabura=false,huntHop=false},meteor=false,busy=true,scheduled=0}
    h=factory(ctx);h.meteor=false;h.idle=true;h.next=os.clock()+60
    check(h.tick()==true,'active hunt work cannot yield movement based on an old idle flag')
    ctx={opt={huntDabura=true,huntHop=true},meteor=false,scheduled=0}
    h=factory(ctx);h.meteor=false;h.wantHop='test';h.hopMeteor=false
    check(h.tick()==true and ctx.hops==1 and ctx.hopSignature=='test','Dabura-only scheduler consumes queued hop instead of clearing it to wait for Meteor Crash')
    ctx={opt={huntDabura=true,huntHop=true},meteor=false,scheduled=0}
    h=factory(ctx);h.meteor=false;h.daburaDone=true;h.wantHop='test';h.hopMeteor=false
    check(h.tick()==true and ctx.hops==1,'Dabura completed in this server still allows next-server Auto Hop')
    ctx={opt={huntDabura=true,huntHop=false},meteor=false,scheduled=0}
    h=factory(ctx);h.meteor=false;h.wantHop='test';h.hopMeteor=false
    check(h.tick()==false and not ctx.hops and not h.wantHop and ctx.scheduled==0,'Auto Hop off keeps the idle Dabura watcher waiting locally')
    ctx={opt={huntDabura=true,huntHop=true},meteor=true,scheduled=0}
    h=factory(ctx);h.meteor=false;h.wantHop='test';h.hopMeteor=false
    check(h.tick()==true and not ctx.hops and ctx.scheduled==1,'Meteor Crash appearing before hop scheduling cancels old intent and rechecks Dabura')
    return {passed=checks}
end
