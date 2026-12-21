return function(source)
    source=source:gsub('\r\n','\n')
    local count=0
    local function check(v,msg) count+=1;assert(v,msg) end
    local function extract(name)
        local start=assert(source:find('function side.'..name..'(',1,true))
        return source:sub(start,assert(source:find('\nend',start,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local side,opt,player,world=ctx.side,ctx.opt,ctx.player,{}
        local active=true
        local os={clock=function() return ctx.now end}
        local function at(x,...) for i=1,select('#',...) do if not x then return end;x=x[select(i,...)] end;return x end
        ]]..extract('shadowDecode')..'\n'..extract('shadowMap')..'\n'..extract('shadowCandidate')..'\n'..extract('shadowStep')..'\nreturn side end'))()
    local function npc(id,enabled,attrs)
        local n={Name='ShadowTrainer'..id,attrs=attrs or {},HumanoidRootPart={Position=0}}
        function n:IsA(k) return k=='Model' end
        function n:GetAttribute(k) return self.attrs[k] end
        function n:FindFirstChild(k) return self[k] end
        function n:FindFirstChildWhichIsA() return {MaxActivationDistance=enabled and 15 or 0} end
        function n:GetFullName() return 'map.ShadowTrainers.'..self.Name end
        function n:FindFirstAncestor() return nil end
        return n
    end
    local c={now=0,opt={sideId='adaptation',battle=true},side={seen={},rows={adaptation={text='door'}}},attrs={}}
    c.player={GetAttribute=function(_,k) return c.attrs[k] end}
    c.side.wait=function(msg) c.message=msg end
    c.side.shadowTravel=function(dest) c.destination=dest end
    c.side.approach=function(n) c.approached=n end
    local s=factory(c)
    check(s.shadowCandidate(npc(1,true),'Map1(TimberTown)'),'Timber trainer admitted')
    check(s.shadowCandidate(npc(10,true),'Map2(ShibuyaStation)'),'trainer 10 belongs to Station')
    check(s.shadowCandidate(npc(9,true),'Map2(ShibuyaMall)'),'trainer 9 belongs to Mall')
    check(not s.shadowCandidate(npc(9,true),'Map2(Shibuya)'),'trainer 9 is not on main Shibuya map')
    check(not s.shadowCandidate(npc(6,true),'Map1(TimberTown)'),'wrong map ID rejected')
    check(not s.shadowCandidate(npc(11,true),'Map2(Shibuya)'),'out of range rejected')
    check(not s.shadowCandidate(npc(1,false),'Map1(TimberTown)'),'disabled native detector rejected')
    check(not s.shadowCandidate(npc(1,true,{Defeated=true}),'Map1(TimberTown)'),'defeated rejected')
    check(not s.shadowCandidate(npc(1,true,{Fainted=true}),'Map1(TimberTown)'),'fainted rejected')
    local m={Name='Map1(TimberTown)',GetDescendants=function() return {} end}
    check(s.shadowStep({},nil,m,2) and c.message:find('progress from server',1,true),'unknown server progress waits')
    check(s.shadowDecode(nil)==nil and s.shadowDecode({})==nil,'missing progress is never treated as complete')
    local raw={}
    for id=1,10 do raw['ShadowTrainer'..id]=id<=8 end
    s.shadowProgress=s.shadowDecode(raw);s.shadowProgressAt=0
    check(s.shadowProgress.count==8 and #s.shadowProgress.remaining==2,'live 8/10 packet decoded')
    check(s.shadowProgress.remaining[1]==9 and s.shadowProgress.remaining[2]==10,'remaining IDs come from server')
    raw.ShadowTrainer10=nil
    check(s.shadowDecode(raw)==nil,'partial server packet rejected')
    raw.ShadowTrainer10=false
    check(s.shadowStep({},nil,m,2) and c.destination=='Map2(ShibuyaMall)','8/10 routes directly to Mall, never back to giver')
    local mall={Name='Map2(ShibuyaMall)',GetDescendants=function() return {} end}
    c.destination=nil
    check(s.shadowStep({},nil,mall,2) and c.message:find('#9',1,true),'missing loaded trainer names exact pending ID')
    check(c.destination==nil,'missing streamed target does not count as victory or completed map')
    c.now=31
    check(s.shadowStep({},nil,mall,2) and c.message:find('progress from server',1,true),'stale server data waits for refresh')
    c.now=0;s.shadowProgressAt=0
    c.opt.battle=false
    check(s.shadowStep({},nil,m,2) and c.message:find('Enable Auto Battle',1,true),'does not silently change battle toggle')
    c.opt.battle=true;c.attrs.CurrentRoom='Room(House9)'
    check(s.shadowStep({},nil,m,2) and c.message:find('Leave Room(House9)',1,true),'incomplete trainers do not return to giver while indoors')
    c.attrs.CurrentRoom=nil
    check(not s.shadowStep({},nil,m,1),'already completed mastery is not rerun by trainer helper')
    check(s.shadowStep({},nil,m,3) and s.shadowRun==nil,'door stage stops trainer automation')
    check(s.shadowStep({},nil,m,4) and c.message:find('next:',1,true),'ritual stage never initiates sacrifice')
    check(s.shadowStep({},nil,{Name='Map3(DawnIsland)'},2) and c.destination=='Map2(ShibuyaMall)','other map routes directly to pending trainer map')
    local enemy=npc(9,true)
    enemy.HumanoidRootPart.Position=setmetatable({},{__sub=function() return {Magnitude=10} end})
    mall.GetDescendants=function() return {enemy} end
    c.now=0
    check(s.shadowStep({Position=0},nil,mall,2) and c.approached==enemy,'Mall trainer reaches teleport interaction path')
    check(not s.seen[enemy:GetFullName()],'approach alone never claims victory')
    s.attempts=3;c.approached=nil
    check(s.shadowStep({Position=0},nil,mall,2) and c.approached==nil and s.nextAt==10,'failed interactions back off without skipping trainer')
    check(not s.seen[enemy:GetFullName()],'failed interaction never marks trainer beaten')
    raw.ShadowTrainer9=true;s.shadowProgress=s.shadowDecode(raw)
    check(s.shadowStep({},nil,mall,2) and c.destination=='Map2(ShibuyaStation)','9/10 routes to Station')
    raw.ShadowTrainer10=true;s.shadowProgress=s.shadowDecode(raw)
    check(s.shadowStep({},nil,mall,2) and c.destination=='Map1(TimberTown)','only server 10/10 returns to Timber')
    check(not s.shadowStep({},nil,m,2),'server 10/10 enables giver navigation')
    check(not s.shadowStep({},nil,m,2),'giver navigation persists across ticks at 10/10')
    c.opt.sideId='other'
    check(not s.shadowStep({},nil,m,2),'unrelated side quest unchanged')
    return {passed=count}
end
