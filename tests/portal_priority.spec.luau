return function(source)
    local start=assert(source:find("function trainers.bossOrder(",1,true))
    local last=assert(source:find("function trainers.portalHopCandidates(",start,true))
    local finish=assert(source:find("\nend",last,true))
    local t=assert(loadstring("local trainers={}\n"..source:sub(start,finish+3).."\nreturn trainers"))()
    local config={EventRaids={StNicholas={speciesId=265},MeteorCrash={speciesId=138}}}
    local events={key="Main",rows={{job="d",ev="Meteor",e=500,n=3,max=20}}}
    local raids={key="Main",rows={}}
    for _,item in ipairs({{"n",265,300},{"d",138,500},{"full",265,800,19},{"old",265,155},{"other",124,500},{"visited",265,600},{"here",265,600}}) do
        table.insert(raids.rows,{job=item[1],s=item[2],e=item[3],n=item[4] or 5,max=20})
    end
    local o={huntDabura=true,huntNicholas=true}
    local checks=0
    local function check(first,expected,packet)
        local ids=t.portalHopCandidates(packet or t.portalPacket(events,raids,config),o,"here",100,{visited=1950},2000,2)
        assert(table.concat(ids,",")==expected,table.concat(ids,","))
        assert(t.bossOrder(o)[1]==first)
        checks+=2
    end
    check("Dabura","d,n")
    o.bossPriority="St. Nicholas"
    check("Nicholas","n,d")
    check("Nicholas","n,d",t.portalPacket(nil,raids,config))
    check("Nicholas","d",t.portalPacket(events,nil,config))
    o.huntDabura=false
    check("Nicholas","n")
    o.huntNicholas=false
    o.huntDabura=true
    check("Nicholas","d")
    assert(not raids.rows[1].ev)
    return {passed=checks+1}
end
