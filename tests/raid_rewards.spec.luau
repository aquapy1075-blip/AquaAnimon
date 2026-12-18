return function(source)
    source=source:gsub('\r\n','\n')
    local count=0
    local function check(value,message) count+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local build=assert(loadstring([[return function(ctx)
        local trainers={hunt={session=ctx.session},eventLoot=ctx.loot,debug=function() end}
        local player={Name='aquachillguy1'}
        local active=true
        ]]..extract('receivedReward')..'\n'..extract('recordReward')..'\n'..extract('captureRewardActions')..'\n'..extract('captureRewardEnd')..'\nreturn trainers end'))()
    local session={boss='Raid',profileKey='Raid/Ant King'}
    local t=build({session=session})
    check(t.receivedReward('aquachillguy1 received Soul Essence!','aquachillguy1')=='aquachillguy1 received Soul Essence!','exact screenshot loot line is recognized')
    check(t.receivedReward('<b>AQUACHILLGUY1</b> received Soul Essence!','aquachillguy1')=='aquachillguy1 received Soul Essence!','rich text and username casing normalize')
    for _,line in ipairs({'OtherPlayer received Soul Essence!','What? Ant King dropped an item?','The wild Ant King fainted!','Corrupted Tyrant gained 220 EXP!','aquachillguy1 received Soul','aquachillguy10 received Soul Essence!'}) do
        check(t.receivedReward(line,'aquachillguy1')==nil,'only a completed item receipt for this exact player is accepted')
    end
    t.captureRewardActions({{message='What? Ant King dropped an item?'},{message='aquachillguy1 received Soul Essence!'}})
    check(#session.rewards==1 and session.rewards[1]=='aquachillguy1 received Soul Essence!','server turn actions capture loot before its transient UI disappears')
    t.recordReward(session,'aquachillguy1 received Soul Essence!')
    check(#session.rewards==1,'event and UI copies do not duplicate the reward')
    t.captureRewardActions({false,{message='OtherPlayer received Diamond!'}, {message='aquachillguy1 received Ancient Shard!\nCorrupted Tyrant gained 220 EXP!'}})
    check(#session.rewards==2 and session.rewards[2]=='aquachillguy1 received Ancient Shard!','multiline action captures our receipt only')
    session.sentRewards=true
    t.captureRewardActions({{message='aquachillguy1 received Duplicate!'}})
    check(#session.rewards==2,'sent context cannot emit another copy')
    local idle=build({})
    idle.captureRewardActions({{message='aquachillguy1 received Soul Essence!'}})
    check(idle.hunt.session==nil,'ordinary wild-farm drops do not create raid webhook sessions')
    local loot={boss='Dabura'}
    local events=build({loot=loot})
    events.captureRewardActions({{message='aquachillguy1 received Soul Essence!'}})
    check(#loot.rewards==1,'event reward context uses the same receipt parser')
    local capped={boss='Giant'}
    for i=1,20 do t.recordReward(capped,'Reward '..i) end
    check(#capped.rewards==8,'reward storage remains bounded')
    check(source:find('connect(event.OnClientEvent,trainers.captureRewardActions)',1,true)~=nil,'receipt listener uses existing cleanup-managed connections')
    local finalSession={boss='Raid',profileKey='Raid/Ant King'}
    local final=build({session=finalSession})
    final.captureRewardEnd('win',{{message='What? Ant King dropped an item?'},{message='aquachillguy1 received Soul Essence!'}, {message='Corrupted Tyrant gained 220 EXP!'}})
    check(#finalSession.rewards==1 and finalSession.rewards[1]=='aquachillguy1 received Soul Essence!','post-battle second argument captures the final item reward')
    final.captureRewardActions({{message='aquachillguy1 received Soul Essence!'}})
    check(#finalSession.rewards==1,'turn and end packets for the same item are not counted twice')
    final.captureRewardEnd('win',nil)
    check(#finalSession.rewards==1,'missing final actions do not throw or invent loot')
    check(source:find('connect(ending.OnClientEvent,trainers.captureRewardEnd)',1,true)~=nil,'Battle_End receipt listener is connected and cleaned up with controller')
    return {passed=count}
end
