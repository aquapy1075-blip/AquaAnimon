return function(source)
    local parts={}
    for _,name in ipairs({"coopUsernameValid","normalizeCoopMembers","coopTargetList","coopInputText","coopTargets","coopReset","coopPrune"}) do
        local start=assert(source:find("function trainers."..name.."(",1,true))
        table.insert(parts,source:sub(start,assert(source:find("\nend",start,true))+3))
    end
    local setup=assert(loadstring([[return function(ctx)
        local trainers={coop={generation=0},hunt={},coopNote=function()end}
        local opt=ctx.opt
        local player={UserId=9,GetAttribute=function()return ctx.raid end}
        local Players={GetPlayerByUserId=function(_,id)return ctx[id] end}
        local function inBattle()return false end
        local function saveConfig()ctx.saved=true end
        local function notify()end
    ]]..table.concat(parts,"\n").."\nreturn trainers.coopPrune end"))()
    local a,b={id=2,name="Alpha"},{id=3,name="Beta"}
    local function team(role)
        local ctx={opt={coopRole=role,coopMembers={a,b},coopPeerId=1,coopPeerName="HostUser"}}
        return ctx,setup(ctx)
    end
    local c,t=team("Host")
    c[3]=true
    t(0);t(600)
    assert(not c.saved)
    t(601)
    assert(c.saved and c.opt.coopPeerId==3 and #c.opt.coopMembers==1)
    c[3]=nil;t(602);c[3]=true;t(1199);c[3]=nil;t(1201)
    assert(c.opt.coopRole=="Host")
    c.raid=true;t(1802)
    assert(c.opt.coopRole=="Host")
    c.raid=false;t(1803)
    assert(c.opt.coopRole=="Off" and c.opt.coopPeerId==0 and #c.opt.coopMembers==0)
    c,t=team("Member")
    t(0);t(610)
    assert(not c.saved)
    c[1]=true;t(611);c[3]=true;t(1212)
    assert(c.saved and c.opt.coopPeerId==1 and #c.opt.coopMembers==1)
    c[3]=nil;t(1213);t(1814)
    assert(c.opt.coopRole=="Member" and c.opt.coopPeerId==1 and #c.opt.coopMembers==0)
    return {passed=8}
end
