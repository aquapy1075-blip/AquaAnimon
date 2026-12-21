return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(v,msg) checks+=1;assert(v,msg) end
    local start=assert(source:find('local confirmTransition=',1,true))
    local line=source:sub(start,assert(source:find('\n',start,true))-1)
    local decide=assert(loadstring('return function(leg,expected)\n'
        ..'local gate=leg and leg.path[#leg.path]\n'
        ..'local train=gate=="Conductor" or gate=="WaPieceGreeter"\n'
        ..line..'\nreturn confirmTransition end'))()
    for _,gate in ipairs({'ToRoute1','ToTunnel','ToShibuya','TunnelEnter','CaveStart','CaveExit','Conductor','ChristmasPortalTrigger'}) do
        check(decide({to='next',path={gate}},'Map2(Tunnel)')==true,'destination confirmation required for '..gate)
    end
    check(decide(nil,'destination')==false,'arrival terrain placement is not a transition leg')
    check(source:find('if confirmTransition and map and map.Name==leg.to then break end',1,true)~=nil,'completion waits for destination map')
    check(source:find('elseif confirmTransition and attempts>0 then',1,true)~=nil,'failed touch uses existing outside-trigger retry')
    check(source:find('and attempts<5 then',1,true)~=nil,'transition retries remain bounded')
    return {passed=checks}
end
