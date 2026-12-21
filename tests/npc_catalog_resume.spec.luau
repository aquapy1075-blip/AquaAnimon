return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local function node(name,class,parent,attrs)
        local n={Name=name,class=class or 'Folder',Parent=parent,children={},attrs=attrs or {}}
        if parent then table.insert(parent.children,n) end
        function n:IsA(kind) return self.class==kind end
        function n:GetAttribute(key) return self.attrs[key] end
        function n:FindFirstChild(name) for _,v in ipairs(self.children) do if v.Name==name then return v end end end
        function n:FindFirstChildWhichIsA(kind,recursive)
            for _,v in ipairs(self.children) do
                if v:IsA(kind) then return v end
                if recursive then local found=v:FindFirstChildWhichIsA(kind,true);if found then return found end end
            end
        end
        function n:FindFirstAncestor(name) local p=self.Parent;while p do if p.Name==name then return p end;p=p.Parent end end
        function n:IsDescendantOf(parent) local p=self.Parent;while p do if p==parent then return true end;p=p.Parent end;return false end
        function n:GetDescendants()
            local result={}
            for _,v in ipairs(self.children) do table.insert(result,v);for _,d in ipairs(v:GetDescendants()) do table.insert(result,d) end end
            return result
        end
        return n
    end
    local function trainer(parent,name,input)
        local t=node(name,'Model',parent,{TrainerParty='17:20'})
        node('HumanoidRootPart','BasePart',t)
        if input then local d=node('NPCClick','ClickDetector',t);d.MaxActivationDistance=0 end
        return t
    end
    local factory=assert(loadstring([[return function(ctx)
        local trainers={on=true,zone=ctx.map.Name}
        local opt=ctx.opt
        local os={clock=function() return ctx.now end}
        local function at(x,...) for i=1,select('#',...) do x=x and x:FindFirstChild(select(i,...)) end;return x end
        local function currentMap() return ctx.current end
        ]]..extract('npcDisplayMap')..'\n'..extract('groups')..'\n'..extract('belongs')..'\n'..extract('label')..'\n'..extract('valid')..'\n'..extract('list')..[[
        return trainers
    end]]))()
    local map=node('Map3(DawnIsland)')
    local regular=node('Trainers',nil,node('NPCs',nil,map))
    local kid=trainer(regular,'KidPirateOnion',true)
    local route=node('Trainers',nil,node('Section(Route3)',nil,map))
    local bandit=trainer(route,'Route3Bandit1',true);bandit.attrs.TrainerName='Gus'
    local doubles=node('DoubleBattles',nil,node('Npcs',nil,node('MapBuilds',nil,map)))
    local pair=node('Route2Pair1',nil,doubles)
    local left=trainer(pair,'Islander13',true)
    trainer(pair,'Islander14',true)
    trainer(node('IslanderDuo',nil,doubles),'Islander15',false)
    trainer(node('DoubleBattles',nil,node('BattleScenes',nil,map)),'SceneClone',true)
    trainer(node('DoubleBattles',nil,node('Unspawned',nil,map)),'UnspawnedClone',true)
    local ctx={map=map,current=map,now=100,opt={npcChoices={[map.Name]={'Trainers / KidPirateOnion'}}}}
    local t=factory(ctx)
    check(#t.groups(map)==3,'Dawn double trainers under MapBuilds/Npcs are discovered beside both existing trainer groups')
    check(#t.list(map)==4,'catalog includes disabled native inputs but excludes input-less templates and hidden scene copies')
    check(t.valid(left) and t.belongs(map,left),'double trainer with a temporarily locked click remains a selectable catalog entry')
    check(t.label(left)=='Route2Pair1 / Islander13','new double labels use stable native pair/member names')
    check(t.label(kid)=='Trainers / KidPirateOnion' and t.label(bandit)=='Route 3 / Gus (Route3Bandit1)','existing saved trainer labels remain unchanged')
    check(t.npcDisplayMap()==map,'active farm map is displayed while the player is there')
    local eventMap=node('Map(Christmas)');ctx.current=eventMap
    check(t.npcDisplayMap()==nil,'temporary event map does not replace the active farm map selector')
    check(ctx.opt.npcChoices[map.Name][1]=='Trainers / KidPirateOnion' and not ctx.opt.npcChoices[eventMap.Name],'event trip does not mutate or create selection lists')
    t.on=false
    check(t.npcDisplayMap()==eventMap,'when Auto NPC is off the selector follows intentional location changes')
    check(extract('step'):find('detector.MaxActivationDistance>0 and dist<=detector.MaxActivationDistance',1,true)~=nil,'interaction still obeys native positive range rather than forcing locked NPCs')
    local resumeFactory=assert(loadstring([[return function(ctx)
        local active,paused,travelling=true,false,false
        local opt=ctx.opt or {}
        local recovery={}
        local game={JobId='JobOne'}
        local position=setmetatable({},{__sub=function() return {Magnitude=0} end})
        local cf={Position=position}
        local character={GetPivot=function() return cf end,PivotTo=function(_,value) ctx.pivot=value end}
        local player={Character=character,GetAttribute=function(_,key) return ctx.attrs[key] end}
        local root,h={Position=position,Anchored=false},{Health=100,WalkSpeed=16}
        local trainers={on=true,zone='Farm',seen={AlreadyFinished=true},hunt={}}
        trainers.stop=function() trainers.on=false;trainers.npcHome=nil end
        trainers.currentRoomName=function() return ctx.room end
        trainers.debug=function() end
        local os={clock=function() return 100 end}
        local Vector3={zero={}}
        local task={wait=function() end}
        local drops={watch=function() return ctx.event end}
        local function currentMap() return {Name=ctx.map} end
        local function rig() return root,h end
        local function inBattle() return ctx.battle end
        local function say(value) ctx.status=value end
        local function halt() end
        local function travelTask(fn) table.insert(ctx.jobs,fn) end
        local function mapPath() return not ctx.noRoute and {} or nil end
        local function followMaps(_,destination,_,_,allowed) if not allowed() then return false end;ctx.map=destination;return true end
        ]]..extract('npcSaveHome')..'\n'..extract('npcHomeValid')..'\n'..extract('npcResume')..'\n'..extract('step')..[[
        return trainers,root,h
    end]]))()
    local function trip() return {map='Farm',attrs={},jobs={}} end
    local r=trip();local npc,root,h=resumeFactory(r)
    npc.sailing={};npc.shore={};npc.shoreClick={}
    npc.npcSaveHome();local home=npc.npcHome
    check(home and home.map=='Farm' and npc.on,'script-managed travel captures origin without disabling Auto NPC')
    check(not npc.sailing and not npc.shore and not npc.shoreClick,'temporary event travel suspends old NPC Surf steering')
    r.map='Christmas'
    npc.npcSaveHome()
    check(npc.npcHome==home,'nested event/heal/shop travel cannot overwrite the original farm destination')
    npc.step(root,h)
    check(npc.on and npc.npcHome==home,'temporary map mismatch no longer stops the active trainer farm')
    check(npc.npcResume() and #r.jobs==1,'event completion schedules return to the saved farm')
    table.remove(r.jobs,1)()
    check(r.map=='Farm' and r.pivot==home.cf and npc.npcHome==nil and npc.on,'return confirms farm map/position and leaves Auto NPC enabled')
    check(npc.seen.AlreadyFinished,'return preserves NPC route progress instead of clearing completed trainers')
    r=trip();npc=resumeFactory(r);npc.npcSaveHome();r.map='Christmas';r.event='Note'
    check(not npc.npcResume() and #r.jobs==0 and npc.npcHome~=nil,'higher-priority event defers return without losing the origin')
    r.event=nil;npc.eventLoot={}
    check(not npc.npcResume() and npc.npcHome~=nil,'pending event rewards settle before returning to farm')
    r=trip();npc=resumeFactory(r);npc.npcSaveHome();r.map='Christmas';npc.on=false
    check(not npc.npcResume() and npc.npcHome==nil,'turning Auto NPC off cancels automatic return')
    r=trip();npc=resumeFactory(r);npc.npcSaveHome();r.map='Christmas';r.noRoute=true;npc.npcResume();table.remove(r.jobs,1)()
    check(npc.on and npc.npcHome.retryAt==105,'missing route retries later while retaining farm state')
    r=trip();npc,root,h=resumeFactory(r);r.map='ManualOtherMap';npc.step(root,h)
    check(not npc.on,'unmanaged manual location changes retain the old stop behavior')
    local save=assert(source:find('    trainers.npcSaveHome()\n    travelling=true',1,true))
    check(save~=nil,'central travel wrapper captures trainer origin before departure')
    check(source:find('local m=trainers.npcDisplayMap()',1,true)~=nil,'real trainer dropdown refresh uses the pinned display-map guard')
    local updateFirst=assert(source:find('local function update()',1,true))
    local update=source:sub(updateFirst)
    check(assert(update:find('trainers.pawnIdle()',1,true))<assert(update:find('trainers.npcResume()',1,true)),'trainer return remains below event/boss/shop priorities')
    local battleStart=assert(source:find('    if trainers.on and inBattle() then',updateFirst,true))
    local battleEnd=assert(source:find('    if opt.sideQuest and trainers.on then',battleStart,true))
    local battleFactory=assert(loadstring([[return function(eventFight)
        local trainers={on=true,eventFight=eventFight,hunt={}}
        local responses=0
        trainers.noteResponse=function() responses+=1 end
        local player={GetAttribute=function() return nil end}
        local os={clock=function() return 100 end}
        local function inBattle() return true end
        ]]..source:sub(battleStart,battleEnd-1)..'\nreturn responses end'))()
    check(battleFactory(true)==0 and battleFactory(false)==1,'event battles cannot mark an unrelated trainer completed')
    return {passed=checks}
end
