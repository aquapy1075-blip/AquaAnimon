return function(source)
    source=source:gsub('\r\n','\n')
    local count=0
    local function check(v,msg) count+=1;assert(v,msg) end
    local function extract(name)
        local start=assert(source:find('function side.'..name..'(',1,true))
        return source:sub(start,assert(source:find('\nend',start,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local side,opt,player=ctx.side,ctx.opt,ctx.player
        local active=true
        local os={clock=function() return ctx.now end}
        local function at(x,...) for i=1,select('#',...) do if not x then return end;x=x[select(i,...)] end;return x end
        ]]..extract('shadowCandidate')..'\n'..extract('shadowStep')..'\nreturn side end'))()
    local function npc(id,enabled,attrs)
        local n={Name='ShadowTrainer'..id,attrs=attrs or {},HumanoidRootPart={Position=0}}
        function n:IsA(k) return k=='Model' end
        function n:GetAttribute(k) return self.attrs[k] end
        function n:FindFirstChild(k) return self[k] end
        function n:FindFirstChildWhichIsA() return {MaxActivationDistance=enabled and 15 or 0} end
        function n:GetFullName() return 'map.ShadowTrainers.'..self.Name end
        return n
    end
    local c={now=0,opt={sideId='adaptation',battle=true},side={seen={},rows={adaptation={text='door'}}},attrs={}}
    c.player={GetAttribute=function(_,k) return c.attrs[k] end}
    c.side.wait=function(msg) c.message=msg end
    c.side.shadowTravel=function(dest) c.destination=dest end
    c.side.approach=function(n) c.approached=n end
    local s=factory(c)
    check(s.shadowCandidate(npc(1,true),'Map1(TimberTown)'),'Timber trainer admitted')
    check(s.shadowCandidate(npc(10,true),'Map2(Shibuya)'),'Shibuya trainer admitted')
    check(not s.shadowCandidate(npc(6,true),'Map1(TimberTown)'),'wrong map ID rejected')
    check(not s.shadowCandidate(npc(11,true),'Map2(Shibuya)'),'out of range rejected')
    check(not s.shadowCandidate(npc(1,false),'Map1(TimberTown)'),'disabled native detector rejected')
    check(not s.shadowCandidate(npc(1,true,{Defeated=true}),'Map1(TimberTown)'),'defeated rejected')
    check(not s.shadowCandidate(npc(1,true,{Fainted=true}),'Map1(TimberTown)'),'fainted rejected')
    local m={Name='Map1(TimberTown)'}
    check(s.shadowStep({},nil,m,2) and c.message:find('Loading ShadowTrainers',1,true),'missing streamed folder waits, never completes')
    check(not s.shadowRun.checked[m.Name],'missing folder not marked checked')
    m.NPCs={Trainers={ShadowTrainers={GetChildren=function() return {} end}}}
    c.now=5
    check(s.shadowStep({},nil,m,2) and not c.destination,'empty loaded folder receives streaming grace')
    c.now=16
    check(s.shadowStep({},nil,m,2) and c.destination=='Map2(Shibuya)','exhausted Timber routes to Shibuya')
    local m2={Name='Map2(Shibuya)',NPCs=m.NPCs}
    c.destination=nil;c.now=20
    check(s.shadowStep({},nil,m2,2) and not c.destination,'new map receives fresh streaming grace')
    c.now=36
    check(s.shadowStep({},nil,m2,2) and c.destination=='Map1(TimberTown)','both checked returns to giver map')
    c.now=40;s.shadowStep({},nil,m,2)
    c.now=56
    check(not s.shadowStep({},nil,m,2),'after both map passes normal giver navigation resumes')
    c.now=57
    check(not s.shadowStep({},nil,m,2),'giver navigation remains active across ticks until server quest step changes')
    c.opt.battle=false
    check(s.shadowStep({},nil,m,2) and c.message:find('Enable Auto Battle',1,true),'does not silently change battle toggle')
    c.opt.battle=true;c.attrs.CurrentRoom='Room(House9)'
    check(not s.shadowStep({},nil,m,2),'giver room uses existing room/dialogue routing')
    c.attrs.CurrentRoom=nil
    check(not s.shadowStep({},nil,m,1),'already completed mastery is not rerun by trainer helper')
    check(s.shadowStep({},nil,m,3) and s.shadowRun==nil,'door stage stops trainer automation')
    check(s.shadowStep({},nil,m,4) and c.message:find('next:',1,true),'ritual stage never initiates sacrifice')
    check(s.shadowStep({},nil,{Name='Map3(DawnIsland)'},2) and c.destination=='Map1(TimberTown)','other map routes to Timber')
    local enemy=npc(2,true)
    enemy.HumanoidRootPart.Position=setmetatable({},{__sub=function() return {Magnitude=10} end})
    m.NPCs.Trainers.ShadowTrainers.GetChildren=function() return {enemy} end
    c.now=60
    check(s.shadowStep({Position=0},nil,m,2) and c.approached==enemy,'available shadow trainer reaches interaction path')
    check(not s.seen[enemy:GetFullName()],'approach alone never claims victory')
    s.attempts=3;c.approached=nil
    check(s.shadowStep({Position=0},nil,m,2) and c.approached==nil and s.nextAt==70,'failed interactions back off without skipping trainer')
    check(not s.seen[enemy:GetFullName()],'failed interaction never marks trainer beaten')
    c.opt.sideId='other'
    check(not s.shadowStep({},nil,m,2),'unrelated side quest unchanged')
    return {passed=count}
end
