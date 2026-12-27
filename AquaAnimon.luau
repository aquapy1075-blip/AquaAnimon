if game.PlaceId ~= 129477109743872 then return end
if not game:IsLoaded() then game.Loaded:Wait() end
do
    local close = getgenv().AquaAnimonClose
    if type(close) == "function" then close() end
end

-- Pure decisions, shared by the controller and the tests.
local function classify(explicit, actual, normal, rare)
    if explicit == true then return "shiny" end
    if actual and rare and rare ~= normal and actual == rare then return "shiny" end
    if actual and normal and rare and normal ~= rare and actual == normal then return "normal" end
    return "unknown"
end
local function decision(kind, rarity, confirmed, opt)
    if kind ~= "double" and kind ~= "raid" and kind ~= "wild" and kind ~= "horde" and kind ~= "trainer" and kind ~= "story" and kind ~= "npc" then return "manual" end
    if rarity == "shiny" then
        if kind == "wild" and opt.catch then return "catch" end
        return "protect"
    end
    if (kind == "wild" or kind == "horde") and rarity ~= "normal" and not confirmed then return "verify" end
    return "fight"
end
local function bestMove(list,preferSpread)
    local spread=false
    if preferSpread then
        for _,v in ipairs(list) do
            if v.pp>0 and v.fallback>0 and (v.spreadTargets or 0)>=2 then spread=true;break end
        end
    end
    local complete=true
    for _,v in ipairs(list) do
        if v.pp>0 and v.fallback>0 and (not spread or (v.spreadTargets or 0)>=2) and not v.low then complete=false end
    end
    local best,score=nil,0
    for _,v in ipairs(list) do
        if v.pp>0 and v.fallback>0 and (not spread or (v.spreadTargets or 0)>=2) then
            local value=complete and (v.low+v.high)/2 or v.fallback
            if value>score or (value==score and best and v.fallback>best.fallback) then
                best,score=v,value
            end
        end
    end
    return best and best.button
end

-- Aqua | Anímon • Real / WindUI
-- RightShift opens the menu. F6 stops Auto Hop. F8 pauses. End unloads.
if not game:IsLoaded() then game.Loaded:Wait() end
assert(game.GameId == 9936837729, "Only available in Anímon")
do
    local env=getgenv()
    if type(env.AquaAnimonClose)=="function" then return end
    local boot=env.AquaAnimonBoot
    if type(boot)=="table" and type(boot.at)=="number" and os.clock()-boot.at<150 then return end
    env.AquaAnimonBoot={build="v2.3.16",at=os.clock()}
end
do
    local players=game:GetService("Players")
    local storage=game:GetService("ReplicatedStorage")
    local function loaded()
        local player=players.LocalPlayer
        local data=storage:FindFirstChild("Data")
        local modules=storage:FindFirstChild("Modules")
        local remotes=storage:FindFirstChild("Remotes")
        return player and player:FindFirstChild("PlayerGui")
            and data and data:FindFirstChild("AnimonData")
            and modules and modules:FindFirstChild("BattleGuiModules")
            and remotes and remotes:FindFirstChild("RaidRemotes")
    end
    local deadline=os.clock()+120
    while not loaded() do
        assert(os.clock()<deadline,"Animon data is still loading; run the loader again after joining")
        task.wait(.5)
    end
    task.wait(2)
end
local Players = game:GetService("Players")
local UIS = game:GetService("UserInputService")
local Gui = game:GetService("GuiService")
local Run = game:GetService("RunService")
local Paths = game:GetService("PathfindingService")
local player = Players.LocalPlayer
local pg = player:WaitForChild("PlayerGui",10)
local world = workspace
local function at(x,...)
    for i=1,select("#",...) do
        if not x then return nil end
        x=x:FindFirstChild((select(i,...)))
    end
    return x
end
local function visible(x)
    if not x or not x.Parent then return false end
    while x and x~=pg do
        if x:IsA("GuiObject") and not x.Visible then return false end
        if x:IsA("LayerCollector") and not x.Enabled then return false end
        x=x.Parent
    end
    return x==pg
end
local function usable(x)
    return x and x:IsA("GuiButton") and x.Active and x.Interactable and visible(x)
end
local function rig()
    local c=player.Character
    return at(c,"HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid")
end
local function currentMap()
    return at(world,"Maps",player:GetAttribute("CurrentMap") or "")
end
local function battleUI() return at(pg,"Battle","Battle UI","Battle UI") end
local raidInCombat
local function inBattle()
    local battling=player:GetAttribute("InBattle")==true
    -- The raid keeps the battle screen mounted between lobby, fight and ceremony.
    if player:GetAttribute("InRaid")==true then return battling or (raidInCombat~=nil and raidInCombat()) end
    return battling or visible(battleUI())
end
local function mainUI(name) return at(pg,"Menus","MenuGui","MainGui",name) end
local function trustedFocus()
    return isrbxactive() and not UIS:GetFocusedTextBox() and not Gui.MenuIsOpen
end
local travelling=false
local trainers={version="v2.3.16",webhook=nil,alerted=false,sent=false,held=nil,stable=0,seenCount="",on=false,zone="",seen={},clicks=0,nextAt=0,target=nil}
trainers.submarine={message="Ready",serial=0}
trainers.hunt={miss={}}
trainers.raidBosses={"Blood Commander","Ant King","Beast King","China's Strongest","Goliath","King of Dragons"}
trainers.wild={labels={"Shiny Mode","Legend Mode","Signature Mode","Item Mode","Horde Mode","Unit Mode"}}
trainers.coop={generation=0}
function trainers.currentRoomName()
    for _,key in ipairs({"CurrentRoom","RestoreRoom"}) do
        local name=player:GetAttribute(key)
        if type(name)=="string" and name~="" then return name end
    end
end
function trainers.marineLocationDefinitions()
    return {
        ["Marine Outpost"]={map="Map4(MarineOutpost)"},
        ["Route 4"]={map="Map4(MarineOutpost)",markers={"AreaTrigger(Route4)","Snow Pile","Section(Route4)"}},
        ["Marine Headquarters"]={map="Map4(MarineOutpost)",markers={"MarineHeadquarters","Marine Headquarters","Headquarters"}},
        ["Marine Battlefield"]={map="Map4(MarineOutpost)",markers={"MarineBattlefield","Marine Battlefield","Battlefield"}},
        ["The Dojo"]={map="Map4(MarineOutpost)",room="Room(Dojo)"},
        ["Throne Room"]={map="Map4(MarineOutpost)",room="Room(ThroneRoom)",markers={"ThroneRoom","Throne Room"}},
        ["Pirate Hideout"]={map="Map4(MarineOutpost)",gate={"MapBuilds","Tower","PirateTowerHideout","PirateHideoutGate"},arrival="PirateHideout_Land"},
        ["Marine Outpost Secret Den"]={map="Map4(MarineOutpost)",room="Room(MarineOutpostDen)"},
    }
end
trainers.marineLocations=trainers.marineLocationDefinitions()
function trainers.marineRoamingAllowed(place,unlock)
    local id=tonumber(unlock.speciesId)
    if id==196 or id==197 or id==198 then return place.map=="Map4(MarineOutpost)" end
    return not unlock.map or unlock.map==place.map
end
function trainers.nativeBattleTables(data)
    local rows={}
    for name,row in pairs(data.TypeChart or {}) do
        rows[name]={table.concat(row.superEffective or {}," "),table.concat(row.notVeryEffective or {}," "),table.concat(row.noEffect or {}," ")}
    end
    return rows
end
function trainers.executionAvailable(options,attributes,now)
    if not options.huntExecution then return false end
    local event=tostring(attributes.activeEvent or ""):lower():gsub("%W","")
    if event~="kingexecution" and event~="theexecution" and attributes.open~=true then return false end
    if type(attributes.endsAt)=="number" and now>=attributes.endsAt then return false end
    if attributes.unlocked~=true then return false end
    return true
end
function trainers.executionFinished(packet,userId)
    if type(packet)~="table" then return false end
    if packet.active==false then return true end
    local how=tostring(packet.how or ""):lower()
    if how=="executed" or how=="lost" or how=="freed" or how=="beaten" then return true end
    return how=="claimed" and packet.byId~=nil and tonumber(packet.byId)~=userId
end

function trainers.bossOrder(options)
    local order={"Dabura","Nicholas","Krampus","Raid","Giant"}
    if options.bossPriority=="St. Nicholas" then order[1],order[2]=order[2],order[1] end
    return order
end
function trainers.portalHopRanks(options)
    local ranks={}
    for i,v in ipairs({{"DeathNote","huntNote"},{"Meteor","huntDabura"},{"StarStudent","huntStar"},{"KingExecution","huntExecution"},{"ClownPirates","huntClown"}}) do
        if options[v[2]] then ranks[v[1]]=i end
    end
    if options.huntNicholas then
        ranks.StNicholas=options.bossPriority=="St. Nicholas" and 1.5 or 2.5
    end
    return ranks
end
function trainers.portalPacket(events,raids,config)
    local packet={key="Main",rows={}}
    local definitions=config and config.EventRaids or {}
    local species={}
    if definitions.StNicholas and definitions.StNicholas.speciesId then species[definitions.StNicholas.speciesId]="StNicholas" end
    if definitions.MeteorCrash and definitions.MeteorCrash.speciesId then species[definitions.MeteorCrash.speciesId]="Meteor" end
    local function append(data,raid)
        if type(data)~="table" or data.key~="Main" or type(data.rows)~="table" then return end
        for _,row in ipairs(data.rows) do
            if type(row)=="table" then
                local ev=row.ev
                if raid then ev=species[tonumber(row.s)] or ev end
                if ev=="Nicholas" or ev=="St. Nicholas" then ev="StNicholas" end
                if ev=="MeteorCrash" then ev="Meteor" end
                if ev then
                    local copy=table.clone(row)
                    copy.ev=ev
                    table.insert(packet.rows,copy)
                end
            end
        end
    end
    append(events,false)
    append(raids,true)
    return packet
end
function trainers.portalHopCandidates(packet,options,job,now,visited,wallTime,slots)
    if type(packet)~="table" or packet.key~="Main" or type(packet.rows)~="table" then return nil end
    local ranks=trainers.portalHopRanks(options)
    local rows,seen={},{}
    for _,r in ipairs(packet.rows) do
        if type(r)=="table" and ranks[r.ev] and type(r.job)=="string" and r.job~="" and r.job~=job
            and type(r.n)=="number" and type(r.max)=="number" and r.max-r.n>=slots
            and type(r.e)=="number" and r.e>now+60
            and (not visited[r.job] or wallTime-visited[r.job]>1200) then
            table.insert(rows,r)
        end
    end
    table.sort(rows,function(a,b)
        if ranks[a.ev]~=ranks[b.ev] then return ranks[a.ev]<ranks[b.ev] end
        if a.e~=b.e then return a.e>b.e end
        return a.job<b.job
    end)
    local ids={}
    for _,r in ipairs(rows) do
        if not seen[r.job] then seen[r.job]=true;table.insert(ids,r.job) end
    end
    return ids
end

local opt={language="English",farmUnitArea="",farmUnitTargets={},hopMode="Classic",bossPriority="Dabura",autoDiving=false,huntNote=false,huntStar=false,catchGiant=true,catchDabura=true,catchRaid=true,huntGiant=false,huntDabura=false,huntRaid=false,huntHop=false,dropWebhook="",dropTargets={},GiantLoader="1",DaburaLoader="1",RaidLoader="Blood Commander",raidProfiles={},huntVisited={},shinyCell="AniCell",rollLimit=5,rollGrade="S",rollStat="Attack",rollAbility="",rollAbilities={},skipHorde=true,learnMode="Manual",eventESP=false,eventAuto=false,healZone="Route 1",healLocations={},antiAFK=true, npcChoices={},autoHeal=false,healSlot=1,repeatNPC=false, npcDelay=60, farm=false, battle=false, area="Nearest", range=250,
    showDamage=true, catchOnce=false, fastBattle=true, fastNPCDialogue=true,fastTrainerCycle=true,skipTrainerIntro=true, trainerSurfSpeed=40, healSlots={}, shinyFilter=false, shinySpecies={}, shinyArea="", wildModes={}, raidTargets=table.clone(trainers.raidBosses), coopRole="Off", coopPeerName="", coopPeerId=0, coopMembers={},
    pawnAuto=false,pawnMode="Remote",pawnItems={},pawnRarities={"common","uncommon","rare","epic","legendary"},pawnQuantity=1,pawnReserve=0,pawnDone={},pawnLedger={},pawnRetryAfter=0,
    fleeRaid=false,fleeDabura=false,fleeGiant=false,fleeKrampus=false,
    huntKrampus=false,catchKrampus=true,KrampusLoader="1",huntPresents=false,huntClown=false,
    huntNicholas=false,catchNicholas=true,fleeNicholas=false,NicholasLoader="1",huntExecution=false,catchExecution=true,
    zone="Route 1", targets={}, weaken=true, catchHP=25, catchCell="AniCell", catchCells={}, shinyCells={}, catch=false, slot=1, sideQuest=false, sideId="", talk=false, swap=false, ending=false,
    collect=false, radius=35, fly=false, speed=false, walk=24, air=34, noclip=false,
    esp=false, names=true, health=true, dist=true, limit=350, custom=nil, color="Mint",
    cap=false, fps=60, background=false, bgfps=15, hide3d=false}
local active,paused=true,false
local http=game:GetService("HttpService")
local file="AquaAnimon_"..player.UserId..".json"
function trainers.configSnapshot()
    local copy=table.clone(opt)
    copy.custom=opt.custom and opt.custom:ToHex() or nil
    copy.paused=paused
    return copy
end
local function saveConfig()
    if trainers.importing then return end
    writefile(file,http:JSONEncode(trainers.configSnapshot()))
end
local function loadConfig()
    if not isfile(file) then return end
    local data=http:JSONDecode(readfile(file))
    for k,v in pairs(opt) do
        if type(data[k])==type(v) then opt[k]=data[k] end
    end
    local legacy={["Gần nhất"]="Nearest",["Giữ khu"]="Lock Area",["Ngọc"]="Mint",["Vàng"]="Gold",["Hồng"]="Pink",Lam="Blue"}
    opt.area=legacy[opt.area] or opt.area
    opt.color=legacy[opt.color] or opt.color
    if data.battle==nil then
        opt.battle=data.farm==true
        opt.farm=opt.battle and data.mode~="Battle only"
    end
    if not data.targets and type(data.unit)=="string" and data.unit~="None" and data.unit~="Không chọn" then
        opt.targets[opt.zone]={data.unit}
    end
    paused=data.paused==true
    if type(data.custom)=="string" then opt.custom=Color3.fromHex(data.custom) end
    opt.coopRole,opt.coopPeerId,opt.coopPeerName,opt.coopMembers=data.coopRole,data.coopPeerId,data.coopPeerName,data.coopMembers
end
function trainers.normalizeHealSlots(value,legacy)
    local result={}
    for slot=1,5 do
        if type(value)=="table" and table.find(value,slot) then table.insert(result,slot) end
    end
    if #result==0 then
        local slot=tonumber(legacy)
        if not slot or slot~=slot or slot<1 or slot>5 or slot%1~=0 then slot=1 end
        result[1]=slot
    end
    return result
end
function trainers.farmUnitFact(mon,area,targets)
    local list=type(targets)=="table" and targets[area]
    if type(list)~="table" or #list==0 or type(mon)~="table" or type(mon.name)~="string" then return nil end
    return table.find(list,mon.name)~=nil
end
function trainers.wildModeSignature()
    return table.concat(opt.wildModes,"|").."|"..opt.farmUnitArea.."|"..table.concat(opt.farmUnitTargets[opt.farmUnitArea] or {},"|")
end

function trainers.normalizeWildModes(value)
    local result={}
    if type(value)~="table" then return result end
    for _,label in ipairs(trainers.wild.labels) do
        if table.find(value,label) or value[label]==true then table.insert(result,label) end
    end
    return result
end
function trainers.wildModeDecision(modes,facts)
    if #modes==0 then return "off" end
    if table.find(modes,"Unit Mode") and facts["Shiny Mode"]==true then return "keep" end
    if table.find(modes,"Unit Mode") and facts["Shiny Mode"]==nil then return "wait" end
    local unknown=false
    for _,label in ipairs(modes) do
        if facts[label]==true then return "keep" end
        if facts[label]~=false then unknown=true end
    end
    return unknown and "wait" or "run"
end
function trainers.wildMonFacts(mon,tags,data)
    if type(mon)~="table" or type(mon.speciesId)~="number" or type(mon.name)~="string" then return {} end
    local facts={}
    if type(tags)=="table" then
        facts["Legend Mode"]=table.find(tags,"legendary")~=nil
            or table.find(tags,"mythic")~=nil or table.find(tags,"limited")~=nil
        facts["Shiny Mode"]=table.find(tags,"shiny")~=nil
    end
    if mon.speciesId==243 then facts["Legend Mode"]=true end
    if mon.shiny==true or mon.isShiny==true then facts["Shiny Mode"]=true
    elseif facts["Shiny Mode"]==nil and (mon.shiny==false or mon.isShiny==false) then facts["Shiny Mode"]=false end
    local function hasItem(item)
        return type(item)=="string" and item~="" and item:lower()~="none"
    end
    facts["Item Mode"]=hasItem(mon.heldItem) or hasItem(mon.carriedItem)
    local ability=mon.ability
    local species=data and data.Anidex and data.Anidex[mon.speciesId]
    local definition=data and data.Abilities and data.Abilities[ability]
    if ability=="Signature" or (ability~=nil and species and ability==species.ability)
        or (definition and definition.tier=="signature") then facts["Signature Mode"]=true
    elseif type(ability)=="string" and ability~="" and species and definition
        and type(definition.tier)=="string" then facts["Signature Mode"]=false end
    return facts
end
function trainers.wildGroupFacts(members,isHorde)
    local facts={["Horde Mode"]=isHorde and #members>=2 or false}
    for _,label in ipairs({"Shiny Mode","Legend Mode","Signature Mode","Item Mode","Unit Mode"}) do
        local found,unknown=false,#members==0
        for _,member in ipairs(members) do
            found=found or member[label]==true
            unknown=unknown or member[label]==nil
        end
        if found then facts[label]=true elseif not unknown then facts[label]=false end
    end
    return facts
end
function trainers.normalizeCatchCells(value,legacy,labels)
    local result,seen={},{}
    for _,id in ipairs(type(value)=="table" and value or {}) do
        if type(id)=="string" and labels[id] and not seen[id] then
            seen[id]=true;table.insert(result,id)
        end
    end
    if #result==0 and labels[legacy] then table.insert(result,legacy) end
    return result
end
function trainers.selectCatchCell(priority,counts)
    if type(counts)~="table" then return nil,"Checking ball inventory" end
    for _,id in ipairs(priority) do
        local count=counts[id]
        if type(count)~="number" or count~=count or count<0 then return nil,"Checking ball inventory" end
        if count>0 then return id end
    end
    return nil,"Selected Catch Balls exhausted • catch paused"
end
function trainers.cellInventoryCounts(items,labels)
    if type(items)~="table" then return end
    local counts={}
    for id in pairs(labels) do counts[id]=0 end
    for _,item in pairs(items) do
        if type(item)~="table" or type(item.id)~="string" then return end
        if counts[item.id]~=nil then
            local n=tonumber(item.quantity)
            if not n or n~=n or n<0 or n==math.huge or n%1~=0 then return end
            counts[item.id]+=n
        end
    end
    return counts
end
function trainers.mergeCatchCells(previous,selected,order)
    local result,seen={},{}
    for _,list in ipairs({previous,order}) do
        for _,id in ipairs(list) do
            if selected[id] and not seen[id] then seen[id]=true;table.insert(result,id) end
        end
    end
    return result
end
function trainers.coopFriendTarget(friends,peerId,placeId,jobId)
    for _,friend in ipairs(friends) do
        if type(friend)=="table" and tonumber(friend.VisitorId)==peerId then
            if tonumber(friend.PlaceId)~=placeId then return nil,"Friend is not in this place" end
            local id=friend.GameId
            if type(id)~="string" or #id~=36 or not id:match("^%x+%-%x+%-%x+%-%x+%-%x+$") then
                return nil,"Friend server hidden; allow friends to join"
            end
            if id==jobId then return nil,"Friend location still cached here; waiting for Roblox refresh" end
            return id
        end
    end
    return nil,"Friend offline, not listed, or joins disabled"
end
function trainers.coopLinkTarget(packet,peerId,jobId)
    if type(packet)~="table" or packet.ok~=true then
        return nil,type(packet)=="table" and type(packet.message)=="string" and packet.message:sub(1,120) or "Link lookup unavailable"
    end
    if packet.userId~=peerId then return nil,"Link returned a different player" end
    if packet.key~="Main" then return nil,"Host is outside the main Animon place" end
    local id=packet.jobId
    if type(id)~="string" or #id~=36 or not id:match("^%x+%-%x+%-%x+%-%x+%-%x+$") then return nil,"Link server unavailable" end
    if packet.here==true or id==jobId then return nil,"Host location still here; waiting for replication" end
    for _,key in ipairs({"n","max"}) do
        local v=packet[key]
        if v~=nil and (type(v)~="number" or v~=v or v<0 or v==math.huge or v%1~=0) then return nil,"Link server capacity unavailable" end
    end
    if packet.n and packet.max and packet.n>=packet.max then return nil,"Host server full" end
    return id
end
function trainers.coopFollowChoice(c,now)
    local link=c.linkTarget and c.linkAt and now>=c.linkAt and now-c.linkAt<12 and c.linkTarget
    local friend=c.target and c.presenceAt and now>=c.presenceAt and now-c.presenceAt<45 and c.target
    if c.linkAt and now>=c.linkAt and now-c.linkAt<12 then
        if c.linkHere then return end
        if friend==c.linkBlockedJob then friend=nil end
    end
    local fallback=now<(c.linkFallbackUntil or 0)
    if link and not fallback then return link,"link" end
    if c.linkPending and now-c.linkPending.started<3 and not fallback then return end
    if friend then return friend,"friend" end
end
function trainers.coopLobbyDecision(role,selfId,peerId,packet,age,now,committed)
    if role=="Off" then return "ready" end
    if (role~="Host" and role~="Member") or peerId<=0 or peerId==selfId then return "wait","Apply a different raid partner" end
    if type(packet)~="table" then return "wait","Waiting for a fresh lobby update" end
    if age<0 then return "wait","Waiting for a lobby update" end
    -- LobbyTick is state-change driven, not a five-second heartbeat.
    -- The snapshot remains valid until the next event or InRaid reset.
    if packet.finished==true or packet.battling==true then return "started","Raid starting" end
    local endsAt=tonumber(packet.endsAt)
    if not endsAt then return "wait","Waiting for the lobby timer" end
    local own,peer
    for _,member in ipairs(type(packet.members)=="table" and packet.members or {}) do
        if type(member)=="table" then
            if tonumber(member.userId)==selfId then own=member end
            if tonumber(member.userId)==peerId then peer=member end
        end
    end
    if not own or not peer then
        if endsAt-now<=3 then return "leave","Partner missing at lobby timeout" end
        return "wait","Waiting for partner in the same raid lobby"
    end
    local ownSlot,peerSlot=tonumber(own.slot),tonumber(peer.slot)
    if not ownSlot or not peerSlot or ownSlot<0 or peerSlot<0 or ownSlot==peerSlot then return "wait","Waiting for distinct raid slots" end
    if peer.fighting==true then return "wait","Partner is still fighting" end
    local leadId=tonumber(peer.leadSpecies)
    if not (leadId and leadId>0) and not (type(peer.lead)=="string" and peer.lead~="") then
        return "wait","Waiting for partner's lineup"
    end
    if role=="Host" and peer.ready~=true then return "wait","Waiting for Member to Ready" end
    return "ready"
end
function trainers.coopUsernameValid(name)
    return type(name)=="string" and #name>=3 and #name<=20 and not name:find("[^%w_]")
end
function trainers.normalizeCoopMembers(members,selfId)
    if type(members)~="table" or #members>7 then return nil,"Choose at most 7 Members" end
    local result,ids,names={}, {}, {}
    local count=0
    for key,member in pairs(members) do
        if type(key)~="number" or key%1~=0 or key<1 or key>#members or type(member)~="table" then return nil,"Invalid Member list" end
        count+=1
        local id,name=member.id,member.name
        if type(id)~="number" or id~=id or id<=0 or id==math.huge or id%1~=0 or id==selfId then return nil,"Invalid Member ID" end
        if not trainers.coopUsernameValid(name) then return nil,"Invalid Member username" end
        if ids[id] or names[name:lower()] then return nil,"Duplicate Member" end
        ids[id],names[name:lower()]=true,true
    end
    if count~=#members then return nil,"Incomplete Member list" end
    for _,member in ipairs(members) do table.insert(result,{id=member.id,name=member.name}) end
    return result
end
function trainers.parseCoopNames(text,role)
    if role~="Host" and role~="Member" then return nil,"Choose Host or Member first" end
    local result,seen={},{}
    for token in tostring(text):gmatch("[^,%s;]+") do
        local name=token:gsub("^@","")
        if not trainers.coopUsernameValid(name) then return nil,"Use Roblox usernames, not display names" end
        local lower=name:lower()
        if seen[lower] then return nil,"Duplicate username @"..name end
        seen[lower]=true
        table.insert(result,name)
    end
    if #result<1 or #result>7 then return nil,"Enter 1–7 teammates; Member puts Host first" end
    return result
end
function trainers.coopTargetList(config)
    if type(config)~="table" then return {} end
    local role=config.coopRole
    if role=="Host" then
        local members=config.coopMembers
        if members~=nil and type(members)~="table" then return {} end
        if type(members)=="table" and next(members)~=nil then
            local normalized=trainers.normalizeCoopMembers(members,nil)
            return normalized or {}
        end
        local id,name=config.coopPeerId,config.coopPeerName
        if type(id)=="number" and id==id and id>0 and id~=math.huge and id%1==0 and trainers.coopUsernameValid(name) then
            return {{id=id,name=name}}
        end
        return {}
    elseif role=="Member" then
        local id,name=config.coopPeerId,config.coopPeerName
        if type(id)=="number" and id==id and id>0 and id~=math.huge and id%1==0 and trainers.coopUsernameValid(name) then
            local result={{id=id,name=name}}
            if config.coopMembers~=nil and type(config.coopMembers)~="table" then return {} end
            local members=trainers.normalizeCoopMembers(config.coopMembers or {},nil)
            if not members then return {} end
            for _,member in ipairs(members) do table.insert(result,member) end
            return trainers.normalizeCoopMembers(result,nil) or {}
        end
        return {}
    end
    return {}
end
function trainers.coopSanitizeConfig(config,selfId)
    local clean=type(config)=="table" and table.clone(config) or {}
    clean.coopRole,clean.coopPeerId,clean.coopPeerName,clean.coopMembers="Off",0,"",{}
    if type(config)~="table" then return clean end
    local function validId(id)
        return type(id)=="number" and id==id and id>0 and id~=math.huge and id%1==0 and id~=selfId
    end
    local role=config.coopRole
    if role=="Host" then
        local members=config.coopMembers
        if members~=nil and type(members)~="table" then return clean end
        if type(members)=="table" and next(members)~=nil then
            local normalized=trainers.normalizeCoopMembers(members,selfId)
            if not normalized then return clean end
            clean.coopRole,clean.coopMembers="Host",normalized
            if normalized[1] then clean.coopPeerId,clean.coopPeerName=normalized[1].id,normalized[1].name end
            return clean
        end
        local id,name=config.coopPeerId,config.coopPeerName
        if (id==0 or id==nil) and (name=="" or name==nil) then
            clean.coopRole="Host"
            return clean
        end
        if validId(id) and trainers.coopUsernameValid(name) then
            clean.coopRole,clean.coopMembers,clean.coopPeerId,clean.coopPeerName="Host",{{id=id,name=name}},id,name
        end
        return clean
    elseif role=="Member" then
        local id,name=config.coopPeerId,config.coopPeerName
        if (id==0 or id==nil) and (name=="" or name==nil) then
            local members=trainers.normalizeCoopMembers(config.coopMembers or {},selfId)
            if not members or #members>0 then return clean end
            clean.coopRole="Member"
            return clean
        end
        if validId(id) and trainers.coopUsernameValid(name) then
            local members=config.coopMembers
            if members~=nil and type(members)~="table" then return clean end
            local combined={{id=id,name=name}}
            local normalized=trainers.normalizeCoopMembers(members or {},selfId)
            if not normalized then return clean end
            for _,member in ipairs(normalized) do table.insert(combined,member) end
            if not trainers.normalizeCoopMembers(combined,selfId) then return clean end
            clean.coopRole,clean.coopPeerId,clean.coopPeerName,clean.coopMembers="Member",id,name,normalized
        end
    end
    return clean
end
function trainers.coopRequiredSlots(config)
    if type(config)~="table" or config.coopRole~="Host" then return 1 end
    return math.min(8,1+#trainers.coopTargetList(config))
end
function trainers.coopLabel(config)
    if type(config)~="table" then return "Off" end
    local targets=trainers.coopTargetList(config)
    if config.coopRole=="Host" then
        if #targets==0 then return "Host" end
        local names={}
        for _,target in ipairs(targets) do table.insert(names,target.name) end
        return "Host @"..table.concat(names,", @")
    elseif config.coopRole=="Member" then
        if #targets==0 then return "Member" end
        local names={}
        for _,target in ipairs(targets) do table.insert(names,target.name) end
        return "Member @"..table.concat(names,", @")
    end
    return "Off"
end
function trainers.coopInputText(config)
    if type(config)~="table" then return "" end
    local targets=trainers.coopTargetList(config)
    if config.coopRole=="Host" or config.coopRole=="Member" then
        local names={}
        for _,target in ipairs(targets) do table.insert(names,target.name) end
        return table.concat(names,", ")
    end
    return ""
end
function trainers.coopSwitchRole(config,role,selfId)
    if role~="Off" and role~="Host" and role~="Member" then return trainers.coopSanitizeConfig(config,selfId) end
    if type(config)=="table" and config.coopRole==role then return trainers.coopSanitizeConfig(config,selfId) end
    local clean=type(config)=="table" and table.clone(config) or {}
    clean.coopRole,clean.coopPeerId,clean.coopPeerName,clean.coopMembers=role,0,"",{}
    return trainers.coopSanitizeConfig(clean,selfId)
end
function trainers.coopGroupLobbyDecision(role,selfId,peers,packet,age,now,committed)
    if role=="Off" then return "ready" end
    if (role~="Host" and role~="Member") or type(peers)~="table" or #peers<1 or #peers>7 then return "wait","Apply the co-op roster" end
    local required={[selfId]=true}
    for _,peer in ipairs(peers) do
        if type(peer)~="table" or type(peer.id)~="number" or peer.id<=0 or peer.id%1~=0 or required[peer.id] then return "wait","Invalid co-op roster" end
        required[peer.id]=true
    end
    local action,reason="ready",nil
    for _,peer in ipairs(peers) do
        local nextAction,nextReason=trainers.coopLobbyDecision(role,selfId,peer.id,packet,age,now,committed)
        if nextAction=="started" then return nextAction,nextReason end
        if nextAction=="leave" then return nextAction,nextReason.." • @"..tostring(peer.name or peer.id) end
        if nextAction~="ready" and action=="ready" then action,reason=nextAction,nextReason.." • @"..tostring(peer.name or peer.id) end
    end
    local users,slots={},{}
    for _,member in ipairs(type(packet)=="table" and type(packet.members)=="table" and packet.members or {}) do
        if type(member)=="table" and required[tonumber(member.userId)] then
            local id,slot=tonumber(member.userId),tonumber(member.slot)
            if users[id] or (slot and slots[slot]) then return "wait","Waiting for distinct group raid slots" end
            users[id]=true
            if slot then slots[slot]=true end
        end
    end
    return action,reason
end
function trainers.coopGroupPresent(role,targets,lookup)
    if role=="Off" then return true end
    if (role~="Host" and role~="Member") or type(targets)~="table" or #targets<1 or #targets>7 then return false end
    if lookup==nil then return false end
    local count,seen=0,{}
    for key,item in pairs(targets) do
        count+=1
        if type(key)~="number" or key%1~=0 or key<1 or key>#targets or type(item)~="table" then return false end
        local id=item.id
        if type(id)~="number" or id~=id or id<=0 or id==math.huge or id%1~=0 or seen[id] then return false end
        seen[id]=true
    end
    if count~=#targets then return false end
    for _,item in ipairs(targets) do
        local ok,found=pcall(function() return lookup:GetPlayerByUserId(item.id) end)
        if not ok or not found then return false end
    end
    return true
end
function trainers.coopGroupSettled(role,targets,lookup)
    if role=="Off" then return true end
    if not trainers.coopGroupPresent(role,targets,lookup) then return false end
    for _,item in ipairs(targets) do
        local ok,found=pcall(function() return lookup:GetPlayerByUserId(item.id) end)
        if not ok or not found then return false end
        local okBusy,busy=pcall(function()
            return found:GetAttribute("InRaid")==true or found:GetAttribute("InBattle")==true
        end)
        if not okBusy or busy then return false end
    end
    return true
end
function trainers.coopGroupHopAllowed(role,targets,lookup,auto)
    if role=="Off" then return true end
    if role~="Host" or type(targets)~="table" or #targets<1 or #targets>7 then return false end
    local count,seen=0,{}
    for key,item in pairs(targets) do
        count+=1
        if type(key)~="number" or key%1~=0 or key<1 or key>#targets or type(item)~="table" then return false end
        local id=item.id
        if type(id)~="number" or id~=id or id<=0 or id==math.huge or id%1~=0 or seen[id] then return false end
        seen[id]=true
    end
    if count~=#targets then return false end
    if lookup==nil then return false end
    for _,item in ipairs(targets) do
        local ok,found=pcall(function() return lookup:GetPlayerByUserId(item.id) end)
        if not ok then return false end
        if not found then
            if auto then return false end
        else
            local okBusy,busy=pcall(function()
                return found:GetAttribute("InRaid")==true or found:GetAttribute("InBattle")==true
            end)
            if not okBusy or busy then return false end
        end
    end
    return true
end
function trainers.coopHopAllowed(role,peerPresent,peerBusy,auto)
    if role~="Off" and peerBusy==true then return false end
    local busy=peerBusy==true
    local found=peerPresent~=nil and peerPresent~=false and {
        GetAttribute=function(_,key) return (key=="InRaid" or key=="InBattle") and busy or nil end
    } or nil
    local lookup={GetPlayerByUserId=function(_,id) if id==1 then return found end end}
    return trainers.coopGroupHopAllowed(role,{{id=1}},lookup,auto)
end
function trainers.buildRaidProfile(ids,units,previous)
    if type(ids)~="table" or type(units)~="table" or #ids<1 or #ids>5 or #ids~=#units then return nil,"Party snapshot incomplete" end
    local profile={ids=table.clone(ids),units={}}
    local seen={}
    for i,unit in ipairs(units) do
        local id=ids[i]
        if id==nil or seen[tostring(id)] then return nil,"Missing or duplicate party ID" end
        seen[tostring(id)]=true
        if type(unit)~="table" or type(unit.name)~="string" or type(unit.moves)~="table" or #unit.moves<1 or #unit.moves>4 then
            return nil,"Party names or moves unavailable"
        end
        local entry={name=unit.name,moves={}}
        for _,move in ipairs(unit.moves) do
            local moveId=type(move)=="table" and move.id or move
            if type(moveId)~="string" or moveId=="" then return nil,"Move data incomplete" end
            table.insert(entry.moves,moveId)
        end
        local old=type(previous)=="table" and type(previous.units)=="table" and previous.units[i]
        if type(old)=="table" and type(old.moves)=="table" and type(previous.ids)=="table" and tostring(previous.ids[i])==tostring(id)
            and #old.moves==#entry.moves then
            local same=true
            for j,moveId in ipairs(entry.moves) do if old.moves[j]~=moveId then same=false; break end end
            if same then entry.order=old.order end
        end
        profile.units[i]=entry
    end
    return profile
end
function trainers.exportConfigData(snapshot,userId,build)
    local settings=table.clone(snapshot)
    settings.dropWebhook=nil
    return {format="AquaAnimonConfig",schema=1,userId=userId,build=build,settings=settings}
end
function trainers.prepareConfigImport(document,current,userId)
    if type(document)~="table" or document.format~="AquaAnimonConfig" or document.schema~=1 or type(document.settings)~="table" then
        return nil,"Invalid AquaAnimon export or unsupported schema"
    end
    if document.userId~=userId then return nil,"This config belongs to a different Roblox account" end
    local count=0
    local function finite(value) return type(value)=="number" and value==value and math.abs(value)<1e12 end
    local function clone(value,depth)
        count=count+1
        if count>20000 or depth>12 then error("Config exceeds size/depth limits") end
        local kind=type(value)
        if kind=="string" then assert(#value<=8192,"Config string too long");return value end
        if kind=="number" then assert(finite(value),"Invalid config number");return value end
        if kind=="boolean" then return value end
        assert(kind=="table","Invalid config value")
        local copy={}
        for key,item in pairs(value) do
            assert(type(key)=="string" or (finite(key) and key>=1 and key%1==0),"Invalid config key")
            if type(key)=="string" then assert(#key<=256,"Config key too long") end
            copy[key]=clone(item,depth+1)
        end
        return copy
    end
    local function strings(value)
        for k,v in pairs(value) do if type(k)~="number" or k<1 or k%1~=0 or k>#value or type(v)~="string" then return false end end
        return true
    end
    local ok,result=pcall(function()
        local clean=clone(document.settings,0)
        local merged=clone(current,0)
        for key,value in pairs(clean) do
            if key~="dropWebhook" and key~="custom" and key~="paused" and current[key]~=nil then
                assert(type(value)==type(current[key]),"Wrong type for "..key)
                merged[key]=value
            end
        end
        if clean.custom~=nil then assert(type(clean.custom)=="string" and clean.custom:match("^%x%x%x%x%x%x$"),"Invalid custom color") end
        merged.custom=clean.custom
        for _,key in ipairs({"rollAbilities","wildModes","raidTargets","dropTargets","pawnItems","pawnRarities","shinySpecies","catchCells","shinyCells"}) do
            if merged[key]~=nil then assert(type(merged[key])=="table" and strings(merged[key]),"Invalid list: "..key) end
        end
        for _,key in ipairs({"npcChoices","targets","farmUnitTargets"}) do
            for zone,list in pairs(merged[key]) do assert(type(zone)=="string" and type(list)=="table" and strings(list),"Invalid selections: "..key) end
        end
        for zone,position in pairs(merged.healLocations) do
            assert(type(zone)=="string" and type(position)=="table" and #position==3 and finite(position[1]) and finite(position[2]) and finite(position[3]),"Invalid heal location")
        end
        for jobId,stamp in pairs(merged.huntVisited) do assert(type(jobId)=="string" and finite(stamp) and stamp>=0,"Invalid visited server") end
        for key,profile in pairs(merged.raidProfiles) do
            assert(type(key)=="string" and type(profile)=="table","Invalid raid profile")
            local rebuilt,reason=trainers.buildRaidProfile(profile.ids,profile.units,profile)
            assert(rebuilt,reason)
            for i,unit in ipairs(rebuilt.units) do
                local id=rebuilt.ids[i]
                assert(type(id)=="string" or finite(id),"Invalid Animon ID")
                assert(unit.order==nil or (type(unit.order)=="string" and #unit.order>=1 and #unit.order<=100 and not unit.order:find("[^1-4]")),"Invalid move sequence")
            end
            merged.raidProfiles[key]=rebuilt
        end
        local hasCoop=clean.coopRole~=nil or clean.coopPeerId~=nil or clean.coopPeerName~=nil or clean.coopMembers~=nil
        if hasCoop then
            local role=clean.coopRole
            assert(role=="Off" or role=="Host" or role=="Member","Invalid co-op role")
            local peerId=clean.coopPeerId
            if peerId==nil then peerId=0 end
            assert(type(peerId)=="number" and finite(peerId) and peerId>=0 and peerId%1==0,"Invalid partner ID")
            local peerName=clean.coopPeerName
            if peerName==nil then peerName="" end
            assert(type(peerName)=="string","Invalid partner name")
            local rawMembers
            if clean.coopMembers~=nil then
                assert(type(clean.coopMembers)=="table","Invalid Member list")
                local normalized,reason=trainers.normalizeCoopMembers(clean.coopMembers,userId)
                assert(normalized,reason)
                rawMembers=normalized
            end
            local function validTarget(id,name)
                return type(id)=="number" and finite(id) and id>0 and id%1==0 and id~=userId and trainers.coopUsernameValid(name)
            end
            local members,nextId,nextName={},0,""
            if role=="Host" then
                if rawMembers~=nil then
                    members=rawMembers
                    if members[1] then nextId,nextName=members[1].id,members[1].name end
                elseif peerId==0 and peerName=="" then
                    members={}
                else
                    assert(validTarget(peerId,peerName),"Invalid co-op partner")
                    members={{id=peerId,name=peerName}}
                    nextId,nextName=peerId,peerName
                end
            elseif role=="Member" then
                if peerId~=0 or peerName~="" then
                    assert(validTarget(peerId,peerName),"Invalid co-op partner")
                    members=rawMembers or {}
                    local combined={{id=peerId,name=peerName}}
                    for _,member in ipairs(members) do table.insert(combined,member) end
                    assert(trainers.normalizeCoopMembers(combined,userId),"Invalid co-op teammates")
                    nextId,nextName=peerId,peerName
                else
                    assert(not rawMembers or #rawMembers==0,"Member roster needs a Host")
                end
            end
            merged.coopRole,merged.coopMembers,merged.coopPeerId,merged.coopPeerName=role,members,nextId,nextName
        end
        assert(finite(merged.healSlot) and merged.healSlot>=1 and merged.healSlot<=5 and merged.healSlot%1==0,"Invalid healing slot")
        if clean.healSlots~=nil then
            assert(type(clean.healSlots)=="table" and #clean.healSlots>=1 and #clean.healSlots<=5,"Select at least one healing slot")
            local seen,n={},0
            for key,slot in pairs(clean.healSlots) do
                assert(finite(key) and key%1==0 and key>=1 and key<=#clean.healSlots
                    and finite(slot) and slot%1==0 and slot>=1 and slot<=5 and not seen[slot],"Invalid healing slots")
                seen[slot]=true
                n+=1
            end
            assert(n==#clean.healSlots,"Invalid healing slots")
        end
        merged.healSlots=trainers.normalizeHealSlots(clean.healSlots,merged.healSlot)
        merged.healSlot=merged.healSlots[1]
        if merged.pawnMode~=nil then
            assert(merged.pawnMode=="Remote" or merged.pawnMode=="Visit Pawn Shop","Invalid Pawn Shop mode")
            assert(finite(merged.pawnQuantity) and merged.pawnQuantity>=1 and merged.pawnQuantity<=99 and merged.pawnQuantity%1==0,"Invalid purchase quantity")
            assert(finite(merged.pawnReserve) and merged.pawnReserve>=0,"Invalid Berry reserve")
            for kind,stamp in pairs(merged.pawnDone) do assert((kind=="rare" or kind=="quick") and finite(stamp),"Invalid shop rotation") end
            for key,receipt in pairs(merged.pawnLedger) do
                assert(type(key)=="string" and type(receipt)=="table" and finite(receipt.endsAt) and finite(receipt.bought) and receipt.bought>=0 and receipt.bought%1==0 and type(receipt.pending)=="boolean","Invalid shop receipt")
            end
        end
        merged.wildModes=trainers.normalizeWildModes(merged.wildModes)
        -- Older exports have only the single-ball settings, not a priority list.
        if clean.catchCells==nil then merged.catchCells={} end
        if clean.shinyCells==nil then merged.shinyCells={} end
        merged.raidTargets=trainers.normalizeRaidTargets(merged.raidTargets)
        merged.paused=true
        return merged
    end)
    if not ok then return nil,tostring(result) end
    return result
end
function trainers.writeConfigImport(text,path,backup,io,fallback)
    local ok,previous=pcall(function() return io.exists(path) and io.read(path) or fallback end)
    if not ok then return false,"Cannot read existing config" end
    if previous then
        local saved=pcall(function() io.write(backup,previous);assert(io.read(backup)==previous) end)
        if not saved then return false,"Backup failed; config unchanged" end
    end
    local written=pcall(function() io.write(path,text);assert(io.read(path)==text) end)
    if not written then
        if previous then
            local restored=pcall(function() io.write(path,previous);assert(io.read(path)==previous) end)
            if not restored then return false,"Config write failed; restore from "..backup end
        end
        return false,"Config write failed; previous config preserved when available"
    end
    return true
end
function trainers.raidProfilesEqual(a,b)
    if type(a)~="table" or type(b)~="table" or type(a.ids)~="table" or type(b.ids)~="table"
        or type(a.units)~="table" or type(b.units)~="table" or #a.ids~=#b.ids or #a.units~=#b.units then return false end
    for i,id in ipairs(a.ids) do if tostring(id)~=tostring(b.ids[i]) then return false end end
    for i,unit in ipairs(a.units) do
        local other=b.units[i]
        if type(unit)~="table" or type(other)~="table" or unit.name~=other.name or unit.order~=other.order
            or type(unit.moves)~="table" or type(other.moves)~="table" or #unit.moves~=#other.moves then return false end
        for j,move in ipairs(unit.moves) do if move~=other.moves[j] then return false end end
    end
    return true
end
function trainers.persistRaidProfile(key,profile)
    local previous=opt.raidProfiles[key]
    opt.raidProfiles[key]=profile
    local ok,err=pcall(function()
        saveConfig()
        local saved=http:JSONDecode(readfile(file))
        assert(type(saved.raidProfiles)=="table" and trainers.raidProfilesEqual(profile,saved.raidProfiles[key]),"Raid profile read-back mismatch")
    end)
    if not ok then opt.raidProfiles[key]=previous; return false,tostring(err) end
    return true
end
function trainers.raidProfileText(key,profile)
    if type(profile)~="table" or type(profile.ids)~="table" or type(profile.units)~="table" or #profile.units==0 then return key.." • No party saved" end
    if #profile.ids~=#profile.units or #profile.ids>5 then return key.." • Invalid saved party; save again" end
    local lines={key.." • Saved party ("..#profile.ids.." slots)"}
    for i,unit in ipairs(profile.units) do
        if type(unit)~="table" or type(unit.moves)~="table" then return key.." • Invalid saved party; save again" end
        for _,move in ipairs(unit.moves) do if type(move)~="string" then return key.." • Invalid saved moves; save again" end end
        table.insert(lines,i..". "..tostring(unit.name).." • "..table.concat(unit.moves," / ").." → "..(unit.order or "Auto"))
    end
    return table.concat(lines,"\n")
end
function trainers.raidBossKey(name)
    local aliases={Igris="Blood Commander",Beru="Ant King"}
    name=aliases[name] or name
    for _,boss in ipairs(trainers.raidBosses) do
        if name==boss then return "Raid/"..boss end
    end
end
function trainers.raidLineupMatches(lobby,refs)
    if type(lobby)~="table" or type(lobby.lineup)~="table" or #lobby.lineup~=#refs then return false end
    for i,ref in ipairs(refs) do if lobby.lineup[i]~=ref then return false end end
    return true
end
function trainers.eventRaidDefinition(config,eventKey,flag)
    local entry=type(config)=="table" and type(config.EventRaids)=="table" and config.EventRaids[eventKey]
    if type(entry)~="table" or entry.standing~=true then return nil end
    for _,key in ipairs({"map","layout","bossSpot","walkTo"}) do
        if type(entry[key])~="string" or entry[key]=="" then return nil end
    end
    return {map=entry.map,layout=entry.layout,spot=entry.bossSpot,walk=entry.walkTo,flag=flag,standing=eventKey,season=entry.season}
end
function trainers.krampusDefinition(config) return trainers.eventRaidDefinition(config,"Krampus","huntKrampus") end
function trainers.krampusAvailability(definition,startedAt,respawnAt,now)
    if not definition or not definition.map then return "unknown" end
    if type(startedAt)=="number" then return "available" end
    if type(respawnAt)=="number" and respawnAt>now then return "unavailable" end
    -- Wait for the next replicated spawn token instead of treating missing data as absence.
    return "unknown"
end
function trainers.remoteRaidAvailability(packet)
    if type(packet)~="table" or packet.noticeOnly then return "unknown" end
    if packet.result=="win" or packet.result=="lost" or packet.result=="timeout" then return "unavailable" end
    if packet.active==false or (packet.active==true and packet.kind=="event") then return "unavailable" end
    return packet.active==true and "available" or "unknown"
end
function trainers.normalizeRaidTargets(value)
    local selected={}
    if type(value)~="table" then return selected end
    for _,boss in ipairs(trainers.raidBosses) do
        if table.find(value,boss) or value[boss]==true then table.insert(selected,boss) end
    end
    return selected
end
function trainers.pawnDue(done,now)
    for kind,period in pairs({rare=86400,quick=3600}) do
        if (tonumber(done[kind]) or 0)<(math.floor(now/period)+1)*period then return true end
    end
    return false
end
function trainers.pawnPlan(state,options,definitions,inventory,money,now)
    local plan={}
    local seen={}
    if type(state)~="table" or type(inventory)~="table" then return plan end
    local budget=math.max(0,(tonumber(money) or 0)-(tonumber(options.pawnReserve) or 0))
    local quantity=math.clamp(math.floor(tonumber(options.pawnQuantity) or 1),1,99)
    local owned=table.clone(inventory)
    for _,kind in ipairs({"rare","quick"}) do
        local section=state[kind]
        local endsAt=type(section)=="table" and tonumber(section.endsAt)
        if endsAt and endsAt>now and (tonumber(options.pawnDone[kind]) or 0)<endsAt then
            for i,item in ipairs(type(section.items)=="table" and section.items or {}) do
                if i>64 then break end
                local id=type(item)=="table" and item.id
                local definition=type(id)=="string" and definitions[id]
                local price=type(item)=="table" and tonumber(item.price)
                local left=type(item)=="table" and tonumber(item.left)
                if definition and table.find(options.pawnItems,id) and table.find(options.pawnRarities,definition.rarity)
                    and price and price>0 and left and left>0 then
                    local key=kind..":"..math.floor(endsAt)..":"..id
                    local receipt=options.pawnLedger[key]
                    if not seen[key] and not (receipt and receipt.pending) then
                        local remaining=math.max(0,math.floor(quantity-(receipt and tonumber(receipt.bought) or 0)))
                        local count=math.min(remaining,math.floor(left),math.floor(budget/price),99-(tonumber(owned[id]) or 0))
                        if count>0 then
                            seen[key]=true
                            table.insert(plan,{kind=kind,id=id,quantity=count,price=price,key=key,endsAt=endsAt})
                            budget=budget-count*price
                            owned[id]=(tonumber(owned[id]) or 0)+count
                        end
                    end
                end
            end
        end
    end
    return plan
end
function trainers.raidBossAllowed(selected,key)
    if type(key)~="string" then return false end
    local boss=key:match("^Raid/(.+)$")
    if not boss then return false end
    if selected==nil then return true end
    return type(selected)=="table" and table.find(selected,boss)~=nil
end
function trainers.raidPacketFighting(packet,userId)
    if type(packet)~="table" or packet.finished~=true or packet.battling~=true or type(packet.members)~="table" then return false end
    for _,member in ipairs(packet.members) do
        if type(member)=="table" and tonumber(member.userId)==userId then return member.fighting==true end
    end
    return false
end
local loaded,loadError=pcall(loadConfig)
if not loaded then warn("[Aqua] "..tostring(loadError)) end
opt.healSlots=trainers.normalizeHealSlots(opt.healSlots,opt.healSlot)
opt.healSlot=opt.healSlots[1]
opt.wildModes=trainers.normalizeWildModes(opt.wildModes)
opt.raidTargets=trainers.normalizeRaidTargets(opt.raidTargets)
local coopClean=trainers.coopSanitizeConfig(opt,player.UserId)
opt.coopRole,opt.coopPeerId,opt.coopPeerName,opt.coopMembers=coopClean.coopRole,coopClean.coopPeerId,coopClean.coopPeerName,coopClean.coopMembers
local status,prevStatus="Ready",""
trainers.statusBoard={fields={},times={}}
function trainers.statusChannel(key,initial)
    local board=trainers.statusBoard
    if initial~=nil then board.fields[key]=initial end
    return {SetDesc=function(_,message)
        if board.fields[key]~=message then board.fields[key]=message;board.times[key]=os.clock() end
    end}
end
function trainers.formatStatusBoard(snapshot)
    local lines={"Now: "..(snapshot.paused and "Paused • F8 to resume" or snapshot.activity),"Location: "..snapshot.location}
    table.insert(lines,"Co-op: "..snapshot.coop)
    table.insert(lines,"Hunt note: "..snapshot.hunt)
    if snapshot.heal then table.insert(lines,"Heal: "..snapshot.heal) end
    if snapshot.shop then table.insert(lines,"Shop note: "..snapshot.shop) end
    if snapshot.presents then table.insert(lines,"Gifts: "..snapshot.presents) end
    local events={}
    for _,entry in ipairs(snapshot.events) do table.insert(events,entry) end
    return table.concat(lines,"\n"),table.concat(events,"\n")
end
local conns={}
local function connect(event,cb) table.insert(conns,event:Connect(cb)) end
local function say(s) status=s end
local menuFrame
local panelShown=true
local function ready()
    return active and not paused and not UIS:GetFocusedTextBox() and not Gui.MenuIsOpen
end
local supported,virtual=pcall(function() return UIS:CreateVirtualInput() end)
local busyUntil=0
trainers.logTimes={}
function trainers.debug(group,key,msg,failed)
    local now=os.clock()
    local tag=group..key
    if now-(trainers.logTimes[tag] or -100)<3 then return end
    trainers.logTimes[tag]=now
    local line="[Aqua]["..group.."] "..msg
    if failed then warn(line) else print(line) end
end
function trainers.signalClick(btn,guard,battleAction,alternate)
    if type(getconnections)~="function" or not usable(btn) then return false end
    local fired,seen=false,{}
    local signals=alternate and {btn.MouseButton1Click,btn.Activated} or {btn.Activated,btn.MouseButton1Click}
    for _,signal in ipairs(signals) do
        local ok,list=pcall(getconnections,signal)
        if ok and type(list)=="table" then
            for _,c in ipairs(list) do
                local readable,fn=pcall(function() return c.Function end)
                if readable and type(fn)=="function" and not seen[fn] then
                    seen[fn]=true
                    if guard and not guard() then return fired end
                    local good,err=pcall(fn)
                    if good then fired=true end
                    if not good then trainers.debug("Input","click",btn.Name.." handler error: "..tostring(err),true) end
                end
            end
            if battleAction and fired then return true end
        end
    end
    return fired
end
trainers.blockedPoints={}
function trainers.pointBlocked(pos)
    local now=os.clock()
    for key,untilTime in pairs(trainers.blockedPoints) do
        if untilTime<=now then trainers.blockedPoints[key]=nil end
    end
    return trainers.blockedPoints[math.floor(pos.X/8)..","..math.floor(pos.Y/8)]~=nil
end
function trainers.press(pos,hold,label,defer)
    if trainers.pressing or os.clock()<(trainers.releaseUntil or 0) or not ready() or not supported or not virtual then return false end
    local button=Enum.UserInputType.MouseButton1
    if UIS:IsMouseButtonPressed(button) then
        trainers.debug("Input","held","Waiting for mouse release • "..label,true)
        return false
    end
    trainers.pressing=true
    local function send(down)
        local ok,err=pcall(function() virtual:SendMouseButton(pos,button,down,0) end)
        if not ok then
            trainers.debug("Input",label..tostring(down),label.." • "..(down and "press" or "release").." • "..tostring(err),true)
        end
        return ok,tostring(err)
    end
    local pressed,err=send(true)
    if not pressed then
        if err:find("CoreGUI",1,true) then
            trainers.blockedPoints[math.floor(pos.X/8)..","..math.floor(pos.Y/8)]=os.clock()+8
        elseif err:find("duplicate button state",1,true) and not UIS:IsMouseButtonPressed(button) then
            -- Only reconcile the virtual device after it reports a duplicate down.
            send(false)
        end
        trainers.releaseUntil=os.clock()+.3
        trainers.pressing=false
        return false
    end
    local released=false
    local function release()
        released=send(false)
        if not released and UIS:IsMouseButtonPressed(button) then
            task.wait(.08)
            if UIS:IsMouseButtonPressed(button) then released=send(false) end
        end
        trainers.releaseUntil=os.clock()+(defer and 0 or .09)
        trainers.pressing=false
    end
    if defer then task.defer(release); return true end
    task.delay(hold,release)
    repeat task.wait() until not trainers.pressing
    return released
end
local function clickable(btn,x,y)
    x,y=x or .5,y or .5
    if not usable(btn) or not world.CurrentCamera then return nil end
    local center=btn.AbsolutePosition+Vector2.new(btn.AbsoluteSize.X*x,btn.AbsoluteSize.Y*y)
    if panelShown and menuFrame and menuFrame:IsA("GuiObject") and menuFrame.Visible then
        local delta=center-menuFrame.AbsolutePosition
        local size=menuFrame.AbsoluteSize
        if delta.X>=0 and delta.Y>=0 and delta.X<size.X and delta.Y<size.Y then return nil end
    end
    local top=pg:GetGuiObjectsAtPosition(math.floor(center.X),math.floor(center.Y))
    local found=false
    for _,v in ipairs(top) do
        if v==btn or v:IsDescendantOf(btn) then found=true; break end
        if v:IsA("GuiButton") or (v.Active and not btn:IsDescendantOf(v)) then return nil end
    end
    if not found then return nil end
    -- AbsolutePosition uses the Core UI origin even on DeviceSafeInsets screens.
    center=center+Gui:GetGuiInset()
    local size=world.CurrentCamera.ViewportSize
    if center.X<0 or center.Y<0 or center.X>=size.X or center.Y>=size.Y then return nil end
    if trainers.pointBlocked(center) then return nil end
    return center
end
local clickPoints={{.5,.5}}
local wideClickPoints={{.5,.5},{.25,.5},{.75,.5},{.12,.5},{.88,.5},{.5,.25},{.5,.75},{.25,.75},{.75,.75},{.35,.35},{.65,.35}}
local function click(btn,guard,battleAction,pp)
    if not btn or not ready() or os.clock()<busyUntil then return false end
    if not usable(btn) then return false end
    local wide=btn.Name:match("^Move%d$") or btn.Name=="Fight" or btn.Name=="Hit" or btn.Name=="Swap" or btn.Name=="YesButton" or btn.Name=="NoButton" or btn.Name=="PlayButton" or btn.Name=="PlayHit" or btn.Name=="Exit" or btn.Name:lower():find("continue") or btn.Name=="MenuClickCatcher"
    local attempt=1
    if pp and UIS.TouchEnabled then
        if guard and not guard() then return false end
        local prev=trainers.pendingMove
        local now=os.clock()
        if prev and prev.btn==btn and prev.pp==pp and prev.id==btn:GetAttribute("MoveId") and now-prev.at<6 then
            if now-prev.at<1 then return false end
            attempt=prev.attempt%4+1
        end
        trainers.pendingMove={btn=btn,id=btn:GetAttribute("MoveId"),pp=pp,at=now,attempt=attempt}
        if attempt>1 then say("Move not confirmed • retry "..attempt.." • "..btn.Name) end
        if attempt==3 and type(firesignal)=="function" then
            if pcall(firesignal,btn.MouseButton1Click) then busyUntil=now+.3;return true end
        end
    end
    if attempt==2 then
        local point=clickable(btn)
        if point and (not guard or guard()) then
            local pressed=pcall(function()
                game:GetService("VirtualInputManager"):SendTouchEvent(38,0,point.X,point.Y)
            end)
            if pressed then
                task.wait(.06)
                local released=pcall(function()
                    game:GetService("VirtualInputManager"):SendTouchEvent(38,2,point.X,point.Y)
                end)
                if released then busyUntil=os.clock()+.3;return true end
            end
        end
    end
    local function fallback()
        local ok,handled=pcall(trainers.signalClick,btn,guard,battleAction,attempt==2)
        if ok and handled then
            busyUntil=os.clock()+((opt.fastBattle and inBattle()) and .22 or .9)
            return true
        end
        return false
    end
    local touch=battleAction and UIS.TouchEnabled
    if touch and (attempt~=4 or not supported or not virtual) and fallback() then return true end
    if not supported or not virtual then
        if not touch and fallback() then return true end
        say("Virtual input unavailable"); return false
    end
    for _,fraction in ipairs(wide and wideClickPoints or clickPoints) do
        local pos=clickable(btn,fraction[1],fraction[2])
        if pos then
            busyUntil=os.clock()+((opt.fastBattle and inBattle()) and .22 or .9)
            if guard and not guard() then return false end
            if trainers.press(pos,.06,btn.Name) then return true end
            busyUntil=os.clock()+.1
        end
    end
    busyUntil=os.clock()+((opt.fastBattle and inBattle()) and .12 or .32)
    if not touch and fallback() then return true end
    return false
end
local templates=at(game:GetService("ReplicatedStorage"),"Assets","Animons","AnimonBattleModels")
local function signature(model)
    local visual=at(model,"Visual")
    if not visual then return nil end
    local parts={}
    for _,v in ipairs(visual:GetDescendants()) do
        if v:IsA("BasePart") then
            local surf=v:FindFirstChildOfClass("SurfaceAppearance")
            table.insert(parts,v.Color:ToHex().."|"..(v:IsA("MeshPart") and (v.MeshId.."|"..v.TextureID) or "").."|"..(surf and surf.ColorMap or ""))
        elseif v:IsA("Decal") then table.insert(parts,v.Texture.."|"..v.Color3:ToHex())
        elseif v:IsA("SpecialMesh") then table.insert(parts,v.MeshId.."|"..v.TextureId)
        end
    end
    if #parts<1 then return nil end
    table.sort(parts)
    return table.concat(parts,",")
end
local refs={}
-- Battle PFP uses AnimonPortraits even when the shiny 3D model is missing.
local function portraitRarity(name,panel)
    if not panel or not visible(panel) or player:GetAttribute("BattleKind")~="wild" then return "unknown" end
    local face=at(panel,"PFP")
    if not face or not visible(face) or not (face:IsA("ImageLabel") or face:IsA("ImageButton")) then return "unknown" end
    local actual=face.Image
    if not actual:match("^rbxassetid://[1-9]%d*$") then return "unknown" end
    local ok,normal,rare=pcall(function()
        local portraits=require(game:GetService("ReplicatedStorage").Data.AnimonPortraits)
        return portraits.get(name,false),portraits.get(name,true)
    end)
    if not ok or type(normal)~="string" or type(rare)~="string" or not normal:match("^rbxassetid://[1-9]%d*$")
        or not rare:match("^rbxassetid://[1-9]%d*$") then return "unknown" end
    return classify(false,actual,normal,rare)
end
local function identify(model,panel)
    if not model then return "unknown" end
    local name=model.Name
    if string.find(string.lower(name),"shiny",1,true) or model:GetAttribute("Shiny")==true or model:GetAttribute("IsShiny")==true then return "shiny" end
    if panel then
        if panel:GetAttribute("Shiny")==true then return "shiny" end
        for _,v in ipairs(panel:GetDescendants()) do
            if v:IsA("GuiObject") and v.Name:lower():find("shiny",1,true) and visible(v) then return "shiny" end
        end
    end
    if not refs[name] and templates then
        local normal=templates:FindFirstChild(name,true)
        local rare=normal and at(normal.Parent,name.."(Shiny)")
        if normal and rare then refs[name]={normal=signature(normal),rare=signature(rare)} end
    end
    local pair=refs[name] or {}
    local portrait=portraitRarity(name,panel)
    if portrait=="shiny" or model:GetAttribute("_ShinyAuraOn")==true then return "shiny" end
    local visual=classify(false,signature(model),pair.normal,pair.rare)
    if visual~="unknown" then return visual end
    return portrait
end
local function picks()
    return opt.targets[opt.zone] or {}
end
local function selected(m)
    if not m then return false end
    if opt.huntClown and player:GetAttribute("CurrentMap")=="Map3(BigTop)"
        and tostring(player:GetAttribute("BattleKind")):lower()=="wild"
        and m:GetAttribute("ScoutSpecies")==209 then return true end
    if opt.huntExecution and opt.catchExecution and player:GetAttribute("CurrentMap")=="Map4(MarineOutpost)"
        and m:GetAttribute("ScoutSpecies")==266 then return true end
    local name=m.Name:gsub("%s*%(Shiny%)$","")
    local id=tonumber(m:GetAttribute("ScoutSpecies"))
    name=(trainers.shinyNamesById and trainers.shinyNamesById[id])
        or (trainers.catchNameAliases and trainers.catchNameAliases[name]) or name
    return table.find(picks(),name)~=nil
end
function trainers.shinySpeciesName(enemy)
    if not enemy then return nil end
    local id=tonumber(enemy:GetAttribute("ScoutSpecies"))
    local name=enemy.Name:gsub("%s*%(Shiny%)$","")
    return (trainers.shinyNamesById and trainers.shinyNamesById[id])
        or (trainers.catchNameAliases and trainers.catchNameAliases[name]) or name
end
function trainers.shinyCatchAllowed(enemy)
    if not opt.shinyFilter then return true end
    local name=trainers.shinySpeciesName(enemy)
    return name~=nil and table.find(opt.shinySpecies or {},name)~=nil
end
function trainers.shinyAreaSpecies(catalog,names,area)
    if area=="All Areas" then return table.clone(names) end
    if area=="Roaming" then return table.clone(catalog.roaming or {}) end
    local entry=catalog.areas[area]
    if entry then return table.clone(entry.regular or entry.species) end
    if area~="Other / Special" then return {} end
    local wild,result={},{}
    for _,region in pairs(catalog.areas) do
        for _,name in ipairs(region.species) do wild[name]=true end
    end
    for _,name in ipairs(names) do if not wild[name] then table.insert(result,name) end end
    return result
end
function trainers.visibleShinySelections(saved,visible)
    local selected,result={},{}
    for _,name in ipairs(saved or {}) do selected[name]=true end
    for _,name in ipairs(visible) do if selected[name] then table.insert(result,name) end end
    return result
end
function trainers.mergeShinySelections(saved,visible,value)
    local allowed,seen,result={},{},{}
    for _,name in ipairs(visible) do allowed[name]=true end
    for _,name in ipairs(saved or {}) do
        if not allowed[name] and not seen[name] then seen[name]=true;table.insert(result,name) end
    end
    for key,item in pairs(value) do
        local name=item==true and key or item
        if allowed[name] and not seen[name] then seen[name]=true;table.insert(result,name) end
    end
    table.sort(result)
    return result
end
function trainers.shinyCatchAction(action,rarity,enemy)
    if rarity=="shiny" and not trainers.shinyCatchAllowed(enemy) then return "protect" end
    return action
end
local function hordeModels()
    local ok,fx=pcall(function()
        return require(at(game:GetService("ReplicatedStorage"),"Modules","BattleGuiModules","HordeFx"))
    end)
    if not ok or type(fx)~="table" or type(fx.member)~="function" then return nil end
    local models={}
    for slot=1,12 do
        local ok2,mon,model=pcall(fx.member,slot)
        if not ok2 then return nil end
        if mon==nil and model==nil then break end
        if model then table.insert(models,model) end
    end
    return models
end
local function selectedInGroup()
    local models=hordeModels()
    if not models then return false end
    for _,m in ipairs(models) do
        if not m:GetAttribute("BattleFainted") and selected(m) then return true end
    end
    return false
end
local function groupRarity(panel)
    local models=hordeModels()
    if not models then return "unknown" end
    local count,unknown=0,false
    for _,m in ipairs(models) do
        if not m:GetAttribute("BattleFainted") then
            local r=identify(m,panel)
            if r=="shiny" then return "shiny" end
            if r~="normal" or m:GetAttribute("BattleEnding") then unknown=true end
            count=count+1
        end
    end
    if count>=2 and not unknown then return "normal" end
    return "unknown"
end
function trainers.wildTargeted(kind,snapshot)
    if kind=="wild" then
        return snapshot~=nil and snapshot.model~=nil and selected(snapshot.model) or false
    elseif kind=="horde" then
        return selectedInGroup()
    end
    return false
end
local function opponent()
    local found
    for _,m in ipairs(world:GetChildren()) do
        if m:IsA("Model") and m:GetAttribute("BattleOwner")==player.UserId and m:GetAttribute("ScoutSpecies")~=nil and at(m,"Visual") then
            if found then return nil end
            found=m
        end
    end
    return found
end

local target,verified,seenAt,lastBattle=nil,nil,0,nil
local pendingThrow
local soften={state=nil}
local chosenCell,chosenEnemy
local openedCatch,chosenSwap,swapAt=nil,nil,0
local function resetBattle()
    pendingThrow=nil
    chosenCell,chosenEnemy=nil,nil
    target,verified,openedCatch,chosenSwap,lastBattle=nil,nil,nil,nil,nil
end
local throwHistory=setmetatable({}, {__mode="k"})
local watchCatch
local watched=setmetatable({}, {__mode="k"})
local function currentTarget()
    local enemy=opponent()
    if enemy and watchCatch then watchCatch(enemy) end
    local stamp=player:GetAttribute("BattleActivityAt")
    if target~=enemy or stamp~=lastBattle then
        resetBattle()
        target,lastBattle,seenAt=enemy,stamp,os.clock()
    end
    return enemy
end
local function cellAt(index)
    local list=at(mainUI("AniCellSelect_Ui"),"Inventory","MiddleOption","Slots")
    if not visible(list) then return nil end
    local slots={}
    for _,x in ipairs(list:GetChildren()) do
        if x.Name=="Slot" and usable(x) and at(x,"Count") and (tonumber(x.Count.Text:match("%d+")) or 0)>0 then table.insert(slots,x) end
    end
    table.sort(slots,function(a,b)
        local u,v=a.AbsolutePosition,b.AbsolutePosition
        if math.abs(u.Y-v.Y)>3 then return u.Y<v.Y end
        return u.X<v.X
    end)
    return slots[index]
end
function trainers.catchBall(isShiny)
    local state=trainers.ballInventory
    if not state then state={};trainers.ballInventory=state end
    local now=os.clock()
    if state.counts and now-state.at<=2 then
        return trainers.selectCatchCell(isShiny and opt.shinyCells or opt.catchCells,state.counts)
    end
    if state.pending then
        return nil,now-state.pending>10 and "Ball inventory timeout • catch paused" or "Checking ball inventory"
    end
    if now<(state.retryAt or 0) then return nil,"Ball inventory unavailable • retrying" end
    local remote=at(game:GetService("ReplicatedStorage"),"Remotes","MenuRemotes","Menu_GetInventory")
    if not remote or not remote:IsA("RemoteFunction") then return nil,"Ball inventory unavailable • catch paused" end
    state.pending=now
    task.spawn(function()
        local ok,items=pcall(function() return remote:InvokeServer() end)
        if not active or trainers.ballInventory~=state then return end
        state.pending=nil
        state.counts=nil
        state.retryAt=os.clock()+2
        if not ok or type(items)~="table" then return end
        local counts=trainers.cellInventoryCounts(items,trainers.cellLabels)
        if counts then state.counts,state.at=counts,os.clock() end
    end)
    return nil,"Checking ball inventory"
end
local digitOffsets={["6,6"]="0",["133,6"]="1",["207,6"]="2",["338,6"]="3",["455,6"]="4",["590,6"]="5",["6,145"]="6",["122,145"]="7",["261,145"]="8",["379,145"]="9"}
local function movePP(v)
    local pp=at(v,"PPLabel")
    if pp then
        if pp:IsA("TextLabel") or pp:IsA("TextButton") then
            local n=tonumber(pp.Text:match("(%d+)%s*/"))
            if n then return n end
        else
            -- MovePP can still hold the maximum after the final use.
            local slash,nums=nil,{}
            for _,icon in ipairs(pp:GetDescendants()) do
                if icon:IsA("ImageLabel") and icon.Visible then
                    local x=icon.AbsolutePosition.X
                    if icon.Image=="rbxassetid://87940997287621" then
                        slash=x
                    elseif icon.Image=="rbxassetid://125556263208319" then
                        local offset=icon.ImageRectOffset
                        local d=digitOffsets[offset.X..","..offset.Y]
                        if d then table.insert(nums,{x=x,d=d}) end
                    end
                end
            end
            if slash then
                table.sort(nums,function(a,b) return a.x<b.x end)
                local value=""
                for i,g in ipairs(nums) do
                    if g.x>=slash then break end
                    if i>1 and nums[i-1].x==g.x then return nil end
                    value=value..g.d
                end
                return tonumber(value)
            end
        end
    end
    return tonumber(v:GetAttribute("MovePP"))
end
local recovery={home=nil,last=nil,pending=false,locked=false,swap=false,waitUntil=0}
function recovery.slots()
    return trainers.normalizeHealSlots(opt.healSlots,opt.healSlot)
end
function recovery.slotKey()
    return table.concat(recovery.slots(),",")
end
function recovery.selectSlots(slots)
    opt.healSlots=trainers.normalizeHealSlots(slots,opt.healSlot)
    opt.healSlot=opt.healSlots[1]
    recovery.checkAt,recovery.checking,recovery.checkedSlots=nil,nil,nil
    recovery.battleCheck,recovery.battleSlots,recovery.battleCheckAt=nil,nil,nil
    recovery.checkFailed=nil
    if not recovery.running and not recovery.locked and not recovery.visit and not recovery.retry then
        recovery.pending,recovery.swap=false,false
    end
end
function recovery.enabled()
    return opt.autoHeal and (opt.battle or trainers.on or opt.farm)
end
function recovery.power(value,id)
    local power=tonumber(value)
    if power or not id then return power end
    local ok,def=pcall(function()
        return require(game:GetService("ReplicatedStorage").Data.AnimonData).Moves[id]
    end)
    if ok and def then return tonumber(def.power) end
end
function recovery.empty(moves)
    local attacks=0
    for i=1,4 do
        local v=at(moves,"Move"..i)
        if v and v:GetAttribute("MoveId") then
            local power=recovery.power(v:GetAttribute("MovePower"),v:GetAttribute("MoveId"))
            if not power then return false end
            if power>0 then
                if movePP(v)~=0 then return false end
                attacks=attacks+1
            end
        end
    end
    return attacks>0
end
function recovery.requestSwap(macroFrom)
    if recovery.pp then
        if macroFrom then recovery.pp.macroFrom=macroFrom end
        return
    end
    if macroFrom then chosenSwap=nil end
    local request={untilTime=os.clock()+15,macroFrom=macroFrom}
    recovery.pp=request
    task.spawn(function()
        local ok,party=pcall(function()
            local remote=at(game:GetService("ReplicatedStorage"),"Remotes","AniCenterRemotes","AniCenter_GetParty")
            return remote:InvokeServer()
        end)
        if ok and type(party)=="table" then request.party=party end
    end)
end
function recovery.available(card)
    local index=card:GetAttribute("SwapIndex")
    if (index and recovery.spent and recovery.spent[index]) then return false end
    local session=trainers.hunt.session
    if session and session.steps and session.steps[index] and session.steps[index].done then return false end
    local unit=recovery.pp and recovery.pp.party and recovery.pp.party[index]
    if not unit or unit.name~=card:GetAttribute("Species") or not unit.moves then return true end
    local known=false
    for _,move in ipairs(unit.moves) do
        local power=recovery.power(move.power,move.id)
        if not power and tonumber(move.pp)~=0 then return true end
        if power and power>0 then
            known=true
            if tonumber(move.pp)~=0 then return true end
        end
    end
    return not known
end
function recovery.needs(party,slot)
    local unit=party and party[slot]
    if type(unit)~="table" or tonumber(unit.hp)==nil then return nil end
    if tonumber(unit.hp)<=0 then return true end
    local attacks,unknown=0,false
    for _,move in ipairs(unit.moves or {}) do
        local power=recovery.power(move.power,move.id)
        if not power and tonumber(move.pp)~=0 then return false end
        if not power and tonumber(move.pp)==0 then unknown=true end
        if power and power>0 then
            if tonumber(move.pp)~=0 then return false end
            attacks=attacks+1
        end
    end
    if attacks==0 and unknown then return nil end
    return attacks>0
end
function recovery.selectedNeeds(party,slots)
    local unknown=false
    for _,slot in ipairs(slots) do
        local need=recovery.needs(party,slot)
        if need then return true,slot end
        if need==nil then unknown=true end
    end
    if unknown then return nil end
    return false
end
function recovery.nursePromptAllowed(text)
    local s=tostring(text or ""):lower()
    if s:find("buy",1,true) or s:find("purchase",1,true) or s:find("berry",1,true) or s:find("jewel",1,true) then return false end
    return (s:find("heal",1,true) or s:find("recover",1,true) or s:find("restore",1,true))~=nil
        and (s:find("animon",1,true) or s:find("party",1,true) or s:find("team",1,true))~=nil
end
function recovery.nurseStep(bubble,directVisit)
    local r=rig()
    local nurse=at(world,"SharedRooms","Room(AniCenter)","Nurse","HumanoidRootPart")
    if not recovery.running or not r or not nurse or paused or inBattle() or player:GetAttribute("InRaid") then return false end
    local distance=(r.Position-nurse.Position).Magnitude
    if player:GetAttribute("InIndoorArea")~=true then
        -- A direct visit can open the nurse dialogue without entering an indoor region.
        if not directVisit or distance>6 or trainers.currentRoomName() then return false end
    elseif distance>10 then return false end
    local box=at(mainUI("ConfirmBox_Ui"),"Box")
    local question=box and box:FindFirstChild("Question",true)
    if visible(box) then
        if visible(question) and recovery.nursePromptAllowed(question.Text) then
            local line=question.Text
            return click(at(box,"YesButton"),function()
                return recovery.running and visible(question) and question.Text==line and recovery.nursePromptAllowed(line)
            end)
        end
        return false
    end
    if not visible(bubble) then return false end
    local event=at(game:GetService("ReplicatedStorage"),"Dialogue_ForceClose")
    if event and event:IsA("BindableEvent") then
        local ok=pcall(function() event:Fire() end)
        if ok then return true end
    end
    return trainers.continueText(bubble)
end
function recovery.readParty()
    local now=os.clock()
    local request=recovery.partyRequest
    if request and now-request.started>12 then recovery.partyRequest=nil;request=nil end
    if not request then
        local remote=at(game:GetService("ReplicatedStorage"),"Remotes","AniCenterRemotes","AniCenter_GetParty")
        if not remote then return nil end
        request={started=now}
        recovery.partyRequest=request
        task.spawn(function()
            local ok,data=pcall(function() return remote:InvokeServer() end)
            if recovery.partyRequest~=request then return end
            request.done=true
            if ok and type(data)=="table" then request.party=data end
        end)
    end
    local deadline=now+4
    while active and not request.done and os.clock()<deadline do task.wait(.1) end
    if request.done then
        if recovery.partyRequest==request then recovery.partyRequest=nil end
        return request.party
    end
    trainers.debug("Heal","party-timeout","Party response timed out; heal visit remains retryable",true)
    return nil
end

function recovery.checkParty(slots)
    local party=recovery.readParty()
    if party then return recovery.selectedNeeds(party,slots or recovery.slots()) end
end
function recovery.full(party)
    if type(party)~="table" or #party<1 or #party>5 then return false end
    for _,unit in ipairs(party) do
        if type(unit)~="table" then return false end
        local hp,maxHp=tonumber(unit.hp),tonumber(unit.maxHp)
        if not hp or not maxHp or maxHp<=0 or hp~=maxHp or type(unit.moves)~="table" or #unit.moves<1 then return false end
        for _,move in ipairs(unit.moves) do
            if type(move)~="table" then return false end
            local pp,maxPp=tonumber(move.pp),tonumber(move.maxPp)
            if not pp or not maxPp or maxPp<0 or pp~=maxPp then return false end
        end
    end
    return true
end
function recovery.confirmed(huntCheck)
    local party=recovery.readParty()
    return party~=nil and recovery.full(party) and (not huntCheck or huntCheck()==true)
end
function recovery.preflight()
    if not recovery.enabled() or inBattle() or player:GetAttribute("InRaid") then return false end
    if recovery.pending then return false end
    local now=os.clock()
    local slots=recovery.slots()
    local key=table.concat(slots,",")
    if recovery.checking then
        if recovery.checkedSlots~=key then recovery.checking=nil
        elseif now-recovery.checking<10 then return true
        else
            recovery.checking=nil
            recovery.checkAt=now+3
            recovery.checkFailed=true
        end
    end
    if now<(recovery.checkAt or 0) and recovery.checkedSlots==key then return recovery.pending or recovery.checkFailed end
    recovery.checkedSlots=key
    recovery.checking=now
    local request={}
    recovery.checkRequest=request
    task.spawn(function()
        local need,slot=recovery.checkParty(slots)
        if recovery.checking~=now or recovery.checkRequest~=request then return end
        recovery.checking=nil
        if not active or inBattle() or not recovery.enabled() or key~=recovery.slotKey() then return end
        recovery.checkFailed=need==nil
        recovery.checkAt=os.clock()+(need==nil and 4 or 30)
        if need then
            recovery.pending=true
            recovery.waitUntil=os.clock()+.5
            trainers.debug("Heal","pending","Slot "..slot.." needs HP or attack PP")
        elseif need==nil then
            trainers.debug("Heal","unknown","Cannot read selected slots "..key.." • retrying",true)
        end
    end)
    return true
end
function recovery.activeSlot(panel)
    local label=at(panel,"NameLabel")
    if not label then return nil end
    local match
    for slot=1,5 do
        local card=at(mainUI("PartyV2_Ui"),"Main","Overview","Card"..slot)
        local species=card and card:GetAttribute("Species")
        if type(species)=="string" and species~="" and label.Text:lower():find(species:lower(),1,true) then
            -- Duplicate species cannot identify a party slot from its name.
            -- Use the periodic native party snapshot instead of guessing.
            if match then return nil end
            match=slot
        end
    end
    return match
end
function recovery.watch()
    if not recovery.enabled() then
        recovery.pending,recovery.locked,recovery.swap=false,false,false
        recovery.checkAt,recovery.checking,recovery.home=nil,nil,nil
        return
    end
    if not inBattle() then recovery.swap=false; recovery.battleCheck=nil; return end
    recovery.checkAt,recovery.checking=nil,nil
    local slots=recovery.slots()
    local key=table.concat(slots,",")
    if not player:GetAttribute("InRaid") and (not recovery.battleCheck or recovery.battleSlots~=key or os.clock()>=(recovery.battleCheckAt or 0)) then
        local id={}
        recovery.battleCheck=id
        recovery.battleSlots=key
        recovery.battleCheckAt=os.clock()+5
        task.spawn(function()
            local need=recovery.checkParty(slots)
            if need and active and recovery.battleCheck==id and recovery.enabled() and key==recovery.slotKey()
                and not player:GetAttribute("InRaid") then
                recovery.pending=true
                recovery.waitUntil=os.clock()+2
            end
        end)
    end
    if player:GetAttribute("InRaid") then return end
    local b=battleUI()
    local panel=at(b,"PlayerPanel")
    local view=at(pg,"Battle","SwapBattle","Main","Overview")
    local hp=at(panel,"HPNumbers")
    local function request()
        recovery.pending=true
        recovery.waitUntil=os.clock()+2
    end
    if visible(view) then
        for i=1,5 do
            local c=at(view,"Card"..i)
            if visible(c) and c:GetAttribute("Fainted")==true and table.find(slots,c:GetAttribute("SwapIndex")) then request() end
        end
    end
    if not visible(panel) then return end
    local activeSlot=recovery.activeSlot(panel)
    if not activeSlot or not table.find(slots,activeSlot) then recovery.swap=false; return end
    if hp and hp.Text:match("^%s*0%s*/") then request(); return end
    local moves=at(b,"MovePanel")
    if not visible(moves) then return end
    local attacks=0
    for i=1,4 do
        local v=at(moves,"Move"..i)
        if visible(v) and v:GetAttribute("MoveId") then
            local power=recovery.power(v:GetAttribute("MovePower"),v:GetAttribute("MoveId"))
            if not power then return end
            if power>0 then
                local n=movePP(v)
                if n~=0 then return end
                attacks=attacks+1
            end
        end
    end
    if attacks>0 then request(); recovery.swap=true end
end
function soften.hp(panel)
    local label=at(panel,"HPNumbers")
    if not label then return nil end
    if label:GetAttribute("Animating") then return -1 end
    local hp,max=tonumber(label:GetAttribute("TargetHP")),tonumber(label:GetAttribute("MaxHP"))
    if not hp or not max then
        local a,b=label.Text:match("(%d+)%s*/%s*(%d+)")
        hp,max=tonumber(a),tonumber(b)
    end
    if hp and max and max>0 and hp<=max then return hp,max end
    return nil
end
function soften.cost(m,hp,goal,lo,hi)
    if not m or not lo or not hi or lo<1 or hi<lo or hi>=hp then return end
    if m.category~="Physical" and m.category~="Special" then return end
    local desc=(m.description or ""):lower()
    if m.multiHit or m.hits or m.fixedDamage or m.recoil or m.charge or m.trap then return end
    for _,word in ipairs({"times","twice","multiple","multi-hit","hits the target two","burn","poison","bleed","confus","trap","recoil","next turn","each turn","every turn","consecutive","in a row","more damage","power doubles","variable","faints","counter","recharge","switches out"}) do
        if desc:find(word,1,true) then return end
    end
    return math.abs(hp-lo-goal)+math.max(0,goal-(hp-hi))*.25
end
function soften.swap(view)
    local s=soften.state
    if not s or not s.request then return false end
    local e=s.enemy
    local hp=at(battleUI(),"PlayerPanel","HPNumbers")
    if not opt.weaken or not inBattle() or opponent()~=e or not (selected(e) or (trainers.raidDrop and trainers.raidDrop.watched==e)) or (hp and hp.Text:match("^%s*0%s*/")) then
        s.request=nil
        return false
    end
    local now=os.clock()
    if now<s.wait then return true end
    if s.submitted and now<s.deadline then return true end
    local card
    for i=2,5 do
        local c=at(view,"Card"..i)
        if visible(c) and c:GetAttribute("SwapIndex")==s.request.slot and c:GetAttribute("Fainted")==false
            and c:GetAttribute("Species")==s.request.name then card=c; break end
    end
    if now>s.deadline or not card then
        if not card and now<s.deadline-5 then return true end
        if click(at(view.Parent,"Header","Close")) then s.request=nil; s.wait=now+1 end
        return true
    end
    say("Weaken • swap to "..s.request.name)
    if s.card~=card then
        if click(at(card,"Hit")) then s.card=card; s.wait=now+1 end
    elseif click(at(view,"Swap"),function() return visible(view) and card:GetAttribute("Fainted")==false and opponent()==e end) then
        s.wait=now+2
        s.submitted=true
    end
    return true
end
local function autoSwap()
    local view=at(pg,"Battle","SwapBattle","Main","Overview")
    if not visible(view) then
        if recovery.pp and (recovery.pp.submitted or os.clock()>recovery.pp.untilTime) then
            recovery.pp=nil
            recovery.swap=false
        end
        local session=trainers.hunt.session
        if session and session.pendingSlot then
            session.activeSlot,session.pendingSlot=session.pendingSlot,nil
            trainers.pendingMove=nil
        end
        if chosenSwap then
            trainers.pendingMove=nil
            recovery.swap=false
        end
        chosenSwap=nil
        return false
    end
    trainers.pendingMove=nil
    if soften.swap(view) then return true end
    say("Choosing a teammate")
    local hp=at(battleUI(),"PlayerPanel","HPNumbers")
    local fainted=hp and hp.Text:match("^%s*0%s*/")~=nil
    if not (trainers.eventFight or opt.swap or trainers.hunt.session or opt.battle
        or (opt.huntClown and player:GetAttribute("CurrentMap")=="Map3(BigTop)")
        or (not trainers.on and (recovery.swap or (opt.farm and fainted)))) then return true end
    if chosenSwap and chosenSwap.Parent==view and chosenSwap:GetAttribute("Fainted")==false and os.clock()-swapAt<5 then
        if os.clock()-swapAt>1 and os.clock()-swapAt<5 and chosenSwap:GetAttribute("Fainted")==false then
            local slot=tonumber(chosenSwap:GetAttribute("SwapIndex"))
            local session=trainers.hunt.session
            if click(at(view,"Swap"),nil,true) then
                swapAt=os.clock()+1
                if recovery.pp then recovery.pp.submitted=true end
                if session and session==trainers.hunt.session then session.pendingSlot=slot end
            end
        end
        return true
    end
    if recovery.pp then
        local first=at(view,"Card1")
        local index=first and first:GetAttribute("SwapIndex")
        if index then
            recovery.spent=recovery.spent or {}
            recovery.spent[index]=true
        end
    end
    local nextCard,nextSlot
    local macroFrom=recovery.pp and recovery.pp.macroFrom
    for i=2,5 do
        local card=at(view,"Card"..i)
        if visible(card) and card:GetAttribute("Fainted")==false and recovery.available(card) and usable(at(card,"Hit")) then
            local index=tonumber(card:GetAttribute("SwapIndex"))
            if not macroFrom then nextCard=nextCard or card
            elseif index and index>macroFrom and (not nextSlot or index<nextSlot) then nextCard,nextSlot=card,index end
        end
    end
    if nextCard then
        if click(at(nextCard,"Hit"),nil,true) then
            chosenSwap,swapAt=nextCard,os.clock()
            trainers.debug("Swap","pick","Selecting slot "..tostring(nextCard:GetAttribute("SwapIndex")))
        else trainers.debug("Swap","blocked","Next teammate blocked",true) end
        return true
    end
    if macroFrom and os.clock()>recovery.pp.untilTime then
        local session=trainers.hunt.session
        if session then session.macroFinished=true end
        recovery.pp=nil
        click(at(view.Parent,"Header","Close"))
        say("Raid macro finished • no next available teammate")
        return true
    end
    say("Waiting for an available teammate")
    return true
end
local function advance(root)
    if not root then return false end
    for _,v in ipairs(root:GetDescendants()) do
        local k=v.Name:lower()
        if (k=="continue" or k=="nextbutton" or k=="continuebutton" or k=="next" or k=="menuclickcatcher") and usable(v) then
            return click(v)
        end
    end
    return false
end
function trainers.continueText(bubble)
    if not ready() or os.clock()<busyUntil or not visible(bubble) then return end
    if visible(at(mainUI("ConfirmBox_Ui"),"Box")) then return end
    for _,v in ipairs(bubble.Parent:GetDescendants()) do
        if (v.Name=="YesButton" or v.Name=="NoButton") and usable(v) then return end
    end
    local catcher=at(bubble.Parent,"MenuClickCatcher")
    if usable(catcher) and (click(catcher) or os.clock()<busyUntil) then return end
    if not supported or not virtual or not world.CurrentCamera then return end
    local size=world.CurrentCamera.ViewportSize
    local inset=Gui:GetGuiInset()
    local function clear(pos)
        local point=pos-inset
        if panelShown and menuFrame and menuFrame.Visible then
            local d=point-menuFrame.AbsolutePosition
            local sz=menuFrame.AbsoluteSize
            if d.X>=0 and d.Y>=0 and d.X<sz.X and d.Y<sz.Y then return false end
        end
        for _,v in ipairs(pg:GetGuiObjectsAtPosition(point.X,point.Y)) do
            if v.Active or v:IsA("GuiButton") then return false end
        end
        return true
    end
    for _,x in ipairs({.12,.88,.22,.78,.5}) do
        for _,y in ipairs({.32,.48,.64}) do
            local pos=Vector2.new(math.floor(size.X*x),math.floor(size.Y*y))
            if not trainers.pointBlocked(pos) and clear(pos) and visible(bubble) and not visible(at(mainUI("ConfirmBox_Ui"),"Box")) then
                busyUntil=os.clock()+((opt.fastBattle and inBattle()) and .18 or .65)
                local ok=trainers.press(pos,.05,"Dialogue")
                if ok then return true end
                return false
            end
        end
    end
    say("Dialogue • no clear input area")
end
function trainers.fastWildIntroAllowed()
    if not active or paused or not opt.fastBattle or not opt.farm or trainers.on or opt.sideQuest or trainers.eventFight or trainers.raidDrop or trainers.hunt.session then return false end
    if player:GetAttribute("InRaid") then return false end
    local kind=player:GetAttribute("BattleKind")
    if kind~=nil and tostring(kind):lower()~="wild" then return false end
    if kind==nil and player:GetAttribute("BattleIntroPending")~=true then return false end
    for _,flag in ipairs({"WarChiefBattle","DeathGodBattle","FullMetalBattle","CuatroEspadaBattle","WingsOfDarknessBattle","BlackSwordsmanBattle"}) do
        if player:GetAttribute(flag) then return false end
    end
    return true
end
function trainers.fastWildIntroEntry(original,module,context,...)
    if not trainers.fastWildIntroAllowed() or type(context)~="table" or not context.camera or not context.character then return original(context,...) end
    module.entryBusy=false
    if context.overlay then
        context.overlay.BackgroundColor3=Color3.new(0,0,0)
        context.overlay.BackgroundTransparency=0
    end
end
function trainers.fastWildIntroPlay(original,context,...)
    if not trainers.fastWildIntroAllowed() or type(context)~="table" or type(context.onArrive)~="function" or not context.camera or not context.battleCamCF then return original(context,...) end
    context.camera.CameraType=Enum.CameraType.Scriptable
    context.camera.CFrame=context.battleCamCF
    if context.overlay then context.overlay.BackgroundTransparency=1 end
    if trainers.fastWildBlink and type(trainers.fastWildBlink.clear)=="function" then pcall(trainers.fastWildBlink.clear,pg) end
    if type(context.onReveal)=="function" then pcall(context.onReveal) end
    -- Preserve the native handoff, including its server acknowledgement and model setup.
    return context.onArrive()
end
function trainers.restoreFastWildIntro()
    for _,binding in ipairs(trainers.fastWildBindings or {}) do
        if binding.module[binding.key]==binding.wrapper then binding.module[binding.key]=binding.original end
    end
    trainers.fastWildBindings=nil
    trainers.fastWildBlink=nil
end
function trainers.bindFastWildIntro()
    if os.clock()<(trainers.fastWildBindAt or 0) then return end
    trainers.fastWildBindAt=os.clock()+3
    local modules=at(game:GetService("ReplicatedStorage"),"Modules","BattleGuiModules")
    if not modules then return end
    trainers.fastWildBindings=trainers.fastWildBindings or {}
    local function bind(module,key,entry)
        if type(module)~="table" or type(module[key])~="function" then return end
        for _,binding in ipairs(trainers.fastWildBindings) do if binding.module==module and binding.key==key then return end end
        local original=module[key]
        local wrapper=function(context,...)
            if entry then return trainers.fastWildIntroEntry(original,module,context,...) end
            return trainers.fastWildIntroPlay(original,context,...)
        end
        table.insert(trainers.fastWildBindings,{module=module,key=key,original=original,wrapper=wrapper})
        module[key]=wrapper
    end
    for _,name in ipairs({"WildIntroCutscene","CityWildIntro","BattleBlink"}) do
        local obj=modules:FindFirstChild(name)
        if obj then
            local ok,module=pcall(require,obj)
            if ok then
                if name=="BattleBlink" then trainers.fastWildBlink=module
                else bind(module,"play",false);if name=="WildIntroCutscene" then bind(module,"playEntry",true) end end
            end
        end
    end
end
function trainers.fastFleeEnabled()
    if not active or paused or not opt.fastBattle or not opt.farm or trainers.on or opt.sideQuest or trainers.eventFight or trainers.raidDrop or trainers.hunt.session then return false end
    if player:GetAttribute("InRaid") or player:GetAttribute("InTrainerBattle") then return false end
    for _,flag in ipairs({"WarChiefBattle","DeathGodBattle","FullMetalBattle","CuatroEspadaBattle","WingsOfDarknessBattle","BlackSwordsmanBattle"}) do
        if player:GetAttribute(flag) then return false end
    end
    return true
end
function trainers.fastFleeMark(result)
    trainers.fastFlee=nil
    local kind=tostring(player:GetAttribute("BattleKind")):lower()
    if result~="run" or (kind~="wild" and kind~="horde") or not trainers.fastFleeEnabled() then return end
    trainers.fastFlee={at=os.clock(),character=player.Character,map=player:GetAttribute("CurrentMap"),generation=trainers.fastFleeGeneration or 0}
end
function trainers.fastFleeReady()
    local state=trainers.fastFlee
    return state~=nil and trainers.fastFleeEnabled() and os.clock()-state.at<12
        and state.character==player.Character and state.map==player:GetAttribute("CurrentMap")
        and state.generation==(trainers.fastFleeGeneration or 0) and player:GetAttribute("BattleIntroPending")~=true
end
function trainers.restoreFastFleeVisuals()
    for model,state in pairs(trainers.fastFleeVisuals or {}) do
        if model.Parent then
            if model:GetAttribute("Recalled")==true then model:SetAttribute("Recalled",state.recalled) end
            for part,value in pairs(state.parts) do
                if part.Parent and part.LocalTransparencyModifier==1 then part.LocalTransparencyModifier=value end
            end
        end
    end
    trainers.fastFleeVisuals=nil
end
function trainers.fastFleeRecall(original,context,...)
    local model=type(context)=="table" and context.model
    if not trainers.fastFleeReady() or not model or not model:IsA("Model") or not model.Parent
        or model==player.Character or model:GetAttribute("BattleOwner")~=player.UserId
        or type(trainers.fastFleeActor)~="function" or context.holder~=trainers.fastFleeActor()
        or type(context.onDone)~="function" then return original(context,...) end
    trainers.fastFleeVisuals=trainers.fastFleeVisuals or {}
    if not trainers.fastFleeVisuals[model] then
        local state={recalled=model:GetAttribute("Recalled"),parts={}}
        trainers.fastFleeVisuals[model]=state
        for _,part in ipairs(model:GetDescendants()) do
            if part:IsA("BasePart") then
                state.parts[part]=part.LocalTransparencyModifier
                part.LocalTransparencyModifier=1
            end
        end
        model:SetAttribute("Recalled",true)
    end
    -- Match the native visual completion callback, not its server/outro acknowledgements.
    task.spawn(context.onDone)
end
function trainers.fastFleeBlink(original,screen,duration,...)
    if screen==pg and trainers.fastFleeReady() then duration=math.min(tonumber(duration) or .4,.05) end
    return original(screen,duration,...)
end
function trainers.restoreFastFlee()
    for _,binding in ipairs(trainers.fastFleeBindings or {}) do
        if binding.module[binding.key]==binding.wrapper then binding.module[binding.key]=binding.original end
    end
    for _,connection in ipairs(trainers.fastFleeConnections or {}) do connection:Disconnect() end
    trainers.fastFleeBindings,trainers.fastFleeConnections,trainers.fastFleeSignal,trainers.fastFlee=nil,nil,nil,nil
    trainers.fastFleeActor=nil
    trainers.restoreFastFleeVisuals()
end
function trainers.bindFastFlee()
    if os.clock()<(trainers.fastFleeBindAt or 0) then return end
    trainers.fastFleeBindAt=os.clock()+3
    local storage=game:GetService("ReplicatedStorage")
    local modules=at(storage,"Modules","BattleGuiModules")
    local event=at(storage,"Remotes","BattleRemotes","Battle_End")
    if not modules or not event then return end
    local actorModule=modules:FindFirstChild("BattleTrainerRig")
    local actorOK,actor=pcall(function() return actorModule and require(actorModule) end)
    if actorOK and type(actor)=="table" then trainers.fastFleeActor=actor.actor end
    if trainers.fastFleeSignal~=event then
        for _,connection in ipairs(trainers.fastFleeConnections or {}) do connection:Disconnect() end
        trainers.fastFleeSignal=event
        trainers.fastFleeConnections={
            event.OnClientEvent:Connect(function(result) trainers.fastFleeMark(result) end),
            player:GetAttributeChangedSignal("InBattle"):Connect(function()
                if player:GetAttribute("InBattle")==true then
                    trainers.fastFleeGeneration=(trainers.fastFleeGeneration or 0)+1
                    trainers.fastFlee=nil
                    trainers.restoreFastFleeVisuals()
                end
            end),
            player:GetAttributeChangedSignal("BattleIntroPending"):Connect(function()
                if player:GetAttribute("BattleIntroPending")==true then
                    trainers.fastFleeGeneration=(trainers.fastFleeGeneration or 0)+1
                    trainers.fastFlee=nil
                end
            end),
        }
    end
    trainers.fastFleeBindings=trainers.fastFleeBindings or {}
    for _,name in ipairs({"RecallFX","BattleBlink"}) do
        local obj=modules:FindFirstChild(name)
        local ok,module=pcall(function() return obj and require(obj) end)
        if ok and type(module)=="table" then
            for _,key in ipairs(name=="RecallFX" and {"play"} or {"close","open"}) do
                local bound=false
                for _,binding in ipairs(trainers.fastFleeBindings) do if binding.module==module and binding.key==key then bound=true end end
                if not bound and type(module[key])=="function" then
                    local original=module[key]
                    local wrapper
                    if name=="RecallFX" then wrapper=function(...) return trainers.fastFleeRecall(original,...) end
                    else wrapper=function(...) return trainers.fastFleeBlink(original,...) end end
                    table.insert(trainers.fastFleeBindings,{module=module,key=key,original=original,wrapper=wrapper})
                    module[key]=wrapper
                end
            end
        end
    end
end
function trainers.skipTrainerIntroStep()
    if not active or paused or not trainers.on or not opt.skipTrainerIntro or opt.sideQuest or travelling
        or recovery.running or recovery.pending or trainers.hunt.session or trainers.raidDrop or trainers.eventFight
        or player:GetAttribute("InRaid") or player:GetAttribute("CurrentMap")~=trainers.zone then return end
    local story=player:GetAttribute("StoryScene")
    if type(story)=="string" and story~="" then return end
    local now=os.clock()
    if now<(trainers.trainerIntroAt or 0) then return end
    trainers.trainerIntroAt=now+.2
    if not trainers.trainerIntroModule then
        local module=at(game:GetService("ReplicatedStorage"),"Modules","BattleGuiModules","TrainerIntroCutscene")
        local ok,value=pcall(function() return module and require(module) end)
        if ok and type(value)=="table" then trainers.trainerIntroModule=value end
    end
    local m=trainers.trainerIntroModule
    if type(m)=="table" and m.cameraLive==true and type(m.finishNow)=="function" then
        local ok,err=pcall(m.finishNow)
        trainers.debug("NPC","intro",ok and "Trainer intro finished through native handoff" or tostring(err),not ok)
    end
end
function trainers.quietBattleIntro()
    if paused or not opt.fastBattle or not inBattle() or os.clock()<(trainers.introAt or 0) then return end
    trainers.introAt=os.clock()+.4
    trainers.bindFastWildIntro()
    trainers.bindFastFlee()
    if trainers.introModule==nil then
        trainers.introModule=false
        local ok,mod=pcall(function()
            local m=at(game:GetService("ReplicatedStorage"),"Modules","BattleGuiModules","BattleCameraIntro")
            return m and require(m)
        end)
        if ok then trainers.introModule=mod or false end
    end
    local m=trainers.introModule
    if type(m)=="table" then
        if type(m.isPanning)=="function" then
            local ok,panning=pcall(m.isPanning)
            if ok and panning==false then return end
        end
        for _,name in ipairs({"stop","cancel","finish","skip"}) do
            if type(m[name])=="function" then pcall(m[name]); break end
        end
    end
end
function trainers.advanceBattle()
    trainers.quietBattleIntro()
    if not (trainers.eventFight or trainers.raidDrop or trainers.hunt.session or opt.ending or opt.sideQuest or trainers.on
        or (opt.huntClown and player:GetAttribute("CurrentMap")=="Map3(BigTop)")
        or (opt.farm and #opt.wildModes>0)) or not ready() or os.clock()<busyUntil then return false end
    if visible(at(mainUI("ConfirmBox_Ui"),"Box")) or visible(mainUI("AniCellSelect_Ui"))
        or visible(at(pg,"Battle","SwapBattle","Main","Overview")) then return false end
    local level=at(pg,"Battle","LevelUp_Ui")
    local notice=at(pg,"BattleNotify")
    if (visible(level) and advance(level)) or (visible(notice) and advance(notice)) then return true end
    local bubble=at(pg,"World","DialogueBubble","Bubble")
    if inBattle() and visible(bubble) then trainers.continueText(bubble); return true end
    for _,screen in ipairs(pg:GetChildren()) do
        if screen:IsA("ScreenGui") and screen.Enabled and (inBattle() or screen.Name:lower():find("battle") or screen.Name:lower():find("levelup")) then
            local btn=at(screen,"Continue")
            if usable(btn) and visible(at(screen,"Hint")) and btn.AbsoluteSize.X>=screen.AbsoluteSize.X*.9 then
                return click(btn,function() return usable(btn) and visible(at(screen,"Hint")) end)
            end
        end
    end
    if inBattle() then
        local b=battleUI()
        if not visible(at(b,"MovePanel")) and not visible(at(b,"Buttons")) and not visible(at(b,"TargetButtons")) then
            for _,name in ipairs({"Continue","ContinueButton","MenuClickCatcher"}) do
                local hit=b and b:FindFirstChild(name,true)
                if usable(hit) then return click(hit) end
            end
        end
    end
    return false
end
local function dialogue()
    local bubble=at(pg,"World","DialogueBubble","Bubble")
    if not visible(bubble) then return false end
    say("Dialogue")
    if trainers.on and trainers.fastNPCStep(bubble) then
        say("NPC • fast dialogue")
    elseif trainers.on or opt.sideQuest then
        trainers.continueText(bubble)
    elseif opt.talk then
        local skip=at(bubble,"Skip")
        if usable(skip) then click(skip) else advance(bubble.Parent) end
    end
    return true
end
local moveScorer
local chooseSoftMove
function trainers.doubleUI(b)
    local screen=at(pg,"DoublesBattleScreen")
    local moves,slot,targets,fight
    for _,root in ipairs({b,screen}) do
        if root and visible(root) then
            for i=1,2 do
                local m=root:FindFirstChild("DoublesMovePanel_slot"..i,true)
                if visible(m) and not moves then moves,slot=m,i end
            end
            for _,v in ipairs(root:GetDescendants()) do
                if v.Name=="TargetButtons" and visible(v) then targets=v end
                if v.Name=="Fight" and usable(v) then fight=v end
            end
        end
    end
    return moves,slot,targets,fight
end
function trainers.doubleLivePanels(b)
    local panels={}
    for _,name in ipairs({"EnemyPanel","EnemyPanel2"}) do
        local panel=at(b,name)
        if visible(panel) then
            local hp=soften.hp(panel)
            if hp~=0 and hp~=-1 then table.insert(panels,panel) end
        end
    end
    return panels
end
function trainers.doubleSpreadScore(move,panels,scoreMove,data)
    local definition=data and data.Moves and data.Moves[move:GetAttribute("MoveId")]
    if not definition or definition.target~="allAdjacentFoes" or #panels<2 then return end
    local fallback,low,high,targets,complete=0,0,0,0,true
    for _,panel in ipairs(panels) do
        local base,lo,hi=scoreMove(move,panel)
        base=tonumber(base) or 0
        fallback+=base
        if base>0 then targets+=1 end
        if lo==nil or hi==nil then complete=false
        else low+=lo;high+=hi end
    end
    return {fallback=fallback,low=complete and low or nil,high=complete and high or nil,spreadTargets=targets}
end
local function battleStep()
    trainers.quietBattleIntro()
    local b=battleUI()
    local function readKind()
        if player:GetAttribute("InRaid")==true then return "raid" end
        return string.lower(tostring(player:GetAttribute("BattleKind")))
    end
    local kind=readKind()
    local drop=trainers.raidDrop
    local session=trainers.hunt.session
    local macro=kind=="raid" and session and not drop
    local automatic=opt.battle or macro or drop~=nil or trainers.eventFight
        or (opt.huntClown and player:GetAttribute("CurrentMap")=="Map3(BigTop)" and kind=="trainer")
    if not trainers.eventFight and not drop and kind~="double" and kind~="raid" and kind~="wild" and kind~="horde" and kind~="trainer" and kind~="story" and kind~="npc" then say("Manual battle"); return end
    local enemy=currentTarget()
    local dual=kind=="double"
    if kind=="horde" and selectedInGroup() then say("Selected target in horde • catch manually"); return end
    if not visible(b) or (not dual and enemy and enemy:GetAttribute("BattleEnding")) then
        say("Waiting for transition")
        if opt.ending or opt.sideQuest or trainers.on or (opt.huntClown and player:GetAttribute("CurrentMap")=="Map3(BigTop)") then
            if not advance(at(pg,"Battle","LevelUp_Ui")) then advance(at(pg,"BattleNotify")) end
        end
        return
    end
    if not (automatic or opt.catch or #picks()>0 or trainers.wildCatch(enemy) or selected(enemy)) then say("Manual battle"); return end
    local panel=at(b,"EnemyPanel")
    if dual and not visible(panel) then panel=at(b,"EnemyPanel2") end
    local settle=opt.fastBattle and .15 or 1.4
    if (kind~="raid" and kind~="horde" and not visible(panel)) or os.clock()-seenAt<settle then say("Waiting for opponent"); return end
    if drop and not enemy then say("Waiting for raid catch target"); return end
    if drop and enemy and drop.watched~=enemy then
        drop.watched=enemy
        drop.name=enemy.Name:gsub("%s*%(Shiny%)$","")
        drop.shiny=enemy:GetAttribute("Shiny")==true or enemy:GetAttribute("IsShiny")==true or identify(enemy,panel)=="shiny"
        if drop.conn then pcall(function() drop.conn:Disconnect() end) end
        drop.conn=enemy:GetAttributeChangedSignal("BattleCaught"):Connect(function()
            if enemy:GetAttribute("BattleCaught") and not drop.reported then
                drop.reported=true
                trainers.dropAlert(drop)
            end
        end)
    end
    local function readRarity()
        local session=trainers.wild.session
        if trainers.wildModeActive(kind) and session and session.decision=="keep"
            and ((kind=="wild" and session.model==enemy) or (kind=="horde" and session.kind==kind))
            and session.facts["Shiny Mode"]~=nil then
            return session.facts["Shiny Mode"] and "shiny" or "normal"
        end
        if dual then
            for _,key in ipairs({"EnemyPanel","EnemyPanel2"}) do
                local foe=at(b,key)
                if visible(foe) then
                    if foe:GetAttribute("Shiny") or foe:GetAttribute("IsShiny") then return "shiny" end
                    for _,icon in ipairs(foe:GetDescendants()) do
                        if icon:IsA("GuiObject") and icon.Name:lower():find("shiny",1,true) and visible(icon) then return "shiny" end
                    end
                end
            end
            for _,m in ipairs(world:GetChildren()) do
                if m:IsA("Model") and m:GetAttribute("BattleOwner")==player.UserId and m:GetAttribute("ScoutSpecies")~=nil
                    and not m:GetAttribute("BattleFainted") and identify(m,nil)=="shiny" then return "shiny" end
            end
            return "unknown"
        end
        if kind=="horde" then return groupRarity(panel) end
        return identify(enemy,panel)
    end
    local function confirmedForBattle(value)
        return enemy~=nil and (verified==enemy or
            (kind=="wild" and enemy.Name=="Pirate Hunter" and value=="unknown"))
    end
    local rarity=readRarity()
    if kind=="horde" and rarity=="unknown" then say("Checking horde"); return end
    local action=decision(kind,rarity,confirmedForBattle(rarity),opt)
    if trainers.eventFight and action=="manual" and rarity=="normal" then action="fight" end
    if enemy and enemy:GetAttribute("BattleCaught") then
        if drop and not drop.reported then drop.reported=true; trainers.dropAlert(drop) end
        pendingThrow=nil; throwHistory[enemy]=nil; return
    end
    local wanted=(selected(enemy) or trainers.wildCatch(enemy)) and kind=="wild"
    local fallback=kind=="wild" and trainers.wild.session and trainers.wild.session.catchOnly
    if fallback and (not wanted or trainers.wild.session.model~=enemy) then return end
    if drop and enemy then
        if rarity=="shiny" or (panel and panel:GetAttribute("IsShiny")==true) then drop.shiny=true end
        if drop.shiny then rarity="shiny" end
        wanted=drop.shiny or opt["catch"..drop.boss]
        if not wanted then
            if rarity~="normal" then say("Checking raid shiny status"); return end
            action="fight"
        end
    end
    if rarity=="shiny" and enemy then trainers.shinySeen(enemy,panel) end
    if wanted then action="catch" end
    action=trainers.shinyCatchAction(action,rarity,enemy)
    local function stillHere()
        if macro and trainers.hunt.session~=session then return false end
        if drop and trainers.raidDrop~=drop then return false end
        return inBattle() and (dual or (opponent()==enemy and (not enemy or not enemy:GetAttribute("BattleEnding"))))
            and lastBattle==player:GetAttribute("BattleActivityAt") and readKind()==kind
    end
    local moves=at(b,"MovePanel")
    local slot,dualTargets,dualFight
    if dual then
        local live
        live,slot,dualTargets,dualFight=trainers.doubleUI(b)
        moves=live or moves
    end
    if action=="protect" then say(not trainers.shinyCatchAllowed(enemy) and "Shiny not selected • attacks paused" or "Shiny • attacks paused"); return end
    if action=="catch" then
        say(wanted and "Catching "..enemy.Name or "Shiny • one catch attempt only")
        local previous=throwHistory[enemy]
        if previous then
            if not drop and (previous.shiny or rarity=="shiny") then
                say("Shiny protected • one ball attempted")
                return
            end
            local controls=usable(at(b,"Buttons","Catch")) or usable(at(moves,"BackBtn")) or visible(mainUI("AniCellSelect_Ui"))
            if not controls then previous.busy=true end
            local elapsed=os.clock()-previous.at
            if elapsed<2 or not controls or (not previous.busy and elapsed<8) then
                say("Waiting for next catch turn")
                return
            end
            throwHistory[enemy]=nil
            pendingThrow=nil
        end
        local function canCatch()
            if readRarity()=="shiny" and not trainers.shinyCatchAllowed(enemy) then return false end
            return stillHere() and ((drop and wanted) or selected(enemy) or trainers.wildCatch(enemy)
                or (opt.catch and identify(enemy,panel)=="shiny"))
        end
        local picker=mainUI("AniCellSelect_Ui")
        local remote=at(game:GetService("ReplicatedStorage"),"Remotes","BattleRemotes","Battle_ThrowBall")
        if not remote or not remote:IsA("RemoteEvent") then say("Battle_ThrowBall unavailable"); return end
        if not canCatch() or not ready() then return end
        if pendingThrow and pendingThrow.enemy~=enemy then pendingThrow=nil end
        if not fallback and opt.weaken and wanted and rarity=="normal" and not trainers.wildSignatureCatch(enemy) and not visible(picker) then
            local hp,max=soften.hp(panel)
            if not hp or hp<=0 then say("Waiting for HP"); return end
            if not soften.state or soften.state.enemy~=enemy then
                soften.state={enemy=enemy,tried={},wait=0}
            end
            local s=soften.state
            if os.clock()<s.wait then return end
            if hp and hp*100>max*opt.catchHP then
                local function guard()
                    return opt.weaken and not paused and canCatch() and not trainers.wildSignatureCatch(enemy)
                        and (drop or selected(enemy) or trainers.wildCatch(enemy)) and readRarity()=="normal"
                        and soften.hp(panel)==hp and not enemy:GetAttribute("BattleCaught")
                end
                local ok,handled=pcall(chooseSoftMove,b,panel,enemy,moves,s,hp,max,guard)
                if ok and handled then return end
                if not ok then say("Weaken failed • "..tostring(handled)); return end
                if not canCatch() then return end
            end
        end
        local ball,reason=trainers.catchBall(rarity=="shiny")
        if not ball then say(reason); return end
        local ballName=trainers.cellLabels[ball]
        if not visible(picker) and not usable(at(b,"Buttons","Catch")) and not usable(at(moves,"BackBtn")) then
            say("Waiting to throw "..ballName)
            return
        end
        if enemy:GetAttribute("BattleCaught") or not canCatch() then return end
        pendingThrow={enemy=enemy,at=os.clock()}
        throwHistory[enemy]={at=pendingThrow.at,shiny=rarity=="shiny"}
        local ok,err=pcall(function() remote:FireServer(ball) end)
        trainers.ballInventory=nil
        local record=getgenv().AquaCombatRecord
        if type(record)=="function" then pcall(record,remote.Name,ok,err,ball) end
        if not ok then throwHistory[enemy]=nil; pendingThrow=nil; say(ballName.." throw failed"); warn("[Aqua Catch] "..tostring(err)); return end
        print("[Aqua Catch] Battle_ThrowBall "..ball.." sent")
        say(ballName.." thrown • awaiting confirmation")
        return
    end
    if not automatic then say("Manual battle • watching for shinies"); return end
    if action=="verify" then say("Unverified shiny • F7 confirms normal"); return end
    if action~="fight" or visible(mainUI("AniCellSelect_Ui")) then say("Waiting for your choice"); return end
    local function safe()
        if drop then
            return trainers.raidDrop==drop and not drop.shiny and not opt["catch"..drop.boss]
                and stillHere() and visible(panel) and panel:GetAttribute("IsShiny")~=true
                and readRarity()=="normal" and not enemy:GetAttribute("BattleCaught")
        end
        if (kind=="wild" and selected(enemy)) or (kind=="horde" and selectedInGroup()) then return false end
        if not stillHere() or not (opt.battle or macro or trainers.eventFight) or (kind~="raid" and kind~="horde" and not visible(panel)) then return false end
        local latest=readRarity()
        if trainers.eventFight and latest=="normal" then return true end
        return decision(kind,latest,confirmedForBattle(latest),opt)=="fight"
    end
    if not macro and visible(moves) and recovery.empty(moves) then recovery.requestSwap() end
    if recovery.pp or recovery.swap then
        local swap=at(b,"Buttons","Animon")
        if usable(swap) then click(swap,safe) else click(at(moves,"BackBtn") or at(b,"Back"),safe) end
        say(recovery.pp and recovery.pp.macroFrom and "Raid macro • switching to next teammate" or "Out of PP • switching teammates")
        return
    end
    local targets=dualTargets or at(b,"TargetButtons")
    if not visible(moves) or visible(targets) then trainers.pendingMove=nil end
    if visible(targets) then
        for i=1,6 do
            local btn=at(targets,"Target"..i)
            if usable(btn) then
                say("Target "..i)
                click(btn,function() return safe() and usable(btn) end,true)
                return
            end
        end
        say("Waiting for a live target")
        return
    end
    local list={}
    local scoreMove=moveScorer(b,slot)
    local spreadPanels,moveData
    if dual then
        spreadPanels=trainers.doubleLivePanels(b)
        local ok,data=pcall(function()
            trainers.battleMoveData=trainers.battleMoveData or require(game:GetService("ReplicatedStorage").Data.AnimonData)
            return trainers.battleMoveData
        end)
        if ok then moveData=data end
    end
    for i=1,4 do
        local v=at(moves,"Move"..i)
        if usable(v) then
            local fallback,low,high=scoreMove(v)
            local spread
            if dual then
                -- Target buttons use screen order. Score the first remaining foe.
                local base,lo,hi=scoreMove(v,panel)
                if lo then fallback,low,high=base,lo,hi end
                spread=trainers.doubleSpreadScore(v,spreadPanels,scoreMove,moveData)
                if spread then fallback,low,high=spread.fallback,spread.low,spread.high end
            end
            table.insert(list,{button=v,pp=movePP(v) or 0,fallback=fallback,low=low,high=high,spreadTargets=spread and spread.spreadTargets})
        end
    end
    if #list>0 or (macro and visible(moves)) then
        local move,sent
        if macro then move,sent=trainers.hunt.pick(moves,list) else move=bestMove(list,dual) end
        if not move then
            if macro and trainers.hunt.session.macroFinished then say("Raid macro finished • all configured units used")
            elseif recovery.pp and recovery.pp.macroFrom then say("Raid macro • switching to next teammate")
            elseif macro then say(trainers.hunt.session.moveWait or "Raid macro • waiting for move confirmation / next turn")
            else say("No usable attack • check PP or immunity") end
            return
        end
        say("Using "..tostring(move:GetAttribute("MoveId")))
        if click(move,function() return safe() and (movePP(move) or 0)>0 end,true,movePP(move)) and sent then sent() end
    else
        say(kind=="raid" and "Raid • waiting for next turn" or "Waiting for Fight")
        click(dualFight or at(b,"Buttons","Fight"),safe,true)
    end
end

local items,bushes={},{}
local map,added,anchor,lockedArea=nil,nil,nil,nil
local pickupTarget,pickupUntil
trainers.caves={"Cave 1 - Cave Entrance","Cave 2 - Cave Depths","Cave 3 - Cursed King's Lair"}
function trainers.caveLabel(id)
    local n=id:match("^Cave([123])$")
    return n and trainers.caves[tonumber(n)]
end
function trainers.caveSelected()
    return opt.farm and not trainers.on and not opt.sideQuest and table.find(trainers.caves,opt.area)
end
trainers.wildMaps={
    ["Route 1"]="Map1(TimberTown)",Shibuya="Map2(Shibuya)",["Shibuya Shrine"]="Map2(Shibuya)",
    ["Shibuya Sewers"]="Map2(DevilsSewer)",["Route 2"]="Map3(DawnIsland)",
    ["Route 3"]="Map3(DawnIsland)",["Route 4"]="Map4(MarineOutpost)",["Christmas Island"]="Map(Christmas)",
}
for _,area in ipairs(trainers.caves) do trainers.wildMaps[area]="Map1(Route1Cave)" end
function trainers.wildAreaName(area)
    if area=="Dawn Island" then return "Route 2" end
    local key=area:gsub("^Section%((.-)%)$","%1"):gsub("%s",""):lower()
    for name in pairs(trainers.wildMaps) do
        if name:gsub("%s",""):lower()==key then return name end
    end
    return area
end
opt.area=trainers.wildAreaName(opt.area)
trainers.wildPatchNames={Bush1="Route 1",Bush2="Route 1",Bush3="Route 1",Bush4="Route 1",ShibuyaBush1="Shibuya",ShibuyaBush2="Shibuya",ShrineBush="Shibuya Shrine",["Snow Pile"]="Route 4",ChristmasSnow="Christmas Island"}
function trainers.encounterLabel(id,fallback)
    if not trainers.encounterLabels then
        local labels={}
        local legacy={['Route 1']=true,["Cursed King's Cave"]=true,Shibuya=true,['Shibuya Shrine']=true,['Shibuya Sewers']=true,['Route 2']=true,['Route 3']=true,['Route 4']=true}
        local ok,data=pcall(function() return require(game:GetService("ReplicatedStorage").Data.EncounterTables) end)
        if ok then
            for _,place in ipairs(data.Places or {}) do
                if not legacy[place.name] then
                    for _,zone in ipairs(place.zones or {}) do labels[zone]=place.name end
                end
            end
        end
        trainers.encounterLabels=labels
    end
    -- Keep legacy movement labels and the three independently navigated cave floors.
    return trainers.caveLabel(id) or ({Sewers1="Shibuya Sewers",Route2Grass="Dawn Island",["Seaweed Grass"]="Route 3"})[id]
        or trainers.encounterLabels[id] or fallback
end
local function index(x)
    if x:IsA("ClickDetector") or (x:IsA("ProximityPrompt") and x.ActionText=="Interact") then
        local model=x.Parent
        while model and model~=map do
            local name=model.Name:lower():gsub("%W","")
            if (model:IsA("Model") or model:IsA("BasePart")) and (name:match("anicell$") or name:match("starcandy$") or name:match("^pickup") or name:match("^itemdrop")) then
                local entry=items[model] or {}
                entry[x.ClassName]=x
                items[model]=entry
                break
            end
            model=model.Parent
        end
    elseif x.Parent and x.Parent.Name=="WildEncounters" and x:IsA("PVInstance") then
        local section=x.Parent.Parent
        local id=x.Name:gsub("%s*%(G%d+%)$","")
        bushes[x]=trainers.encounterLabel(id,section and section.Name or "Map")
        bushes[x]=trainers.wildPatchNames[id] or trainers.wildAreaName(bushes[x])
        trainers.encounterCache=nil
    end
end
local function updateMap()
    local m=currentMap()
    if map==m then return end
    if added then added:Disconnect(); added=nil end
    map,items,bushes,anchor,lockedArea=m,{},{},nil,nil
    trainers.encounterCache=nil
    if m then
        added=m.DescendantAdded:Connect(index)
        for _,x in ipairs(m:GetDescendants()) do index(x) end
    end
end
local function where(x)
    if not x then return nil end
    if x:IsA("Attachment") then return x.WorldPosition end
    if x:IsA("PVInstance") then return x:GetPivot().Position end
    return nil
end
local route,step,goal,moving,serial=nil,1,nil,false,0
local issued,issuedAt,lastPos,lastProgress,planning=nil,0,nil,0,false
local function halt()
    if moving then
        local root,h=rig()
        if h and root then h:MoveTo(root.Position) end
    end
    if goal then serial=serial+1 end
    goal,route,issued,moving,planning=nil,nil,nil,false,false
end
local function flat(a,b)
    local d=a-b
    return math.sqrt(d.X*d.X+d.Z*d.Z)
end
-- Trainer Surf only: conservative world-space encounter bounds, padded for
-- character/Surf width. No encounter flags, touch handlers or Wild routes change.
function trainers.encounterBoxes()
    updateMap()
    local cached=trainers.encounterCache
    if cached and cached.map==map and os.clock()<cached.untilAt then return cached.boxes end
    local boxes={}
    for obj in pairs(bushes) do
        if map and obj:IsDescendantOf(map) then
            local ok,cf,size=pcall(function()
                if obj:IsA("BasePart") then return obj.CFrame,obj.Size end
                if obj:IsA("Model") then return obj:GetBoundingBox() end
            end)
            if ok and cf and size then
                local half=size*.5
                local r,u,l=cf.RightVector,cf.UpVector,cf.LookVector
                local ex=math.abs(r.X)*half.X+math.abs(u.X)*half.Y+math.abs(l.X)*half.Z+5
                local ez=math.abs(r.Z)*half.X+math.abs(u.Z)*half.Y+math.abs(l.Z)*half.Z+5
                local ey=math.abs(r.Y)*half.X+math.abs(u.Y)*half.Y+math.abs(l.Y)*half.Z
                local p=cf.Position
                table.insert(boxes,{x1=p.X-ex,x2=p.X+ex,z1=p.Z-ez,z2=p.Z+ez,y1=p.Y-ey-12,y2=p.Y+ey+12})
            end
        end
    end
    trainers.encounterCache={map=map,untilAt=os.clock()+.75,boxes=boxes}
    return boxes
end
function trainers.encounterClear(a,b,boxes)
    for _,box in ipairs(boxes) do
        if math.max(a.Y,b.Y)>=box.y1 and math.min(a.Y,b.Y)<=box.y2
            and math.max(a.X,b.X)>=box.x1 and math.min(a.X,b.X)<=box.x2
            and math.max(a.Z,b.Z)>=box.z1 and math.min(a.Z,b.Z)<=box.z2 then
            local lo,hi=0,1
            local dx,dz=b.X-a.X,b.Z-a.Z
            if math.abs(dx)<1e-6 then
                if a.X<box.x1 or a.X>box.x2 then hi=-1 end
            else
                local p,q=(box.x1-a.X)/dx,(box.x2-a.X)/dx
                lo,hi=math.max(lo,math.min(p,q)),math.min(hi,math.max(p,q))
            end
            if math.abs(dz)<1e-6 then
                if a.Z<box.z1 or a.Z>box.z2 then hi=-1 end
            else
                local p,q=(box.z1-a.Z)/dz,(box.z2-a.Z)/dz
                lo,hi=math.max(lo,math.min(p,q)),math.min(hi,math.max(p,q))
            end
            if lo<=hi then return false end
        end
    end
    return true
end
function trainers.encounterRoute(from,to,boxes)
    if trainers.encounterClear(from,to,boxes) then return {from,to} end
    if not trainers.encounterClear(from,from,boxes) or not trainers.encounterClear(to,to,boxes) then return nil end
    -- Bounded 8-neighbour Surf A*, followed by collision-checked smoothing.
    -- Land trainers retain their direct approach and never use this grid.
    local spacing=10
    local margin=180
    local minX,maxX=math.min(from.X,to.X)-margin,math.max(from.X,to.X)+margin
    local minZ,maxZ=math.min(from.Z,to.Z)-margin,math.max(from.Z,to.Z)+margin
    local nearby={}
    for _,b in ipairs(boxes) do
        if b.x2>=minX and b.x1<=maxX and b.z2>=minZ and b.z1<=maxZ
            and b.y2>=math.min(from.Y,to.Y) and b.y1<=math.max(from.Y,to.Y) then table.insert(nearby,b) end
    end
    boxes=nearby
    local open,nodes={},{}
    local function push(n)
        table.insert(open,n)
        local i=#open
        while i>1 do
            local p=math.floor(i/2)
            if open[p].f<=n.f then break end
            open[i]=open[p];i=p
        end
        open[i]=n
    end
    local function pop()
        local top,last=open[1],table.remove(open)
        if #open>0 then
            local i=1
            while i*2<=#open do
                local c=i*2
                if c<#open and open[c+1].f<open[c].f then c+=1 end
                if open[c].f>=last.f then break end
                open[i]=open[c];i=c
            end
            open[i]=last
        end
        return top
    end
    local first={x=0,z=0,p=from,g=0,f=flat(from,to)}
    nodes["0:0"]=first;push(first)
    for _=1,4096 do
        if #open==0 then break end
        local n=pop()
        if not n.closed then
            n.closed=true
            if trainers.encounterClear(n.p,to,boxes) then
                local reverse={to}
                while n do table.insert(reverse,n.p);n=n.parent end
                local points={reverse[#reverse]}
                local i=#reverse
                while i>1 do
                    local j=1
                    while j<i-1 and not trainers.encounterClear(reverse[i],reverse[j],boxes) do j+=1 end
                    table.insert(points,reverse[j]);i=j
                end
                return points
            end
            for dx=-1,1 do for dz=-1,1 do
                if dx~=0 or dz~=0 then
                    local x,z=n.x+dx,n.z+dz
                    local p=Vector3.new(from.X+x*spacing,from.Y,from.Z+z*spacing)
                    if p.X>=minX and p.X<=maxX and p.Z>=minZ and p.Z<=maxZ and trainers.encounterClear(n.p,p,boxes) then
                        local key=x..":"..z
                        local cost=n.g+spacing*math.sqrt(dx*dx+dz*dz)
                        local old=nodes[key]
                        if not old or (not old.closed and cost<old.g) then
                            if old then old.closed=true end
                            local nextNode={x=x,z=z,p=p,g=cost,f=cost+flat(p,to),parent=n}
                            nodes[key]=nextNode;push(nextNode)
                        end
                    end
                end
            end end
        end
    end
    return nil
end
local function drivePath(root,h,now)
    if not goal or (planning and not route) then return end
    local pos=root.Position
    if flat(pos,lastPos)>1 then lastPos,lastProgress=pos,now end
    while route and route[step] do
        local v=route[step]
        if math.abs(v.Position.Y-pos.Y)>6 or flat(v.Position,pos)>math.clamp(h.WalkSpeed*0.14,2,4) then break end
        if v.Action==Enum.PathWaypointAction.Jump then h.Jump=true end
        step=step+1
    end
    local point=route and route[step]
    local targetPos=point and point.Position or goal
    if not issued or (targetPos-issued).Magnitude>0.25 or now-issuedAt>2 or (h.WalkToPoint-targetPos).Magnitude>1 then
        if point and point.Action==Enum.PathWaypointAction.Jump then h.Jump=true end
        issued,issuedAt,moving=targetPos,now,true
        h:MoveTo(targetPos)
    end
end
local function go(root,h,to,strict)
    local now=os.clock()
    local changed=not goal or (to-goal).Magnitude>1
    if changed or (not planning and now-lastProgress>1.2) then
        serial=serial+1
        local seq=serial
        if changed then route=nil; if moving then h:MoveTo(root.Position); moving=false; issued=nil end end
        goal,lastPos,lastProgress,planning=to,root.Position,now,true
        local from=root.Position
        task.spawn(function()
            local path=Paths:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=7})
            local ok=pcall(function() path:ComputeAsync(from,to) end)
            if seq==serial and active then
                planning=false
                if ok and path.Status==Enum.PathStatus.Success then
                    route,step=path:GetWaypoints(),2
                    while route[step] and route[step+1] and flat(route[step+1].Position,root.Position)<flat(route[step].Position,root.Position) do step=step+1 end
                elseif strict then
                    strict()
                    halt()
                end
            end
            path:Destroy()
        end)
    end
    drivePath(root,h,now)
end
local tickAt=0
connect(Run.Heartbeat,function()
    if not active or not goal or os.clock()<tickAt then return end
    tickAt=os.clock()+0.05
    local root,h=rig()
    if paused or not root or not h or inBattle() or not ready() or opt.fly or h.WalkSpeed<=0 or root.Anchored then
        halt()
        return
    end
    drivePath(root,h,os.clock())
end)
local nextKey=0
local function interact(prompt)
    if not ready() or os.clock()<nextKey or not prompt or prompt.KeyboardKeyCode~=Enum.KeyCode.E then return end
    nextKey=os.clock()+2
    if not supported or not virtual or UIS:IsKeyDown(Enum.KeyCode.E) then return end
    virtual:SendKey(true,Enum.KeyCode.E,false)
    task.wait(0.075)
    virtual:SendKey(false,Enum.KeyCode.E,false)
end
local bush,avoid,stuckAt,tries=nil,nil,0,{}
function trainers.stop()
    halt()
    trainers.shore=nil; trainers.shoreTries=0; trainers.sailing=nil; trainers.shoreClick=nil
    trainers.fastNPCSession=nil
    trainers.npcHome=nil
    trainers.on=false
    trainers.target=nil
end
function trainers.fastNPCAllowed(bubble)
    local npc=trainers.target
    if not active or paused or not opt.fastNPCDialogue or not trainers.on or not ready() or travelling or inBattle()
        or opt.sideQuest or recovery.pending or recovery.running or recovery.locked or trainers.hunt.session or trainers.hunt.busy
        or trainers.raidDrop or trainers.eventFight or trainers.eventLoot or (trainers.pawn and trainers.pawn.busy)
        or player:GetAttribute("InRaid") or player:GetAttribute("DialogueOpen")~=true then return false end
    local story=player:GetAttribute("StoryScene")
    if type(story)=="string" and story~="" then return false end
    if not npc or not npc.Parent or not npc:IsA("Model") or npc:GetAttribute("Talking")~=true
        or npc:GetAttribute("NurseHeal") or npc:GetAttribute("PawnShopNPC")
        or not (npc:GetAttribute("TrainerParty") or npc:GetAttribute("TrainerSpeciesId")) then return false end
    local map=currentMap()
    if not map or map.Name~=trainers.zone or not trainers.belongs(map,npc)
        or not table.find(opt.npcChoices[map.Name] or {},trainers.label(npc)) then return false end
    local root=rig()
    local target=npc:FindFirstChild("HumanoidRootPart")
    if not root or not target or (root.Position-target.Position).Magnitude>30 then return false end
    if not visible(bubble) or visible(at(mainUI("ConfirmBox_Ui"),"Box")) then return false end
    for _,object in ipairs(bubble.Parent:GetDescendants()) do
        if (object.Name=="YesButton" or object.Name=="NoButton") and usable(object) then return false end
    end
    return true
end
function trainers.fastNPCStep(bubble)
    bubble=bubble or at(pg,"World","DialogueBubble","Bubble")
    if not trainers.fastNPCAllowed(bubble) then trainers.fastNPCSession=nil;return false end
    local close=at(game:GetService("ReplicatedStorage"),"Dialogue_ForceClose")
    if not close or not close:IsA("BindableEvent") then return false end
    local now=os.clock()
    local session=trainers.fastNPCSession
    if not session or session.npc~=trainers.target or session.bubble~=bubble then
        session={npc=trainers.target,bubble=bubble,startedAt=now,nextAt=0,pulses=0}
        trainers.fastNPCSession=session
    end
    -- The native event skips typewriter text and wakes its click waiter; a later
    -- pulse is needed if the first arrived before waitForClick subscribed.
    if now-session.startedAt>=12 or session.pulses>=60 then return false end
    if now<session.nextAt then return true end
    session.nextAt=now+.15
    session.pulses+=1
    if not trainers.fastNPCAllowed(bubble) then trainers.fastNPCSession=nil;return false end
    local ok=pcall(function() close:Fire() end)
    return ok
end
function trainers.npcDisplayMap()
    if trainers.on and type(trainers.zone)=="string" and trainers.zone~="" then
        local map=currentMap()
        if map and map.Name==trainers.zone then return map end
        return nil
    end
    return currentMap()
end
function trainers.groups(m)
    local cache=trainers.groupCache
    if cache and cache.map==m and os.clock()<cache.expires then return cache.groups end
    local groups={}
    local function add(g)
        if not g or g:FindFirstAncestor("BattleScenes") or g:FindFirstAncestor("Unspawned") then return end
        for i=#groups,1,-1 do
            if g==groups[i] or g:IsDescendantOf(groups[i]) then return end
            if groups[i]:IsDescendantOf(g) then table.remove(groups,i) end
        end
        table.insert(groups,g)
    end
    add(at(m,"NPCs","Trainers"))
    add(at(m,"Section(Route3)","Trainers"))
    if m then
        for _,v in ipairs(m:GetDescendants()) do
            if v.Name=="Trainers" or v.Name=="DoubleBattles" then add(v) end
        end
    end
    trainers.groupCache={map=m,groups=groups,expires=os.clock()+5}
    return groups
end
function trainers.belongs(m,npc)
    for _,g in ipairs(trainers.groups(m)) do
        if npc:IsDescendantOf(g) then return true end
    end
    return false
end
function trainers.list(m)
    local result={}
    for _,g in ipairs(trainers.groups(m)) do
        for _,v in ipairs(g:GetDescendants()) do
            if trainers.valid(v) then table.insert(result,v) end
        end
    end
    return result
end
function trainers.label(v)
    if v:FindFirstAncestor("Section(Route3)") then
        return "Route 3 / "..(v:GetAttribute("TrainerName") or v.Name).." ("..v.Name..")"
    end
    return v.Parent.Name.." / "..v.Name
end
function trainers.valid(v)
    if not v:IsA("Model") or not (v:GetAttribute("TrainerParty") or v:GetAttribute("TrainerSpeciesId")) or not v:FindFirstChild("HumanoidRootPart") then return false end
    local d=v:FindFirstChildWhichIsA("ClickDetector",true)
    -- Availability is transient during battle/cooldown; keep catalog selections
    -- visible and let step() check the native interaction distance before input.
    return d~=nil
end
function trainers.rematch(box)
    local npc=trainers.target
    if not npc and trainers.on and not inBattle() then
        local m=currentMap()
        local choices=m and opt.npcChoices[m.Name]
        if not choices or #choices==0 then
            trainers.debug("NPC","noChoices","Auto NPC on, but no NPCs selected for "..(m and m.Name or "unknown"),true)
        end
        local r=rig()
        if m and r and m.Name==trainers.zone then
            for _,candidate in ipairs(trainers.list(m)) do
                if (candidate.HumanoidRootPart.Position-r.Position).Magnitude<10 and table.find(opt.npcChoices[m.Name] or {},trainers.label(candidate)) then
                    if npc then say("Multiple trainers nearby"); return end
                    npc=candidate
                end
            end
            trainers.target=npc
        end
    end
    if os.clock()<(trainers.yesUntil or 0) then return end
    local yes=at(box,"YesButton")
    local function allowed()
        local q=at(box,"QuestionPanel","Question")
        local m=currentMap()
        return trainers.on and npc and trainers.target==npc and not recovery.pending and not inBattle()
            and m and m.Name==trainers.zone and trainers.belongs(m,npc)
            and table.find(opt.npcChoices[m.Name] or {},trainers.label(npc))~=nil
            and visible(q) and q:IsA("TextLabel")
            and q.Text:upper():match("^%s*REMATCH%s*%?%s*$")~=nil
            and usable(yes)
    end
    if not allowed() then say("Manual confirmation required"); return end
    trainers.nextAt=os.clock()+6
    trainers.noteResponse("rematch prompt")
    say("Confirming rematch • "..npc.Name)
    if click(yes,allowed) then
        trainers.debug("NPC","yes","Rematch Yes sent • "..npc.Name)
        trainers.yesUntil=os.clock()+1.6
        trainers.nextAt=os.clock()+10
    elseif not trainers.pressing and os.clock()>=busyUntil then
        trainers.debug("NPC","blockedYes","Rematch button blocked • waiting for a clear spot",true)
    end
end
function trainers.prompt(box)
    if not visible(box) or paused then return false end
    local q=box:FindFirstChild("Question",true)
    if not visible(q) or not q:IsA("TextLabel") then return false end
    local line=q.Text:upper():match("^%s*(.-)%s*$")
    local function unchanged()
        return not paused and visible(q) and q.Text:upper():match("^%s*(.-)%s*$")==line
    end
    if line=="SWAP ANIMON?" and inBattle() and (opt.battle or opt.swap) then
        local b=battleUI()
        local hp=at(b,"PlayerPanel","HPNumbers")
        local empty=recovery.empty(at(b,"MovePanel"))
        local swap=(hp and hp.Text:match("^%s*0%s*/")) or empty
        if empty then recovery.requestSwap() end
        say(swap and "Switching • fainted or out of PP" or "Keeping current Animon")
        click(at(box,swap and "YesButton" or "NoButton"),function() return unchanged() and inBattle() end)
        return true
    end
    local function boarding()
        return (trainers.on or trainers.wildSea()) and trainers.shore and trainers.shore==currentMap() and not inBattle()
            and player.Character and not player.Character:GetAttribute("Surfing")
    end
    if boarding() and (line=="SURF?" or line=="USE SURF?" or line=="WOULD YOU LIKE TO SURF?") then
        click(at(box,"YesButton"),function() return unchanged() and boarding() end)
        trainers.nextAt=os.clock()+3
        say("Waiting for Surf")
        return true
    end
    return false
end
function trainers.clickWater(map,water,root,point,precise)
    local cam=world.CurrentCamera
    if not cam or not supported or not virtual or not ready() or os.clock()<busyUntil then return false end
    if precise then
        local pt,on=cam:WorldToViewportPoint(point)
        if not on or pt.Z<=0 then return false end
        local pixel=Vector2.new(pt.X,pt.Y)
        local probe=at(game:GetService("ReplicatedStorage"),"SurfWaterAt")
        if not probe or not probe:IsA("BindableFunction") then return false end
        local ok,hit=pcall(function() return probe:Invoke(pixel) end)
        if not ok or typeof(hit)~="Vector3" then return false end
        local offset=hit-root.Position
        if Vector3.new(offset.X,0,offset.Z).Magnitude>25 or -offset.Y>25 then return false end
        busyUntil=os.clock()+.65
        return trainers.press(pixel,.07,"Surf")
    end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character,map.Surf.ShoreWalls,map.Surf.OceanBlockers}
    local targets={}
    if precise then
        table.insert(targets,point)
    else
        for _,dx in ipairs({0,-4,4,-8,8}) do
            for _,dz in ipairs({-8,-11,-14}) do
                table.insert(targets,Vector3.new(root.Position.X+dx,point.Y,root.Position.Z+dz))
            end
        end
    end
    for _,target in ipairs(targets) do
            local pt,on=cam:WorldToViewportPoint(target)
            if on and pt.Z>0 then
                local pixel=Vector2.new(pt.X,pt.Y)
                local ui=pixel-Gui:GetGuiInset()
                local blocked=false
                if panelShown and menuFrame and menuFrame.Visible then
                    local off=ui-menuFrame.AbsolutePosition
                    local size=menuFrame.AbsoluteSize
                    blocked=off.X>=0 and off.Y>=0 and off.X<size.X and off.Y<size.Y
                end
                for _,v in ipairs(pg:GetGuiObjectsAtPosition(ui.X,ui.Y)) do
                    if v.Active or v:IsA("GuiButton") then blocked=true; break end
                end
                local hit=not blocked and world:Raycast(cam.CFrame.Position,(target-cam.CFrame.Position)*1.2,params)
                local offset=hit and (hit.Position-root.Position)
                local inRange=offset and (precise and Vector3.new(offset.X,0,offset.Z).Magnitude<=25 and -offset.Y<=25 or not precise and offset.Magnitude<18)
                if hit and hit.Instance:IsDescendantOf(water) and inRange then
                    busyUntil=os.clock()+.65
                    local ok=trainers.press(pixel,.07,"Surf")
                if ok then return true end
                end
            end
    end
    return false
end
function trainers.wildSea()
    if not opt.farm or trainers.on or opt.fly or opt.sideQuest then return false end
    if opt.area=="Route 3" then return true end
    if opt.area~="Nearest" and opt.area~="Lock Area" then return false end
    return player:GetAttribute("CurrentMap")=="Map3(DawnIsland)" and (trainers.seaFarm or
        (player.Character and player.Character:GetAttribute("Surfing")==true))

end
function trainers.startSurf(map,root,h)
    if player.Character:GetAttribute("Surfing")==true then
        trainers.shore=nil
        trainers.shoreClick=nil
        trainers.shoreTries=0
        return true
    end
    local water=at(map,"Surf","OceanWater")
    if not water then say("Waiting for ocean"); trainers.nextAt=os.clock()+2; return false end
    trainers.shore=map
    trainers.sailing=nil
    local pending=trainers.shoreClick
    if pending then
        trainers.shoreClick=nil
        local detector=at(water,"ClickDetector")
        local dist=(root.Position-pending).Magnitude
        local attempt=trainers.shoreTries or 1
        local sent=false
        if attempt~=2 and detector and dist<=math.min(14,detector.MaxActivationDistance) then
            local ok,result=pcall(fireclickdetector,detector)
            sent=ok and result~=false
            if not sent then trainers.debug("Surf","detector","Water click failed • "..tostring(result),true) end
        end
        if sent or (dist<=18 and trainers.clickWater(map,water,root,pending)) then
            trainers.nextAt=os.clock()+7
            trainers.debug("Surf","water"..attempt,(sent and "Detector" or "Virtual click").." • waiting for Surf • "..attempt.."/3")
            say("Surf • waiting for water prompt")
            return false
        end
        trainers.debug("Surf","miss",string.format("Water click unavailable • %.1f studs",dist),true)
    end
    local n= trainers.shoreTries or 0
    if n>=3 then
        if not trainers.surfWarned then trainers.debug("Surf","timeout","Surf not confirmed after 3 attempts",true); trainers.surfWarned=true end
        say("Surf not confirmed • waiting for Surf or restart Auto NPC")
        trainers.nextAt=os.clock()+3
        return false
    end
    trainers.surfWarned=nil
    trainers.shoreTries=n+1
    trainers.nextAt=os.clock()+8
    local x=({-282,-305,-318})[n+1]
    local z=({103,97,95})[n+1]
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character,map.Surf.ShoreWalls,map.Surf.OceanBlockers}
    local land=world:Raycast(Vector3.new(x,25,z),Vector3.new(0,-25,0),params)
    local sea=world:Raycast(Vector3.new(x,25,z-15),Vector3.new(0,-25,0),params)
    if not land or not land.Instance.CanCollide or land.Normal.Y<.8 or not sea or not sea.Instance:IsDescendantOf(water) then
        say("Waiting for Route 3 shore"); return false
    end
    local pos=land.Position+Vector3.new(0,3,0)
    root.CFrame=CFrame.lookAt(pos,Vector3.new(x,pos.Y,z-15))
    root.AssemblyLinearVelocity=Vector3.zero
    h:MoveTo(sea.Position)
    trainers.shoreClick=sea.Position
    trainers.nextAt=os.clock()+1.1
    say("Entering Surf • "..(n+1).."/3")
    return false
end
-- Follow Route 3 in short steps. Never reposition an active surfer.
function trainers.sail(root,h,npc)
    local part=npc.HumanoidRootPart
    local dest=part.Position
    local here=root.Position
    local now=os.clock()
    local state=trainers.sailing
    if not state or state.npc~=npc then
        state={npc=npc,last=here,at=now}
        trainers.sailing=state
    end
    local distance=flat(here,dest)
    if distance<=9 then
        h:MoveTo(here)
        trainers.sailing=nil
        trainers.target,trainers.clicks=npc,0
        trainers.nextAt=now+.2
        return
    end
    if flat(here,state.last)>4 then state.last,state.at=here,now end
    if now-state.at>10 then
        state.aim=nil
        say("Surf stalled • move into open water")
        trainers.nextAt=now+1
        return
    end
    local aim=dest
    local route={{-400,0},{-570,-95},{-730,-180},{-840,-305},{-1150,-255},{-1430,-140},{-1650,-80},{-1940,-80},{-2210,55}}
    local direction=dest.X<here.X and 1 or -1
    for i=1,#route do
        local point=route[direction==1 and i or #route+1-i]
        if (here.X-point[1])*direction>20 and (point[1]-dest.X)*direction>35 then
            aim=Vector3.new(point[1],here.Y,point[2])
            break
        end
    end
    local boxes=trainers.encounterBoxes()
    if not state.routeGoal or flat(state.routeGoal,aim)>1 or not state.route
        or not trainers.encounterClear(here,state.route[state.routeStep] or aim,boxes) then
        state.route=trainers.encounterRoute(here,aim,boxes)
        state.routeStep=2
        state.routeGoal=aim
    end
    if not state.route then
        state.aim=nil
        trainers.nextAt=now+1
        say("Surf • no clear route around seaweed; waiting")
        return
    end
    while state.route[state.routeStep+1] and flat(here,state.route[state.routeStep])<3 do state.routeStep+=1 end
    aim=state.route[state.routeStep] or aim
    local delta=Vector3.new(aim.X-here.X,0,aim.Z-here.Z)
    state.aim=here+delta
    state.expires=now+.8
    trainers.nextAt=now+.3
    say("Surf • "..npc.Name.." • "..math.floor(distance).." studs")
end
function trainers.stopSurfDrive()
    local previous=trainers.surfDriven
    if previous and previous.Parent then previous.VectorVelocity=Vector3.zero end
    trainers.surfDriven=nil
end
function trainers.surfTravelSpeed(distance,wild)
    local speed=tonumber(opt.trainerSurfSpeed)
    if not speed or speed~=speed then speed=40 end
    local limit=wild and 28 or math.clamp(speed,16,60)
    local stopAt=wild and .5 or 1
    return math.min(limit,math.max(0,(distance-stopAt)*4))
end
connect(game:GetService("RunService").PreSimulation,function()
    local submarine=trainers.submarine and trainers.submarine.drive
    local wild=trainers.wildSea()
    local travelSurf=trainers.travelSurf and trainers.travelSurf.drive
    local state=travelSurf or submarine or (wild and trainers.weed or trainers.sailing)
    if not state or not state.aim or not active or paused or (travelling and not submarine and not travelSurf) or os.clock()>state.expires then trainers.stopSurfDrive();return end
    if travelSurf then
        if not travelling or player:GetAttribute("CurrentMap")~=trainers.travelSurf.map then trainers.stopSurfDrive();return end
    elseif submarine then
        if not trainers.submarine.leg or player:GetAttribute("CurrentMap")~="Map3(DawnIsland)" then trainers.stopSurfDrive();return end
    elseif wild then
        if not state.patch or not state.patch.Parent or recovery.pending or player:GetAttribute("CurrentMap")~="Map3(DawnIsland)" then trainers.stopSurfDrive();return end
    elseif not trainers.on or not state.npc.Parent or recovery.pending or player:GetAttribute("CurrentMap")~=trainers.zone then trainers.stopSurfDrive();return end
    local c=player.Character
    if not c or not c:GetAttribute("Surfing") or player:GetAttribute("InBattle") or player:GetAttribute("InCutscene")
        then trainers.stopSurfDrive();return end
    local root=at(c,"HumanoidRootPart")
    local velocity=at(root,"LinearVelocity")
    if not velocity or not at(root,"SurfAttachment") or root.Anchored or velocity.RelativeTo~=Enum.ActuatorRelativeTo.World then trainers.stopSurfDrive();return end
    trainers.surfDriven=velocity
    if not submarine and not travelSurf then
    if not wild and not trainers.encounterClear(root.Position,state.aim,trainers.encounterBoxes()) then
        velocity.VectorVelocity=Vector3.zero
        state.aim=nil;state.route=nil
        return
    end
    end
    local offset=state.aim-root.Position
    local flatDelta=Vector3.new(offset.X,0,offset.Z)
    local dist=flatDelta.Magnitude
    velocity.VectorVelocity=dist>0 and flatDelta.Unit*trainers.surfTravelSpeed(dist,wild) or Vector3.zero
end)
function trainers.noteResponse(stage)
    local npc=trainers.target
    if not npc or not npc.Parent then return end
    local key=npc:GetFullName()
    if not trainers.seen[key] then
        trainers.seen[key]=true
        trainers.debug("NPC","reply"..key,npc.Name.." • "..stage)
    end
end
function trainers.screenHit(npc,hit)
    local cam=world.CurrentCamera
    if not cam or not supported or not virtual then return false,"virtual input unavailable" end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character}
    for _,part in ipairs({hit,npc:FindFirstChild("Head"),npc.HumanoidRootPart}) do
        local pt,on=cam:WorldToViewportPoint(part.Position)
        if on and pt.Z>0 then
            local pixel=Vector2.new(pt.X,pt.Y)
            local ui=pixel-Gui:GetGuiInset()
            local blocked=false
            if panelShown and menuFrame and menuFrame.Visible then
                local d=ui-menuFrame.AbsolutePosition
                blocked=d.X>=0 and d.Y>=0 and d.X<menuFrame.AbsoluteSize.X and d.Y<menuFrame.AbsoluteSize.Y
            end
            for _,obj in ipairs(pg:GetGuiObjectsAtPosition(ui.X,ui.Y)) do
                if obj.Active or obj:IsA("GuiButton") then blocked=true; break end
            end
            local ray=not blocked and world:Raycast(cam.CFrame.Position,(part.Position-cam.CFrame.Position)*1.05,params)
            if ray and ray.Instance:IsDescendantOf(npc) and trainers.target==npc and not inBattle() then
                busyUntil=os.clock()+.75
                return trainers.press(pixel,.07,"NPC "..npc.Name),"virtual press failed"
            end
        end
    end
    return false,"NPC off screen or covered • face the trainer and clear the menu"
end
function trainers.trainerDelay(normal,fast)
    return opt.fastTrainerCycle and fast or normal
end
function trainers.interact(npc,detector,hit,dist)
    local attempt=trainers.clicks+1
    local prefix=("%s • %.1f/%.1f studs • attempt %d/3 • "):format(npc.Name,dist,detector.MaxActivationDistance,attempt)
    if not ready() or os.clock()<busyUntil or trainers.pressing or UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton1) then
        trainers.debug("NPC","busy",prefix.."waiting for input",true)
        trainers.nextAt=os.clock()+.5
        return
    end
    trainers.clicks=attempt
    trainers.nextAt=os.clock()+trainers.trainerDelay(4,1.2)
    local ok,result,method
    if attempt<=2 then
        method="ClickDetector (single argument)"
        ok,result=pcall(function() return fireclickdetector(detector) end)
    else
        method="visible NPC"
        ok,result=trainers.screenHit(npc,hit)
    end
    if not ok or result==false then
        trainers.debug("NPC","fail"..attempt,prefix..method.." failed • "..tostring(result),true)
        trainers.nextAt=os.clock()+1
    else
        trainers.debug("NPC","try"..attempt,prefix..method.." • waiting for dialogue or battle")
    end
    say("Talking to "..npc.Name.." • "..attempt.."/3")
end
trainers.retryNPC=setmetatable({},{__mode="k"})
function trainers.step(root,h)
    halt()
    local now=os.clock()
    local map=currentMap()
    if not map or root.Anchored or h.WalkSpeed<=0 or player:GetAttribute("InCutscene") or player:GetAttribute("InRaid") then
        halt()
        trainers.debug("NPC","blockedStep","Step blocked: map="..tostring(map and map.Name)..", anchored="..tostring(root.Anchored)..", ws="..tostring(h.WalkSpeed)..", cutscene="..tostring(player:GetAttribute("InCutscene"))..", raid="..tostring(player:GetAttribute("InRaid")),true)
        trainers.nextAt=now+2
        return
    end
    if opt.fly then trainers.stop();say("Auto NPC stopped • Fly enabled");return end
    if map.Name~=trainers.zone then
        if trainers.npcHome then say("Auto NPC • waiting to return to "..trainers.zone);return end
        trainers.stop();say("Auto NPC stopped • map changed");return
    end
    if now<trainers.nextAt then return end
    if #trainers.groups(map)==0 then halt();say("Waiting for trainers"); trainers.nextAt=now+3; return end
    local npc=trainers.target
    if npc and npc:GetAttribute("Swimming") and not player.Character:GetAttribute("Surfing") then
        trainers.seen[npc:GetFullName()]=nil
        trainers.target=nil
        trainers.nextAt=now+2
        return
    end
    if npc then
        local detector=npc:FindFirstChildWhichIsA("ClickDetector",true)
        if trainers.belongs(map,npc) and detector and npc:FindFirstChild("HumanoidRootPart") then
            local hit=detector.Parent:IsA("BasePart") and detector.Parent or npc.HumanoidRootPart
            local dist=(root.Position-hit.Position).Magnitude
            if trainers.seen[npc:GetFullName()] then
                trainers.target=nil
                return
            end
            if detector.MaxActivationDistance>0 and dist<=detector.MaxActivationDistance and trainers.clicks<3 then
                halt()
                trainers.interact(npc,detector,hit,dist)
                return
            end
            trainers.retryNPC[npc]=now+8
            trainers.debug("NPC","miss"..npc.Name,("%s • no response after %d attempts • %.1f/%.1f studs • retry in 8s"):format(npc.Name,trainers.clicks,dist,detector.MaxActivationDistance),true)
        else
            trainers.debug("NPC","lost","Trainer, root or ClickDetector missing • "..npc.Name,true)
        end
        trainers.target=nil
    end
    local best,distance,retry
    for _,v in ipairs(trainers.list(map)) do
        if table.find(opt.npcChoices[map.Name] or {},trainers.label(v)) and not trainers.seen[v:GetFullName()] then
            local part=v:FindFirstChild("HumanoidRootPart")
            local detector=v:FindFirstChildWhichIsA("ClickDetector",true)
            if part and detector and detector.MaxActivationDistance>0 then
                local d=(part.Position-root.Position).Magnitude
                if (trainers.retryNPC[v] or 0)>now then retry=true
                elseif not distance or d<distance then best,distance=v,d end
            end
        end
    end
    if not best then
        halt()
        if retry then say("NPC • waiting to retry"); trainers.nextAt=now+1; return end
        if not next(trainers.seen) then
            say("No available trainers • retrying in 5s")
            trainers.nextAt=now+5
            return
        end
        if opt.repeatNPC then
            trainers.seen={}
            trainers.nextAt=now+opt.npcDelay
            say("NPC • scanning again in "..opt.npcDelay.."s")
        else
            trainers.stop()
            say("Trainer round complete")
        end
        return
    end
    local sea=best:GetAttribute("Swimming")==true and best:FindFirstAncestor("Section(Route3)")
    if sea then
        halt()
        if trainers.startSurf(map,root,h) then trainers.sail(root,h,best) end
        return
    end
    trainers.nextAt=now+trainers.trainerDelay(1.5,.3)
    local part=best.HumanoidRootPart
    local pos=(part.CFrame*CFrame.new(0,0,-4)).Position
    local params=RaycastParams.new()
    params.FilterDescendantsInstances={player.Character,best}
    params.RespectCanCollide=true
    local ground=world:Raycast(pos+Vector3.new(0,2,0),Vector3.new(0,-10,0),params)
    if not ground or ground.Normal.Y<0.6 then halt();trainers.retryNPC[best]=now+8; trainers.debug("NPC","ground"..best.Name,"No safe ground • "..best.Name,true); return end
    local stand=ground.Position+Vector3.new(0,3,0)
    trainers.target,trainers.clicks=best,0
    root.CFrame=CFrame.lookAt(stand,Vector3.new(part.Position.X,stand.Y,part.Position.Z))
    root.AssemblyLinearVelocity=Vector3.zero
    say("Approaching trainer • "..best.Name)
end
function trainers.weedStep(root,h)
    halt()
    if not map or map.Name~="Map3(DawnIsland)" then say("Route 3 • travel to Dawn Island first"); return end
    local now=os.clock()
    if player:GetAttribute("InCutscene") or root.Anchored then return end
    trainers.seaFarm=true
    if not player.Character:GetAttribute("Surfing") then
        trainers.weed=nil
        if now>=trainers.nextAt then trainers.startSurf(map,root,h) end
        return
    end
    trainers.startSurf(map,root,h)
    local pos=root.Position
    local state=trainers.weed
    if not state then state={}; trainers.weed=state end
    local patch=state.patch
    if patch and (not patch:IsDescendantOf(map) or now>state.deadline or flat(state.aim or where(patch),pos)<3) then
        if patch.Parent and flat(where(patch),pos)<3 then state.center=state.center or where(patch) end
        state.previous=patch
        state.patch=nil
        state.aim=nil
    end
    if not state.patch then
        local closest=math.huge
        for obj,area in pairs(bushes) do
            if area=="Route 3" and obj:IsDescendantOf(map) and obj~=state.previous then
                local pt=where(obj)
                local dist=flat(pt,pos)
                if dist<closest and (not state.center or flat(pt,state.center)<=opt.range) then
                    closest=dist
                    state.patch=obj
                end
            end
        end
        if not state.patch and state.previous and state.previous:IsDescendantOf(map) then
            state.patch=state.previous
            state.sign=-(state.sign or 1)
        else state.sign=nil end
        if not state.patch then say("Waiting for Route 3 seaweed"); return end
        state.deadline=now+math.max(9,closest<math.huge and closest/15+5 or 9)
    end
    local target=where(state.patch)
    if state.sign then target=target+Vector3.new(state.sign*5,0,0) end
    state.aim=target
    state.expires=now+.8
    say("Route 3 • seaweed • "..math.floor(flat(pos,target)).." studs")
end
function trainers.caveStep(root,h)
    if map.Name~="Map1(Route1Cave)" then halt(); say("Enter Sukuna Cave first"); return end
    local now=os.clock()
    local state=trainers.caveState
    if not state or state.map~=map or state.area~=opt.area then
        halt()
        state={map=map,area=opt.area,nextAt=0,attempts=0}
        trainers.caveState=state
    end
    local pos=root.Position
    local patch,dist=nil,math.huge
    for obj,area in pairs(bushes) do
        if area==opt.area and obj:IsDescendantOf(map) then
            local d=(where(obj)-pos).Magnitude
            if d<dist then patch,dist=obj,d end
        end
    end
    if not patch then
        halt()
        say("Loading "..opt.area)
        trainers.debug("Cave","loading"..opt.area,"Waiting for encounter patch • "..opt.area,true)
        return
    end
    local cf,size
    if patch:IsA("BasePart") then cf,size=patch.CFrame,patch.Size
    elseif patch:IsA("Model") then cf,size=patch:GetBoundingBox()
    else halt(); return end
    local params=RaycastParams.new()
    params.RespectCanCollide=true
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character,patch}
    local function ground(offset)
        local p=cf:PointToWorldSpace(offset)
        local hit=world:Raycast(p+Vector3.new(0,7,0),Vector3.new(0,-21,0),params)
        if hit and hit.Normal.Y>.6 then return hit.Position end
    end
    local center=ground(Vector3.zero)
    if not center then halt(); say("Waiting for ground • "..opt.area); return end
    local radius=math.min(opt.range,12,math.min(size.X,size.Z)*.32)
    local rel=cf:PointToObjectSpace(pos)
    if math.abs(rel.X)>size.X*.5 or math.abs(rel.Z)>size.Z*.5 or math.abs(center.Y-pos.Y)>10 then
        halt()
        if now<state.nextAt or player:GetAttribute("InCutscene") or player:GetAttribute("InIndoorArea") then return end
        if state.attempts>=3 then
            trainers.debug("Cave","return","Position not confirmed • "..opt.area.." • retry in 20s",true)
            state.attempts,state.nextAt=0,now+20
            return
        end
        state.attempts=state.attempts+1
        state.nextAt=now+4
        state.aim=nil
        player.Character:PivotTo(CFrame.new(center+Vector3.new(0,3,0)))
        say("Returning to "..opt.area)
        return
    end
    state.attempts=0
    state.confirmed=player.Character:GetPivot()
    if state.patch==patch and state.detour and goal==state.detour then
        if flat(pos,state.detour)>2 and now<state.detourUntil then
            say("Wild • cave detour • "..opt.area)
            return
        end
        halt()
    end
    state.detour=nil
    if state.patch~=patch or not goal or goal~=state.aim then
        state.patch,state.aim,state.angle=patch,nil,math.atan2(rel.Z,rel.X)
        state.direction,state.scale=1,1
    end
    local reach=math.min(radius*.35,math.clamp(h.WalkSpeed*.09,1.2,3))
    if state.aim then
        local distance=flat(pos,state.aim)
        if distance<=reach then
            state.aim=nil
            state.scale=math.min(1,state.scale+.05)
        elseif distance<state.best-.35 then
            state.best,state.progress=distance,now
        elseif now-state.progress>.65 then
            state.aim=nil
            state.direction=-state.direction
            state.scale=math.max(.5,state.scale*.75)
        end
    end
    if not state.aim then
        if now<(state.retryAt or 0) then return end
        local fallback
        local function clear(target)
            if not target or flat(pos,target)<=reach or math.abs(target.Y-center.Y)>3 then return false end
            fallback=fallback or target
            local delta=target+Vector3.new(0,pos.Y-center.Y,0)-pos
            return not world:Blockcast(CFrame.new(pos),Vector3.new(3,3,3),delta,params)
        end
        local phase=state.phase or 0
        for attempt=1,16 do
            local direction=attempt%2==1 and state.direction or -state.direction
            local scale=attempt<=8 and state.scale or math.max(.5,state.scale*.55)
            local angle=state.angle+phase+direction*(math.floor((attempt-1)%8/2)+1)*math.pi/4
            if attempt%8==0 then angle=state.angle+phase end
            local target=ground(Vector3.new(math.cos(angle),0,math.sin(angle))*radius*scale)
            if clear(target) then
                state.angle,state.direction,state.scale,state.aim=angle,direction,scale,target
                break
            end
        end
        if not state.aim and clear(center) then state.aim=center end
        if not state.aim then
            halt()
            state.phase=(phase+math.pi/8)%(2*math.pi)
            state.retryAt=now+.4
            if fallback then
                state.detour,state.detourUntil=fallback,now+2.5
                say("Wild • finding cave route • "..opt.area)
                go(root,h,fallback,function() state.detour=nil end)
                return
            end
            say("Wild • checking clear ground • "..opt.area)
            return
        end
        state.phase=nil
        state.best,state.progress=flat(pos,state.aim),now
        -- Switch directly between checked legs without stopping to compute a path.
        serial+=1
        route,planning,issued=nil,false,nil
        goal,lastPos,lastProgress=state.aim,pos,now
    end
    say("Wild • "..opt.area)
    drivePath(root,h,now)
end
local function navigate(root,h,questArea)
    updateMap()
    if not map then halt(); say("Waiting for map"); return end
    if trainers.wildSea() and not questArea then trainers.weedStep(root,h); return end
    local pos=root.Position
    if opt.collect and not questArea then
        local best,part,pick,object=opt.radius,nil,nil,nil
        local now=os.clock()
        for obj,entry in pairs(items) do
            local x,q=entry.ClickDetector,entry.ProximityPrompt
            if not obj:IsDescendantOf(map) then items[obj]=nil
            elseif now>(tries[obj] or 0) and not obj:FindFirstAncestor("Rooms") and not obj:FindFirstAncestor("BattleScenes") then
                if not x or not x:IsDescendantOf(obj) or x.MaxActivationDistance<=0 then x=q and q.Enabled and q or nil end
                if x and x:IsDescendantOf(obj) and x.MaxActivationDistance>0 then
                    local dst=where(x.Parent) or where(obj)
                    local d=dst and (dst-pos).Magnitude
                    if d and d<=best and math.abs(dst.Y-pos.Y)<12 then best,part,pick,object=d,dst,x,obj end
                end
            end
        end
        if pick then
            if pickupTarget~=object then pickupTarget,pickupUntil=object,now+math.max(6,best/math.max(h.WalkSpeed,1)*2+3) end
            local function skipItem() tries[object]=os.clock()+10; pickupTarget=nil end
            if now>pickupUntil then skipItem(); halt(); return end
            say("Collecting "..object.Name.." • "..math.floor(best).." studs")
            if best>math.min(5,pick.MaxActivationDistance) then go(root,h,part,skipItem) else
                halt()
                skipItem()
                if pick:IsA("ClickDetector") then
                    local ok,err=pcall(fireclickdetector,pick)
                    if not ok then warn("[Aqua Item] "..tostring(err)) end
                elseif pick.Enabled then
                    pick:InputHoldBegin()
                    task.delay(pick.HoldDuration+.08,function() if pick.Parent then pick:InputHoldEnd() end end)
                end
            end
            return
        end
    end
    if pickupTarget then pickupTarget=nil; halt() end
    if not opt.farm and not questArea then halt(); say("Waiting for battle or items"); return end
    if not questArea and trainers.caveSelected() then trainers.caveStep(root,h); return end
    local searchArea=questArea or opt.area
    if anchor and math.abs(anchor.Y-pos.Y)>60 then anchor,bush,avoid,lockedArea=nil,nil,nil,nil end
    anchor=anchor or pos
    if bush and questArea and bushes[bush]~=questArea then bush=nil end
    if bush and (not bush:IsDescendantOf(map) or os.clock()>stuckAt or (flat(where(bush),pos)<3.5 and math.abs(where(bush).Y-pos.Y)<6)) then
        avoid,bush=bush,nil
    end
    if not bush then
        local best=math.huge
        local velocity=root.AssemblyLinearVelocity*Vector3.new(1,0,1)
        local forward=velocity.Magnitude>2 and velocity.Unit or Vector3.zero
        for obj,area in pairs(bushes) do
            if not obj:IsDescendantOf(map) then bushes[obj]=nil
            elseif (searchArea=="Nearest" or searchArea=="Lock Area" or area==searchArea) and (questArea or not lockedArea or area==lockedArea) and (questArea or (where(obj)-anchor).Magnitude<=opt.range) then
                local d=flat(where(obj),pos)
                if obj~=avoid and d>=4 and os.clock()>(tries[obj] or 0) and math.abs(where(obj).Y-pos.Y)<20 then
                    local direction=(where(obj)-pos)*Vector3.new(1,0,1)/d
                    local score=d+math.max(0,14-d)*3+18*(1-forward:Dot(direction))
                    if score<best then best,bush=score,obj end
                end
            end
        end
        stuckAt=os.clock()+math.max(12,best/math.max(h.WalkSpeed,1)*2+4)
    end
    if not bush then halt(); avoid=nil; say("No encounters within range"); return end
    if searchArea=="Lock Area" then lockedArea=bushes[bush] end
    say("Wild • "..bushes[bush])
    local selectedPatch=bush
    local dst=where(bush)
    if bushes[bush]=="Shibuya Sewers" then
        local params=RaycastParams.new()
        params.RespectCanCollide=true
        params.FilterDescendantsInstances={player.Character,bush}
        local floor=world:Raycast(dst+Vector3.new(0,4,0),Vector3.new(0,-12,0),params)
        if floor then dst=floor.Position end
    end
    go(root,h,dst,function()
        tries[selectedPatch]=os.clock()+8
        if bush==selectedPatch then bush=nil end
    end)
end

local savedSpeed,savedHum,collisions,drive,attach=nil,nil,{},nil,nil
local function restoreMove()
    if savedHum and savedHum.Parent then savedHum.WalkSpeed=savedSpeed end
    savedSpeed,savedHum=nil,nil
    for v,old in pairs(collisions) do if v.Parent then v.CanCollide=old end end
    collisions={}
    if drive then drive:Destroy(); drive=nil end
    if attach then attach:Destroy(); attach=nil end
end
local function movement()
    if recovery.running or (trainers.pawn and trainers.pawn.busy) then
        restoreMove()
        local _,h=rig()
        if h and h.WalkSpeed>16 then h.WalkSpeed=16 end
        return
    end
    if not (opt.fly or opt.noclip or opt.speed or savedHum or drive or next(collisions)) then return end
    local root,h=rig()
    if not root or not h or not ready() or inBattle() or h.Health<=0 then restoreMove(); return end
    if savedHum and (h~=savedHum or not opt.speed) or drive and (drive.Parent~=root or not opt.fly) or next(collisions) and not opt.noclip then restoreMove() end
    if opt.speed then
        if not savedHum then savedHum,savedSpeed=h,h.WalkSpeed end
        if h.WalkSpeed~=opt.walk then h.WalkSpeed=opt.walk end
    end
    if opt.noclip then
        for _,v in ipairs(root.Parent:GetChildren()) do
            if v:IsA("BasePart") and v.CanCollide then
                collisions[v]=true
                v.CanCollide=false
            end
        end
    end
    if opt.fly then
        if not drive then
            attach=Instance.new("Attachment")
            attach.Parent=root
            drive=Instance.new("LinearVelocity")
            drive.Attachment0=attach
            drive.MaxForce=math.max(1e4,root.AssemblyMass*world.Gravity*4)
            drive.VectorVelocity=Vector3.zero
            drive.Parent=root
        end
        local function key(k) return UIS:IsKeyDown(k) and 1 or 0 end
        local cam=world.CurrentCamera.CFrame
        local dir=cam.LookVector*(key(Enum.KeyCode.W)-key(Enum.KeyCode.S))+cam.RightVector*(key(Enum.KeyCode.D)-key(Enum.KeyCode.A))+Vector3.yAxis*(key(Enum.KeyCode.Space)-key(Enum.KeyCode.LeftControl))
        drive.VectorVelocity=dir/math.max(dir.Magnitude,1)*opt.air
    end
end
local palette={["Mint"]=Color3.fromRGB(86,241,198),["Gold"]=Color3.fromRGB(255,214,92),["Pink"]=Color3.fromRGB(255,143,189),["Blue"]=Color3.fromRGB(114,183,255)}
local labels={}
local function clearTag(p)
    local t=labels[p]
    if t then t.gui:Destroy(); t.outline:Destroy(); labels[p]=nil end
end
local function showPlayers(root)
    for p in pairs(labels) do if not root or not opt.esp or paused or not p.Parent or not p.Character then clearTag(p) end end
    if not root or not opt.esp or paused then return end
    for _,p in ipairs(Players:GetPlayers()) do
        if p~=player then
            local c=p.Character
            local part=at(c,"Head")
            local h=at(c,"Humanoid")
            local d=part and (part.Position-root.Position).Magnitude or math.huge
            if d>opt.limit then clearTag(p) else
                local t=labels[p]
                if not t or t.gui.Adornee~=part then
                    clearTag(p)
                    local gui=Instance.new("BillboardGui")
                    gui.Name="AquaName"
                    gui.Adornee=part
                    gui.Size=UDim2.fromOffset(285,32)
                    gui.StudsOffset=Vector3.new(0,2.8,0)
                    gui.AlwaysOnTop=true
                    gui.Parent=pg
                    local label=Instance.new("TextLabel")
                    label.BackgroundTransparency=1
                    label.Size=UDim2.fromScale(1,1)
                    label.Font=Enum.Font.GothamBold
                    label.TextSize=14
                    label.TextStrokeTransparency=0.25
                    label.Parent=gui
                    local line=Instance.new("Highlight")
                    line.Adornee=c
                    line.FillTransparency=0.92
                    line.DepthMode=Enum.HighlightDepthMode.AlwaysOnTop
                    line.Parent=c
                    t={gui=gui,txt=label,outline=line}
                    labels[p]=t
                end
                local fields={}
                if opt.names then table.insert(fields,p.DisplayName) end
                if opt.health and h then table.insert(fields,math.ceil(h.Health).." HP") end
                if opt.dist then table.insert(fields,math.floor(d).." st") end
                local color=opt.custom or palette[opt.color]
                t.txt.Text=table.concat(fields,"  •  ")
                t.txt.TextColor3=color
                t.outline.OutlineColor=color
                t.outline.FillColor=color
            end
        end
    end
end
local beforeCap,appliedCap,hidden=nil,nil,false
local function performance(reset)
    local back=not isrbxactive()
    local on=not reset and not paused
    local cap=on and ((back and opt.background and math.max(opt.bgfps,(trainers.on or opt.farm or opt.battle) and 20 or 5)) or (opt.cap and opt.fps)) or nil
    if cap~=appliedCap then
        if beforeCap==nil then beforeCap=getfpscap() end
        if cap then setfpscap(cap) else setfpscap(beforeCap); beforeCap=nil end
        appliedCap=cap
    end
    local off=on and opt.hide3d and back and not (trainers.on or opt.battle or opt.farm)
    if off~=hidden then
        local ok=pcall(function() Run:Set3dRenderingEnabled(not off) end)
        if ok then hidden=off else opt.hide3d=false; say("3D control unavailable") end
    end
end

local env=getgenv()
local old=env.AquaAnimonClose
local resumeTrainer=false
if old and type(env.AquaAnimonStatus)=="function" then
    local ok,last=pcall(env.AquaAnimonStatus)
    resumeTrainer=ok and last and last.npc and not last.paused
end
if type(old)=="function" then pcall(old) end
local damageLabels=setmetatable({}, {__mode="k"})
local specialMoves={}
for id in string.gmatch("AirPunch,FireArrow,WorldCuttingSlash,DismantleCross,FallingLights,Fuga,SpiderWeb,MalevolentShrine,FrozenDeath,SlashVoid,RiftSlashes,Shadowstorm,PortalHit,DimensionCuts,OrbsOfDarkness,AtomicPortal,KitchenSlicer,TripleLife,AetherShot,SoulArrows,ArcBolt,CruelSun,SolarExplosion,TimeStopGear,SpiralShurikenGear,GiganticRoar,GiganticMeteor,PsychicBlast,YellowExplosion,EraserShotVolley,GetsugaRequiem,ElThor,ElTora,ElRaigo,JudgementCut,AbyssalExcalibur,CrimsonBarrage,SoulSnatcher,CosmicNuke,Kamehameha,CellBarrier,CelestialBeam,HeavensBolt,PiercingBlood,JudgementVoidSlash,DivineRoar,Rasengan,ReversalRed1,RasenganCombo,MeteorStrike,AngryKamehameha,SpiritShot,FoxSummon,FoxRoar,CurseQueenCalamity,DuskCannon,UmbralBomb,UmbraVolley,MoonFang,CrossFang,DreadCannon,BlackMoonFang,RecoilBlast,AbyssMaw,StormBrand,OozeBeam,BlazeShot,PyreEruption,MindWallCrush,RepulseWave,MeteorRain,StringCage,MirrorVolley,Surf,RimuruVortex,RimuruLightning,RimuruGluttony,TripleShot,DirectPull,BloodShower,Supernova,DismantleTechnique,CollateralStream,CursedElectricalCurrent,NailBullet,AtomicRadiation,SphereOfDestruction,CataclysmicOrb,DestroyersWrath,Hakai,KiBlast,GodKamehameha,UniversalSpiritBomb,CutsceneLordBills,CutsceneSaiyan,CutsceneBlackSwordsmanArmor,CutsceneBlackSwordsmanStrike,CutsceneSoulReaper,CutsceneSoulReaperBankai,Cutscene01,Cutscene02,Cutscene03,Cutscene04,CutsceneEnragedEsper,CutsceneDevilSwordsman,Cutscene05,CutsceneKingOfCurses,CutsceneHawkEyes,Cutscene06,Cutscene07,Cutscene08,Cutscene09,Cutscene10,Cutscene11,Cutscene12,Cutscene13,Cutscene14,Cutscene15,CutsceneLightAdmiral,CutsceneKingOfCurses2,Cutscene16,CutsceneRestlessGambler,CutsceneLawyer,Cutscene17,Cutscene18,Cutscene19,Cutscene20,Cutscene21,Cutscene22,Cutscene23,Cutscene24,Cutscene25,Cutscene26,Cutscene27,Cutscene28,CutsceneSoulReaper2,Cutscene29,Cutscene30,Cutscene31,Cutscene32,Cutscene33,Cutscene34,Cutscene35,Cutscene36,Cutscene37,Cutscene38,Cutscene39,Cutscene40,UchihaMight,ItoItoBarrage,ItoItoClash,GravitionAttack,StrongPunch,MageBlast,MageBlast2,MageSpike,MageTornado,MarineShot,MarineBarrage,SpiderAcid,SpiderWebShot,DemonKingLava,DemonKingMeteor,DemonKingRoar,CurseSpit,CurseBlast,CoyotePistolGear,HakaiGear,HollowPurpleGear,CutsceneExplosionGear,CutsceneHakiGear,FullPowerKamehameha,IceForm","[^,]+") do specialMoves[id]=true end
local typeIcons={Air="79483558907638",Dark="88147736516014",Demon="111087426444874",Dragon="104519483308971",Electric="103119584110113",Fighting="128226159489576",Fire="76572390654306",Ground="130569807304194",Ice="134896520755004",Leaf="110251585006823",Light="133525458711681",Normal="89962051438076",Power="129180709907244",Psychic="130256126834577",Shadow="128610041160515",Summon="72238382321921",Water="122293559553940",Weapon="77617206390189"}
local function drawerStat(panel,index)
    local strip=at(panel,"DrawerStripClip","Strip")
    local frame=strip and strip:FindFirstChild("Value"..index,true)
    if not frame then return nil end
    local glyphs={}
    for _,icon in ipairs(frame:GetDescendants()) do
        if icon:IsA("ImageLabel") and icon.Visible then
            if not icon.Image:find("125556263208319",1,true) then return nil end
            local digit=digitOffsets[icon.ImageRectOffset.X..","..icon.ImageRectOffset.Y]
            if not digit then return nil end
            table.insert(glyphs,{x=icon.AbsolutePosition.X,digit=digit})
        elseif icon:IsA("TextLabel") and icon.Visible and icon.Text~="" then
            return tonumber(icon.Text:match("^%s*(%d+)%s*$"))
        end
    end
    table.sort(glyphs,function(a,b) return a.x<b.x end)
    local digits={}
    for i,glyph in ipairs(glyphs) do
        if i>1 and glyphs[i-1].x==glyph.x then return nil end
        digits[i]=glyph.digit
    end
    return tonumber(table.concat(digits))
end
local function matchesType(panel,moveType)
    local iconId=typeIcons[tostring(moveType)]
    if not iconId then return false end
    for i=1,2 do
        local pin=at(panel,"TypePin"..i)
        if pin and pin.Visible then
            for _,icon in ipairs(pin:GetDescendants()) do
                if icon:IsA("ImageLabel") and icon.Image:find(iconId,1,true) then return true end
            end
        end
    end
    return false
end
local baseStats={
    ["Rubber Boy"]={65,40,35,45},
    ["Ramen Boy"]={40,45,65,50},
    ["Soul Boy"]={65,50,35,45},
    ["Space Detective"]={80,70,35,58},
    ["Blood Manipulator"]={40,50,60,45},
    ["Blood Brother"]={55,80,95,80},
    ["Shadow Sorcerer"]={50,42,50,42},
    ["Shikigami Sorcerer"]={82,60,82,58},
    ["Saiyan Kid"]={85,50,40,50},
    ["Saiyan"]={102,60,51,61},
    ["Dark Saiyan"]={135,80,70,80},
    ["Saiyan Luz"]={135,80,70,80},
    ["Saiyan Azul"]={135,80,70,80},
    ["Saiyan Rojo"]={135,80,70,80},
    ["Saiyan Primal"]={136,82,73,82},
    ["Cursed Hammer"]={40,35,85,50},
    ["Puppet Manipulator"]={40,60,50,55},
    ["Restricted Robot"]={56,82,72,75},
    ["Teen Vessel"]={62,43,30,40},
    ["Lucky Coward"]={50,35,40,35},
    ["Soul Manipulator"]={45,40,70,50},
    ["Ramen Teen"]={66,66,102,70},
    ["Soul Transfigurator"]={70,60,98,74},
    ["Soul Reaper"]={100,72,54,66},
    ["Mastered Puppet"]={72,100,95,93},
    ["Panda"]={90,75,40,60},
    ["Adminmon"]={150,150,150,150},
    ["Lightning Warrior"]={68,40,58,42},
    ["Brother"]={65,50,35,40},
    ["Jacked Brother"]={95,70,45,55},
    ["6 Eyed Prodigy"]={50,48,72,55},
    ["The Honored One"]={62,62,100,72},
    ["The Strongest"]={80,85,135,100},
    ["Star Sorcerer"]={40,48,80,55},
    ["Nova Sorcerer"]={50,65,110,83},
    ["Lucky Normie"]={54,50,54,50},
    ["Divine General"]={110,90,85,80},
    ["True Vessel"]={88,58,42,55},
    ["Traumatized Vessel"]={115,74,55,70},
    ["True Brother"]={125,90,55,70},
    ["Soul Mugetsu"]={120,80,66,76},
    ["Fire Spirit"]={55,65,110,78},
    ["Weak Student"]={50,44,70,55},
    ["Cursed Student"]={68,61,98,73},
    ["Rubber Boy (Cog 2)"]={97,60,51,66},
    ["Rubber King"]={120,70,60,74},
    ["Cursed King"]={80,55,75,55},
    ["Star Student"]={60,81,121,101},
    ["Ratio Teacher"]={45,48,62,50},
    ["Overtime Teacher"]={68,64,90,66},
    ["Lawyer"]={55,52,50,52},
    ["Blood Commander"]={115,90,60,75},
    ["Ant King"]={125,80,85,80},
    ["Lightning Beast"]={96,56,77,61},
    ["Ramen Sage"]={72,76,120,84},
    ["Sorcerer Killer"]={120,70,35,52},
    ["Spirit Manipulator"]={40,52,75,60},
    ["Possessed Manipulator"]={50,75,110,90},
    ["Immortal Being"]={60,100,105,110},
    ["Restricted Sorcerer"]={75,65,15,50},
    ["Heavenly Sorcerer"]={115,90,20,70},
    ["King of Curses"]={124,81,115,77},
    ["Light Lawyer"]={83,73,73,79},
    ["Jane Juliet"]={60,60,75,60},
    ["Corrupted Tyrant"]={90,95,125,100},
    ["Gambler"]={75,55,40,50},
    ["Lucky Gambler"]={100,75,60,65},
    ["Restless Gambler"]={118,84,70,75},
    ["War Chief"]={117,95,78,89},
    ["Beast Titan"]={145,115,95,105},
    ["Lord Bills"]={123,96,133,96},
    ["Pirate Hunter"]={100,65,35,60},
    ["Navigator"]={40,50,75,55},
    ["Dead Musician"]={65,95,60,90},
    ["Hawk Eyes"]={120,70,45,65},
    ["Flame Emperor"]={60,65,100,70},
    ["Longnose"]={55,50,60,45},
    ["Master Navigator"]={45,60,100,65},
    ["Sogeking"]={65,60,90,60},
    ["Larp God"]={75,75,115,75},
    ["Kid Esper"]={58,70,111,81},
    ["Enraged Esper"]={91,87,137,96},
    ["The Digger"]={75,55,40,45},
    ["Starbound Digger"]={115,85,60,75},
    ["Tengen Toppa"]={137,103,84,94},
    ["Goliath"]={100,85,35,65},
    ["Goliath Monarch"]={130,115,45,85},
    ["King of Dragons"]={100,65,75,65},
    ["Monarch of Destruction"]={135,90,80,85},
    ["China's Strongest"]={120,85,60,75},
    ["Beast King"]={100,75,85,70},
    ["Adaptability Genius"]={70,60,75,63},
    ["The Egoist"]={88,70,92,73},
    ["The King"]={70,45,40,40},
    ["King of the Field"]={100,65,55,60},
    ["Lazy Genius"]={70,55,80,60},
    ["Soccer Devil"]={80,50,70,50},
    ["Zombie Player"]={70,70,55,60},
    ["Sandal-Hat"]={55,50,65,55},
    ["Mr. Hat-Clogs"]={90,70,105,75},
    ["Last Great Mage"]={45,65,115,90},
    ["Big Green"]={90,95,80,80},
    ["Cutty Flam"]={85,80,80,65},
    ["General Flam"]={110,100,110,70},
    ["Sea Knight"]={95,90,50,80},
    ["Fire Fist"]={110,65,85,65},
    ["Red-Haired"]={135,90,80,90},
    ["Dead Rockstar"]={85,105,80,105},
    ["Mountain Tyrant"]={95,110,65,70},
    ["Nightbeard"]={115,85,100,80},
    ["Ice Admiral"]={95,105,115,100},
    ["Magma Admiral"]={130,100,100,90},
    ["Light Admiral"]={110,80,110,80},
    ["Lord of the Sea"]={135,100,85,95},
    ["Death God"]={70,85,145,110},
    ["The Black Swordsman"]={147,103,54,93},
    ["Demon Hunter"]={120,85,45,75},
    ["Fullmetal Alchemist"]={115,135,65,120},
    ["Cuatro Espada"]={105,85,125,85},
    ["Hero of the Marines"]={145,110,50,95},
    ["Young Lord of the Sea"]={110,80,70,75},
    ["Clown Pirate"]={90,55,65,55},
    ["Clown Prisoner"]={110,70,75,75},
    ["Devil Swordsman"]={105,65,30,80},
    ["Turtle Disciple"]={85,65,85,65},
    ["Saiyan Prince"]={110,75,95,70},
    ["Frost Overlord"]={95,90,110,80},
    ["Young Emperor"]={45,50,75,55},
    ["Galactic Emperor"]={60,65,95,70},
    ["Full Power Emperor"]={75,80,110,80},
    ["Golden Emperor"]={95,90,130,90},
    ["Angel Attendant"]={80,95,115,95},
    ["Bio Android"]={70,60,60,55},
    ["Perfect Brood"]={85,75,85,70},
    ["Perfect Being"]={105,90,105,85},
    ["Future Warrior"]={75,55,50,55},
    ["Hope of the Future"]={115,75,70,75},
    ["The White Hawk"]={45,75,120,85},
    ["Wings of Darkness"]={54,93,147,103},
    ["Demon Pirate Hunter"]={115,75,40,70},
    ["King of Hell"]={135,85,45,80},
    ["Shark Devil"]={120,75,70,70},
    ["Wishing Dragon"]={75,80,95,80},
}
local function estimatedStat(model,lv,index)
    if not model or not lv then return nil end
    local stats=baseStats[(model.Name:gsub("%s*%(Shiny%)$",""))]
    if stats then return math.floor((2*stats[index]+15)*lv/100)+5 end
    return nil
end
-- Attacker rows from the supplied Animon chart. A shared TipTag cannot describe both foes.
trainers.matchups={
 Fire={"Ice Leaf Weapon","Fire Water Dragon"},
 Water={"Fire Ground","Water Leaf Dragon"},
 Ice={"Ground Air Leaf Dragon","Fire Water Ice Weapon"},
 Ground={"Fire Electric Weapon","Leaf","Air"},
 Air={"Leaf Fighting","Electric Weapon"},
 Leaf={"Water Ground","Fire Air Leaf Dragon Weapon"},
 Electric={"Water Air","Leaf Electric Dragon","Ground"},
 Dragon={"Dragon Summon Power","Weapon Light"},
 Normal={"","Weapon","Shadow"},
 Summon={"Fighting Shadow Dark Demon","Light Psychic"},
 Fighting={"Ice Normal Weapon Dark","Air Summon Power Light Psychic"},
 Power={"Ice Fighting","Dragon Power Weapon Shadow Psychic"},
 Weapon={"Ice Air Leaf Dragon Power","Fire Water Ground Fighting"},
 Shadow={"Light Psychic","Summon Dark","Normal"},
 Light={"Dragon Shadow Dark Demon","Power Weapon Light"},
 Dark={"Summon Psychic","Fighting Light Dark"},
 Psychic={"Fighting Power","Shadow Dark Psychic"},
 Demon={"Normal Light","Shadow Dark Demon"},
}
do
    local ok,data=pcall(function() return require(game:GetService("ReplicatedStorage").Data.AnimonData) end)
    if ok and type(data)=="table" then
        local rows=trainers.nativeBattleTables(data)
        if next(rows) then trainers.matchups=rows end
        for id,move in pairs(data.Moves or {}) do
            if type(move)=="table" and type(move.category)=="string" then specialMoves[id]=move.category=="Special" end
        end
        for _,unit in pairs(data.Anidex or {}) do
            local stats=type(unit)=="table" and unit.baseStats
            if type(stats)=="table" and type(unit.name)=="string" then
                local row={stats.attack,stats.defense,stats.spAttack,stats.spDefense}
                if type(row[1])=="number" and type(row[2])=="number" and type(row[3])=="number" and type(row[4])=="number" then
                    baseStats[unit.name]=row
                    if type(unit.variantName)=="string" then baseStats[unit.variantName]=row end
                end
            end
        end
    else warn("[Aqua][Battle] Native battle data unavailable; using previous fallback") end
end
function trainers.panelEffect(panel,kind)
    local row=trainers.matchups[kind]
    if not row then return end
    local effect,seen=1,{}
    for i=1,2 do
        local pin=at(panel,"TypePin"..i)
        if pin and pin.Visible then
            local name
            for _,icon in ipairs(pin:GetDescendants()) do
                if icon:IsA("ImageLabel") and icon.Visible then
                    for key,id in pairs(typeIcons) do
                        if icon.Image:find(id,1,true) then name=key; break end
                    end
                end
                if name then break end
            end
            if not name then return end
            if not seen[name] then
                seen[name]=true
                if row[3] and row[3]:find(name,1,true) then return 0 end
                if row[1]:find(name,1,true) then effect=effect*2 end
                if row[2]:find(name,1,true) then effect=effect*.5 end
            end
        end
    end
    if next(seen) then return effect end
end
moveScorer=function(b,slot)
    local own=slot==2 and "PlayerPanel2" or "PlayerPanel"
    local levelLabel=at(b,own,"LevelLabel")
    local level=levelLabel and tonumber(levelLabel.Text:match("%d+"))
    local playerPanel=at(b,own)
    local enemyPanel=at(b,"EnemyPanel")
    local enemyLevel=at(enemyPanel,"LevelLabel")
    local enemyLv=enemyLevel and tonumber(enemyLevel.Text:match("%d+"))
    local foe,actor
    for _,model in ipairs(world:GetChildren()) do
        if model:IsA("Model") and model:GetAttribute("BattleOwner")==player.UserId and at(model,"Visual") then
            if model:GetAttribute("ScoutSpecies")~=nil then foe=model else actor=model end
        end
    end
    local horde=tostring(player:GetAttribute("BattleKind")):lower()=="horde"
    return function(move,targetPanel)
        local power=tonumber(move:GetAttribute("MovePower")) or 0
        local tag=at(move,"TipTag")
        local effect=1
        if targetPanel and not visible(targetPanel) then return 0 end
        local nativeEffect=trainers.panelEffect(targetPanel or enemyPanel,move:GetAttribute("MoveType"))
        if nativeEffect then effect=nativeEffect
        elseif targetPanel then return 0
        elseif visible(tag) and tag:IsA("ImageLabel") then
            if tag.ImageRectOffset.Y==0 then effect=2
            elseif tag.ImageRectOffset.Y==140 then effect=.5
            elseif tag.ImageRectOffset.Y==280 then effect=0 end
        end
        local special=specialMoves[tostring(move:GetAttribute("MoveId"))]==true
        local attack=playerPanel and drawerStat(playerPanel,special and 3 or 1) or nil
        local defense=drawerStat(targetPanel or enemyPanel,special and 4 or 2) or nil

        local estimated=not attack or not defense
        if not slot then attack=attack or estimatedStat(actor,level,special and 3 or 1) end
        if not targetPanel then defense=defense or estimatedStat(foe,enemyLv,special and 4 or 2) end
        local stab=matchesType(playerPanel,move:GetAttribute("MoveType")) and 1.5 or 1
        local fallback=power*effect*stab
        if power<=0 or (horde and not targetPanel) or not level or not attack or attack<=0 or not defense or defense<=0 then
            return fallback,nil,nil,estimated
        end
        local base=math.floor(((2*level/5+2)*power*math.max(1,attack)/math.max(1,defense))/50)+2
        local low=effect==0 and 0 or math.max(1,math.floor(base*effect*stab*.85))
        local high=effect==0 and 0 or math.max(low,math.floor(base*effect*stab))
        return fallback,low,high,estimated
    end
end
chooseSoftMove=function(b,panel,e,moves,s,hp,max,guard)
    local now=os.clock()
    if now<s.wait then return true end
    if s.submitted then s.request=nil; s.submitted=nil; s.card=nil end
    if s.request then
        if now>s.deadline then s.request=nil; return false end
        if usable(at(moves,"BackBtn")) then click(at(moves,"BackBtn"),guard)
        elseif usable(at(b,"Buttons","Animon")) then
            if click(at(b,"Buttons","Animon"),guard) then s.wait=now+.8 end
        end
        return true
    end
    if not visible(moves) then
        if usable(at(b,"Buttons","Fight")) then click(at(b,"Buttons","Fight"),guard) end
        return true
    end
    if s.panel~=moves then s.panel=moves; s.since=now; return true end
    if now-s.since<.55 then return true end
    local data=require(at(game:GetService("ReplicatedStorage"),"Data","AnimonData"))
    local species=data.Anidex[tonumber(e:GetAttribute("ScoutSpecies")) or -1]
    if not species then
        local name=trainers.shinySpeciesName(e)
        for _,v in pairs(data.Anidex) do
            if type(v)=="table" and v.name==name then species=v; break end
        end
    end
    local goal=math.max(1,math.floor(max*opt.catchHP/100))
    local function effect(t)
        if not species or not species.type1 or not t then return nil end
        return data.GetEffectiveness(t,species.type1,species.type2)
    end
    local best,score
    local enemyLevel=at(panel,"LevelLabel")
    local foeLevel=enemyLevel and tonumber(enemyLevel.Text:match("%d+"))
    local scoreMove=moveScorer(b)
    local ids={}
    for i=1,4 do
        local v=at(moves,"Move"..i)
        if usable(v) then
            local id=v:GetAttribute("MoveId")
            ids[i]=id
            local def=data.Moves[id]
            if def and (movePP(v) or 0)>0 then
                local _,lo,hi,estimated=scoreMove(v)
                local mult=effect(def.type)
                if lo and mult and mult>0 then
                    local tag=at(v,"TipTag")
                    local shown=1
                    if visible(tag) and tag:IsA("ImageLabel") then
                        shown=tag.ImageRectOffset.Y==0 and 2 or (tag.ImageRectOffset.Y==140 and .5 or 0)
                    end
                    if shown>0 then
                        hi=math.ceil(hi*math.max(1,mult/shown)*(estimated and 1.25 or 1))
                        local cost=soften.cost(def,hp,goal,lo,hi)
                        if cost and (not score or cost<score) then best,score=v,cost end
                    end
                end
            end
        end
    end
    if best then
        if s.hitHP==hp and now-s.hitAt<5 then say("Waiting for attack result"); return true end
        say("Weaken • "..tostring(best:GetAttribute("MoveId")))
        if click(best,function() return guard() and (movePP(best) or 0)>0 end) then s.hitHP=hp; s.hitAt=now; s.wait=now+2; s.panel=nil end
        return true
    end
    if not species or s.failed then return false end
    if not s.party then
        if not s.loading then
            s.loading=now
            task.spawn(function()
                local ok,result=pcall(function()
                    local r=at(game:GetService("ReplicatedStorage"),"Remotes","AniCenterRemotes","AniCenter_GetParty")
                    return r:InvokeServer()
                end)
                if ok and type(result)=="table" then s.party=result else s.failed=true end
            end)
        end
        return now-s.loading<5
    end
    local choice
    for slot,unit in ipairs(s.party) do
        local same=true
        for i,m in ipairs(unit.moves or {}) do if ids[i]~=m.id then same=false end end
        if same then s.tried[slot]=true end
        if not s.tried[slot] and (unit.hp or 0)>0 and unit.level then
            for _,m in ipairs(unit.moves or {}) do
                local special=m.category=="Special"
                local atk=special and unit.spAttack or unit.attack
                local def=drawerStat(panel,special and 4 or 2)
                local margin=def and 1 or 1.25
                def=def or estimatedStat(e,foeLevel,special and 4 or 2)
                local mult=effect(m.type)
                if atk and def and def>0 and mult and mult>0 and (m.pp or 0)>0 and (m.power or 0)>0 then
                    local stab=(unit.type1==m.type or unit.type2==m.type) and 1.5 or 1
                    local raw=(math.floor((2*unit.level/5+2)*m.power*atk/def/50)+2)*mult*stab
                    local cost=soften.cost(m,hp,goal,math.max(1,math.floor(raw*.85)),math.ceil(raw*margin))
                    if cost and (not score or cost<score) then
                        choice,score={slot=slot,name=unit.name},cost
                    end
                end
            end
        end
    end
    if not choice then return false end
    s.tried[choice.slot]=true
    s.request,s.card,s.deadline=choice,nil,now+10
    return true
end
local function updateDamageLabels()
    for label in pairs(damageLabels) do
        if label.Parent then label.Visible=false else damageLabels[label]=nil end
    end
    if not opt.showDamage or not inBattle() then return end
    local b=battleUI()
    local panel=at(b,"MovePanel")
    local slot
    if player:GetAttribute("BattleKind")=="double" then
        local live
        live,slot=trainers.doubleUI(b)
        panel=live or panel
    end
    if not panel then return end
    if not visible(panel) then return end
    local scoreMove=moveScorer(b,slot)
    for i=1,4 do
        local move=at(panel,"Move"..i)
        if move and move:IsA("GuiButton") then
            local label=move:FindFirstChild("AquaDamageEstimate")
            if not label then
                label=Instance.new("TextLabel")
                label.Name="AquaDamageEstimate"
                label.BackgroundColor3=Color3.fromRGB(15,25,35)
                label.BackgroundTransparency=.18
                label.TextColor3=Color3.fromRGB(255,230,138)
                label.TextStrokeTransparency=.5
                label.TextScaled=true
                label.Font=Enum.Font.GothamBold
                label.Size=UDim2.fromScale(.36,.22)
                label.Position=UDim2.fromScale(.60,.54)
                label.ZIndex=move.ZIndex+5
                label.Parent=move
            end
            damageLabels[label]=true
            local power=tonumber(move:GetAttribute("MovePower")) or 0
            if power<=0 then label.Text=""; continue end
            local second=at(b,"EnemyPanel2")
            if visible(second) or player:GetAttribute("BattleKind")=="double" then
                local function rangeFor(foePanel)
                    if not visible(foePanel) then return "—" end
                    local _,lo,hi,approx=scoreMove(move,foePanel)
                    if not lo then return "?" end
                    return tostring(lo)..(lo==hi and "" or "–"..hi)..(approx and "*" or "")
                end
                label.Size=UDim2.fromScale(.40,.39)
                label.Position=UDim2.fromScale(.57,.39)
                label.Text="1  "..rangeFor(at(b,"EnemyPanel")).."\n2  "..rangeFor(second)
                label.Visible=true
                continue
            end
            label.Size=UDim2.fromScale(.36,.22)
            label.Position=UDim2.fromScale(.60,.54)
            local _,low,high,estimated=scoreMove(move)
            if not low then
                label.Text=player:GetAttribute("BattleKind")=="horde" and "Horde" or "Missing stats"
                label.Visible=true
                continue
            end
            label.Visible=opt.showDamage and visible(panel) and power>0
            label.Text=low==high and ("≈"..low.." HP") or ("≈"..low.."–"..high.." HP")
            if estimated then label.Text=label.Text.."*" end
        end
    end
end
-- Kamio Mint v2 | adapter for the existing controller
local WindUI=(function()
local vi={
 ["Advance combat dialogue, full-screen Continue prompts, results and level-ups."]="Tiếp tục hội thoại chiến đấu, kết quả và lên cấp.",
 ["Advance text without choosing purchases or move changes."]="Tiếp tục hội thoại, không tự mua hay chọn chiêu.",
 ["Alerts"]="Thông báo",
 ["All Areas"]="Tất cả khu vực",
 ["All accounts must be Roblox friends with joins enabled. No cloud, cookies or external server required."]="Mọi người phải kết bạn Roblox và bật cho phép tham gia.",
 ["AniPortal Events"]="Sự kiện AniPortal",
 ["Anti-AFK"]="Chống AFK",
 ["Any match keeps the encounter. Shiny, Legend and Signature catch single targets. Item and Unit use Auto Battle. Protected hordes pause for manual catching."]="Shiny, Legend và Signature tự bắt quái đơn. Vật phẩm và Chọn quái dùng Tự chiến đấu. Gặp bầy có mục tiêu sẽ tạm dừng.",
 ["Apply Raid Partners"]="Lưu đồng đội",
 ["Arcade"]="Trò chơi",
 ["Auto AniDance"]="Tự chơi AniDance",
 ["Auto Battle"]="Tự chiến đấu",
 ["Auto Battle also selects a teammate when prompted."]="Tự chọn đồng đội khi cần đổi quái trong trận.",
 ["Auto Catch After Fight - "]="Tự bắt sau trận - ",
 ["Auto Catch Shinies"]="Tự bắt Shiny",
 ["Auto Clown Pirate"]="Tự săn Clown Pirate",
 ["Auto Collect"]="Tự nhặt đồ",
 ["Auto Collect Events"]="Tự nhặt đồ sự kiện",
 ["Auto Comet Shower"]="Tự nhặt Comet Shower",
 ["Auto Continue"]="Tự tiếp tục",
 ["Auto Death Note"]="Tự nhặt Death Note",
 ["Auto Den Rewards"]="Tự nhận thưởng Den",
 ["Auto Dialogue"]="Tự hội thoại",
 ["Auto Diving"]="Tự lặn",
 ["Auto Flee After Fight - "]="Tự chạy sau trận - ",
 ["Auto Heal"]="Tự hồi phục",
 ["Auto Heal Slots"]="Vị trí cần hồi phục",
 ["Boss Priority"]="Boss ưu tiên",
 ["Check this boss first on the current server and in AniPortal. Only enabled hunts are considered."]="Ưu tiên boss này trên máy chủ hiện tại và khi tìm qua AniPortal. Chỉ xét boss đã bật.",
 ["Searches events and St. Nicholas raids. Falls back to Classic if Nicholas or other raid hunts are enabled and no server matches."]="Tìm sự kiện và raid St. Nicholas. Nếu không có máy chủ phù hợp và đang săn Nicholas hoặc raid khác, chuyển sang cách tìm thường.",
 ["Auto Hop Mode"]="Kiểu đổi máy chủ",
 ["Auto Hop Server"]="Tự đổi máy chủ",
 ["Auto Hunt "]="Tự săn ",
 ["Auto Karoo Run"]="Tự chơi Karoo Run",
 ["Auto NPC"]="Tự đánh NPC",
 ["Auto Roll"]="Tự quay",
 ["Auto Roll "]="Tự quay ",
 ["Auto Side Quest"]="Tự làm nhiệm vụ phụ",
 ["Auto Swap"]="Tự đổi quái",
 ["Auto The Execution"]="Tự tham gia The Execution",
 ["Auto Wild Farm"]="Tự cày quái hoang",
 ["Automation"]="Tự động",
 ["Available from Shibuya or Shibuya Mall."]="Có thể đi từ Shibuya hoặc Shibuya Station.",
 ["Background FPS"]="FPS chạy nền",
 ["Battle"]="Chiến đấu",
 ["Boss Hunt"]="Săn boss",
 ["Boss drop Animon that ping @everyone in the drop webhook."]="Báo @everyone khi nhận được quái đã chọn từ boss.",
 ["Cancel Hop Retry"]="Hủy thử lại",
 ["Cancel Submarine Travel"]="Hủy đi tàu ngầm",
 ["Catch Area"]="Nguồn quái",
 ["Catch Ball"]="Bóng bắt quái",
 ["Catch Ball order"]="Thứ tự bóng bắt quái",
 ["Catch Ball • move to first"]="Ưu tiên bóng bắt quái",
 ["Catch King of the Pirates"]="Bắt King of the Pirates",
 ["Catch Once"]="Chỉ bắt một lần",
 ["Catch Selected Shinies Only"]="Chỉ bắt Shiny đã chọn",
 ["Catch settings"]="Cài đặt bắt quái",
 ["Catch targets"]="Mục tiêu bắt",
 ["Catching"]="Bắt quái",
 ["Center"]="Căn giữa",
 ["Checking free dive cooldown"]="Đang kiểm tra lượt lặn miễn phí.",
 ["Checking native event state"]="Đang kiểm tra sự kiện.",
 ["Checking native raid spawn timer"]="Đang kiểm tra giờ raid.",
 ["Choose Encounter Area to travel and farm automatically. Nearest and Lock Area stay local. Route 3 uses Surf."]="Chọn khu để tự di chuyển và cày. Gần nhất và Khóa khu ở lại map hiện tại. Route 3 dùng Surf.",
 ["Choose a region, Roaming, Item Encounters or Event Encounters. Other selections stay saved."]="Chọn khu, quái lang thang, vật phẩm hoặc sự kiện. Các lựa chọn khác vẫn được lưu.",
 ["Choose a selected ball to move it to priority 1. Repeat to arrange the order shown above."]="Đưa một loại bóng đã chọn lên đầu danh sách ưu tiên.",
 ["Choose one or more party slots. ANY selected slot fainted or out of attack PP triggers healing after battle."]="Chọn một hoặc nhiều vị trí. Chỉ cần một con gục hoặc hết PP tấn công để tự hồi.",
 ["Christmas events"]="Sự kiện Giáng sinh",
 ["Co-op Raid Role"]="Vai trò co-op",
 ["Co-op Raid Usernames"]="Tên tài khoản co-op",
 ["Co-op lobby timing"]="Quy tắc chờ co-op",
 ["Collect Presents Per Server"]="Nhặt quà mỗi máy chủ",
 ["Collect nearby AniCells and Star Candies."]="Nhặt AniCell và Star Candy gần đó.",
 ["Collect nearby event drops, including active Christmas Presents on the loaded island. Waits during battles, dialogue and travel; no automatic gift purchases or opening."]="Nhặt đồ sự kiện gần nhân vật.",
 ["Collection"]="Thu thập",
 ["Color"]="Màu",
 ["Confirmed rewards and caught bosses only. Selected catches ping @everyone."]="Chỉ báo thưởng đã xác nhận và quái boss đã bắt.",
 ["Copy this account's settings, saved teams and macros as JSON. Discord webhook is excluded."]="Sao chép cấu hình, đội và macro dạng JSON. Không xuất webhook Discord.",
 ["Custom HEX Color"]="Mã màu HEX",
 ["Custom Walk Speed"]="Chỉnh tốc độ đi bộ",
 ["Dawn Island • Stops farming, quests and collection."]="Đến Dawn Island. Dừng cày, nhiệm vụ và bay.",
 ["Dawn Island → hover in front of gate → Surf → Submarine Lab. F8 resumes automation."]="Dawn Island → đứng trước cổng → Surf → Submarine Lab. F8 để tiếp tục.",
 ["Death Note first, then Christmas Presents before Comet, bosses/raids, Pawn Shop and Wild/NPC. Existing battles/lobbies finish first. Auto Hop waits for a successful island check. Santa refreshes trigger another check."]="Ưu tiên Death Note rồi quà Giáng sinh trước Comet và các tác vụ khác. Tự đổi máy chủ sau khi kiểm tra đảo. Kiểm tra lại khi Santa làm mới quà.",
 ["Destination"]="Điểm đến",
 ["Destinations"]="Điểm đến",
 ["Disable Background Rendering"]="Tắt hiển thị khi chạy nền",
 ["Disable collisions. Use with Fly to avoid falling."]="Tắt va chạm. Nên dùng cùng chế độ bay.",
 ["Discord Webhook • Rewards Only"]="Discord Webhook • Thưởng",
 ["Discord Webhook • Shiny Encounter"]="Discord Webhook • Shiny",
 ["Display"]="Hiển thị",
 ["Display Names"]="Tên hiển thị",
 ["Distance"]="Khoảng cách",
 ["Diving"]="Lặn",
 ["Diving cooldown"]="Hồi lượt lặn",
 ["Enable only after unlocking Map 4. Applies to the next run."]="Chỉ bật sau khi mở map 4. Áp dụng từ lượt sau.",
 ["Encounter Area"]="Khu cày quái",
 ["Encounters"]="Gặp quái",
 ["Enter Big Top and teleport beside the statue. Catch its wild Clown Pirate using your selected balls; fight crew only when intercepted. Locked statues wait rather than clearing every trainer."]="Tới tượng ở Big Top để bắt Clown Pirate. Chỉ đánh khi bị chặn, chờ nếu tượng bị khóa.",
 ["Event ESP"]="Đánh dấu sự kiện",
 ["Event Encounters"]="Quái sự kiện",
 ["Events"]="Sự kiện",
 ["Export Config"]="Xuất cấu hình",
 ["F6 disables Auto Hop and cancels scheduled retries without stopping farming or raids. An already processing Roblox teleport may still finish."]="F6 tắt tự đổi máy chủ và hủy lượt thử lại.",
 ["F8 to pause or resume. Right Shift to show or hide the menu."]="F8 để tạm dừng hoặc tiếp tục. Shift phải để ẩn hoặc hiện menu.",
 ["Farm Unit Area"]="Khu chọn quái",
 ["Farm Units"]="Quái cần cày",
 ["Farming"]="Cày quái",
 ["Fast Battle"]="Đánh nhanh",
 ["Fast NPC Dialogue"]="Tua hội thoại NPC",
 ["Fast Trainer Cycle"]="Đánh NPC nhanh",
 ["Fast retries: 1–8s after ordinary failures; explicit rejected targets move on after 0.15s. Rate limits and pending Roblox teleports are still respected."]="Thử lại sau 1–8 giây nếu lỗi. Bỏ qua máy chủ từ chối sau 0,15 giây. Vẫn tuân thủ giới hạn Roblox.",
 ["Filter all automatic shiny catches, including raid drops. Unselected shinies pause; webhooks still report them. Off catches all shinies as before."]="Lọc mọi lần tự bắt Shiny, kể cả sau raid. Tạm dừng nếu gặp Shiny chưa chọn.",
 ["Finds enabled Death Note, Dabura, Comet Shower, Execution and Clown Pirates events. Normal raids, Giant, Nicholas and Krampus use Classic when no matching event server is available. Event-only hunts wait 20 seconds between scans."]="Tìm các sự kiện và boss đã bật.",
 ["Finish the trainer camera introduction using the native handoff. Auto Trainer only. Move animations and server turn timing remain native."]="Bỏ qua cảnh mở đầu của huấn luyện viên.",
 ["Flee normal hordes. Hold for shinies, Target Species or unverified groups."]="Chạy khỏi bầy thường. Dừng khi có Shiny hoặc mục tiêu cần bắt.",
 ["Flight Speed"]="Tốc độ bay",
 ["Fly"]="Bay",
 ["Foreground FPS"]="FPS khi chơi",
 ["Gold = pickups. Blue = Secret Lair directions. ? = unverified object."]="Vàng là vật phẩm, xanh dương là lối vào Secret Lair.",
 ["Heal the whole party now and return here. Works with Auto Heal off."]="Hồi cả đội rồi về chỗ cũ, kể cả khi tắt tự hồi.",
 ["Healing Center"]="Trung tâm hồi phục",
 ["Health"]="Máu",
 ["Help"]="Trợ giúp",
 ["Hop Server"]="Đổi máy chủ",
 ["Hop after enabled hunts have no pending target. Auto Death Note works alone; active event pickups and battles block hopping. Requires teleport queue."]="Đổi máy chủ khi không còn mục tiêu. Không đổi lúc nhặt đồ hoặc chiến đấu. Cần hỗ trợ hàng đợi dịch chuyển.",
 ["Horde Mode"]="Gặp bầy",
 ["Host"]="Chủ phòng",
 ["Host: all Member usernames. Member: Host first, then all other Members. Separate with commas; omit your own name. Ready waits for every listed teammate in the same lobby. Press Apply after editing."]="Chủ phòng nhập tên thành viên. Thành viên nhập tên chủ phòng và các bạn còn lại.",
 ["Import Config"]="Nhập cấu hình",
 ["Import Config JSON"]="Dán cấu hình JSON",
 ["In Double battles, prefer attacks that can damage both remaining foes. Otherwise use the highest estimated damage. Skips immune attacks and empty PP; raid macros stay unchanged."]="Trong trận đôi, ưu tiên chiêu đánh nhiều mục tiêu.",
 ["Include Marine Outpost Den"]="Gồm Den ở Marine Outpost",
 ["Includes buffs, STAB and type matchups. * marks estimated stats. Excludes critical hits."]="Tính cả hiệu ứng, STAB và hệ. Dấu * là ước tính, chưa tính chí mạng.",
 ["Instant Heal"]="Hồi phục ngay",
 ["Interface"]="Giao diện",
 ["Item Encounters"]="Gọi bằng vật phẩm",
 ["Item Mode"]="Quái mang đồ",
 ["Items"]="Vật phẩm",
 ["Language"]="Ngôn ngữ",
 ["Legend Mode"]="Săn huyền thoại",
 ["Level-up moves"]="Chiêu khi lên cấp",
 ["Limit Background FPS"]="Giới hạn FPS chạy nền",
 ["Limit FPS"]="Giới hạn FPS",
 ["Limits"]="Giới hạn",
 ["Live status"]="Trạng thái",
 ["Loading saved boss parties"]="Đang tải đội hình boss",
 ["Location"]="Vị trí",
 ["Lock Area"]="Khóa khu",
 ["Lock Area uses the nearest encounter patch."]="Khóa khu dựa vào bụi gần nhất.",
 ["Manual"]="Thủ công",
 ["Max Distance (studs)"]="Xa nhất (stud)",
 ["Max attempts per run"]="Số lần quay tối đa",
 ["Member"]="Thành viên",
 ["Members absent from the Host server for over 10 minutes are removed. A Host without Members switches to Off. All named players must occupy distinct slots with lineups in the same lobby before any Member readies. Host waits for every configured Member to Ready. Outsiders cannot replace missing teammates. If the lobby timer gets too low, leave and retry. Only Host enables server hopping."]="Loại người vắng khỏi máy chủ của chủ phòng quá 10 phút. Hết thành viên thì tắt co-op. Chờ đủ người đúng tên và đội hình. Chủ phòng sẵn sàng cuối cùng và là người duy nhất bật đổi máy chủ.",
 ["Meteor Crash Guide"]="Hướng dẫn Meteor Crash",
 ["Meteor Crash • Secret Lair via Sukuna Cave. Stops farming, quests and collection."]="Đến Secret Lair qua hang khi có Meteor Crash.",
 ["Minimum Grade"]="Hạng tối thiểu",
 ["Mode guide"]="Cách chọn chế độ",
 ["Monitor"]="Theo dõi",
 ["Move Learning"]="Học chiêu",
 ["Movement"]="Di chuyển",
 ["Multi-select OR: keep any matching encounter; Run from the rest. Unit Mode uses Farm Unit Area and Farm Units below. Shinies and catch targets stay protected. Empty = normal farming."]="Chỉ cần khớp một chế độ. Để trống để đánh bình thường. Shiny và mục tiêu bắt luôn được bảo vệ.",
 ["Nearest"]="Gần nhất",
 ["No encounters within range"]="Không tìm thấy quái trong phạm vi",
 ["No matching controls"]="Không có kết quả",
 ["No options"]="Không có lựa chọn",
 ["No party saved"]="Chưa lưu đội",
 ["Noclip"]="Xuyên tường",
 ["Normal targets only. Max damage must be below HP. Critical hits can KO. Retries missed catches."]="Chỉ áp dụng với quái thường. Sát thương tối đa phải thấp hơn HP. Chí mạng vẫn có thể hạ quái.",
 ["Now is the current activity or blocker. Hunt/Shop notes are the latest subsystem updates; older notes show their age. Other tabs contain settings, not duplicate status panels. Right Shift: menu • F8: pause • F6: stop Auto Hop."]="Dòng Hiện tại cho biết tác vụ đang chạy hoặc lý do chờ.",
 ["Off"]="Tắt",
 ["Off = solo. Enter every other teammate on each account. Member puts Host first and follows Host via Link or friends. Enable the same bosses and save each account's own party."]="Tắt để đánh một mình. Nhập đủ tên những người còn lại.",
 ["Only hunt selected normal raid bosses. Empty = skip all normal raids. Auto Hop checks other enabled bosses first. Use the same targets on Host and Member."]="Chỉ săn boss raid thường đã chọn.",
 ["Open AniDex"]="Mở AniDex",
 ["Open AniPortal"]="Mở AniPortal",
 ["Open Shiny Hunter"]="Mở Shiny Hunter",
 ["Open Wonder Trading"]="Mở Wonder Trading",
 ["Open native Shiny Hunter and gifting options."]="Mở Shiny Hunter trong game.",
 ["Open native global raid and world event tracking."]="Mở bảng raid và sự kiện thế giới.",
 ["Open native trading. Choose the mode and confirm trades yourself."]="Mở giao dịch trong game. Tự chọn quái.",
 ["Open the in-game AniDex. Right Shift hides Aqua."]="Mở AniDex trong game. Shift phải để ẩn Aqua.",
 ["Optional. Session only. Reports each confirmed shiny appearance, including shiny horde members, whether selected for catching or not. Clear to disable."]="Không bắt buộc. Chỉ dùng trong phiên này để báo Shiny.",
 ["Other / Special"]="Khác / Đặc biệt",
 ["Overview"]="Tổng quan",
 ["Paste Export Config JSON here, then click Import Config. Same Roblox account only."]="Dán JSON đã xuất rồi bấm Nhập cấu hình.",
 ["Pause Automation"]="Tạm dừng tự động",
 ["Paused"]="Tạm dừng",
 ["Pawn Item Rarities"]="Độ hiếm cần mua",
 ["Pawn Items To Buy"]="Vật phẩm cần mua",
 ["Pawn Keep Berry"]="Berry giữ lại",
 ["Pawn Shop"]="Tiệm cầm đồ",
 ["Pawn Shop Buy Mode"]="Chế độ mua đồ",
 ["Performance"]="Hiệu năng",
 ["Pickup Radius (studs)"]="Bán kính nhặt (stud)",
 ["Ping Drop Targets"]="Báo vật phẩm cần tìm",
 ["Player"]="Người chơi",
 ["Player ESP"]="ESP người chơi",
 ["Players"]="Người chơi",
 ["Preferences"]="Tùy chọn",
 ["Purchase"]="Mua hàng",
 ["Quest and mastery unlocks, including Cursed King."]="Quái mở qua nhiệm vụ hoặc thông thạo, gồm Cursed King.",
 ["Quests & Items"]="Nhiệm vụ và đồ",
 ["RShop / Party Details"]="RShop và đội hình",
 ["RShop: stop native Auto Roll, select a party unit and Ability or a matching stat. Uses Jewels. Keep Roll uncovered. Stops on any selected ability."]="Tắt Auto Roll của game, chọn quái và thuộc tính trong RShop. Tốn Jewels. Giữ nút Roll hiển thị.",
 ["Raid Boss Targets"]="Boss raid cần săn",
 ["Reading this panel"]="Cách đọc bảng",
 ["Ready"]="Sẵn sàng",
 ["Recovery"]="Hồi phục",
 ["Reduce approach, interaction retry and post-battle idle waits. Round Delay still controls repeat rounds. Disable to restore normal pacing."]="Rút ngắn thời gian tiếp cận và thử lại.",
 ["Refresh Areas"]="Tải lại khu vực",
 ["Refresh Diving"]="Cập nhật lượt lặn",
 ["Refresh Diving Cooldown"]="Cập nhật hồi lặn",
 ["Refresh Quests"]="Tải lại nhiệm vụ",
 ["Refresh Trainers"]="Tải lại huấn luyện viên",
 ["Refresh the Auto NPC farming map while active; otherwise scan the current map. Turn Auto NPC off to choose another farming location."]="Tải lại danh sách NPC của map.",
 ["Refresh the server's remaining free dive time."]="Kiểm tra thời gian còn lại trước lượt lặn miễn phí.",
 ["Reload quest progress. [Done] means the objective is complete."]="Tải lại tiến độ. [Done] là đã hoàn thành.",
 ["Remove each caught species from this area’s selection."]="Xóa loài đã bắt khỏi danh sách mục tiêu của khu này.",
 ["Repeat NPC"]="Đánh lại NPC",
 ["Repeat the route when rematches are available."]="Lặp lại khi có thể tái đấu.",
 ["Restore rendering when Roblox regains focus."]="Bật lại hiển thị khi quay về Roblox.",
 ["Return after battle if ANY selected party slot faints or runs out of attack PP. Works with Auto Battle, Auto Farm and Auto NPC."]="Sau trận, đi hồi nếu bất kỳ vị trí đã chọn nào gục hoặc hết PP tấn công.",
 ["Rewards"]="Phần thưởng",
 ["Roaming"]="Quái lang thang",
 ["Round Delay (seconds)"]="Nghỉ giữa vòng (giây)",
 ["Route 1 leads to Timber Town. Stops farming, quests, flight and collection."]="Route 1 dẫn đến Timber Town.",
 ["Routes"]="Lộ trình",
 ["Run from Hordes"]="Chạy khỏi bầy",
 ["Run once, then switch to the next living saved teammate. Example 1:11111 uses move 1 five times. Empty PP on the next configured move switches early. auto keeps automatic move choice."]="Chạy một lần rồi đổi sang đồng đội còn sống. 1:11111 dùng chiêu 1 năm lần. Hết PP thì đổi sớm. auto để tự chọn chiêu.",
 ["Santa Flyover refreshes Christmas Presents on Christmas Island. Auto Collect Events uses only present spots the game enables for your account. Snowflakes are Wild reward currency, not ground pickups: the native seasonal reward table lists 10–20 on Christmas Island, or 10 in Route 1 during Snowfall. Reward eligibility is controlled by the game. View availability in Overview; existing Wild modes still decide whether to catch, fight or run."]="Santa Flyover làm mới quà Giáng sinh.",
 ["Save "]="Lưu ",
 ["Save Now"]="Lưu ngay",
 ["Save failed"]="Lưu thất bại",
 ["Saved"]="Đã lưu",
 ["Saved per map. While Auto NPC runs, this list stays pinned to its farming map through event trips. Locked/cooldown trainers remain listed but are not clicked."]="Lưu riêng theo từng map.",
 ["Saved raid teams"]="Đội raid đã lưu",
 ["Scan the current map."]="Quét lại map hiện tại.",
 ["Search Radius (studs)"]="Bán kính tìm kiếm (stud)",
 ["Search controls"]="Tìm cài đặt",
 ["Select"]="Chọn",
 ["Select All / Deselect All affects the selected rarities only. Hidden selections are kept. Empty = buy nothing."]="Chọn hoặc bỏ tất cả chỉ áp dụng với độ hiếm đang hiện. Để trống để không mua.",
 ["Select a region, Item Encounters or Event Encounters. This does not change your farm destination."]="Chọn khu, quái gọi bằng vật phẩm hoặc sự kiện. Không đổi điểm cày.",
 ["Send a test without mentions."]="Gửi thử không gắn thẻ.",
 ["Send virtual Right Ctrl when idle. F8 pauses it."]="Gửi phím Ctrl phải khi đứng yên lâu.",
 ["Session"]="Phiên chơi",
 ["Set Farm Center"]="Đặt tâm vùng cày",
 ["Settings"]="Cài đặt",
 ["Settings auto-save every 5 seconds per account."]="Tự lưu mỗi 5 giây theo tài khoản.",
 ["Shinies"]="Quái Shiny",
 ["Shiny Catch Ball"]="Bóng bắt Shiny",
 ["Shiny Catch Ball order"]="Thứ tự bóng bắt Shiny",
 ["Shiny Catch Ball • move to first"]="Ưu tiên bóng bắt Shiny",
 ["Shiny Mode"]="Săn Shiny",
 ["Shiny Protection"]="Bảo vệ Shiny",
 ["Shiny Select Area"]="Nguồn Shiny",
 ["Shiny Species To Catch"]="Shiny cần bắt",
 ["Shop"]="Cửa hàng",
 ["Shorten automatic Wild entry/reveal, confirmed Wild/Horde flee recall and exit fades. Keeps native battle handoff and shiny/item verification. Manual, raid and story intros are unchanged."]="Rút ngắn mở đầu và kết thúc trận hoang dã.",
 ["Show Damage Estimates"]="Ước tính sát thương",
 ["Show Keybinds"]="Hiện phím tắt",
 ["Show Objective"]="Hiện mục tiêu",
 ["Show the selected quest step and restart navigation."]="Hiện bước hiện tại và mục tiêu.",
 ["Side Quest • NPC"]="Nhiệm vụ phụ • NPC",
 ["Side quests"]="Nhiệm vụ phụ",
 ["Signature Mode"]="Kỹ năng đặc trưng",
 ["Skip"]="Bỏ qua",
 ["Skip Trainer Intro"]="Bỏ qua mở đầu",
 ["Skip typing and continue only the selected Auto NPC trainer's active dialogue. Rematch Yes keeps its existing checks. Manual, quest, shop, nurse, raid and story dialogue are unchanged."]="Tua nhanh hội thoại với NPC.",
 ["Smart"]="Thông minh",
 ["Smart upgrades similar attacks and skips uncertain choices. Skip keeps your four moves. Manual leaves the decision to you."]="Thông minh ưu tiên nâng cấp chiêu tương tự. Bỏ qua giữ nguyên bốn chiêu. Thủ công để bạn tự quyết.",
 ["Species and evolutions from the selected source."]="Các loài và dạng tiến hóa thuộc nguồn đã chọn.",
 ["Species and evolutions in Shiny Select Area. Other areas' selections stay saved. Use Other / Special for non-wild units, or All Areas for the complete list."]="Các loài và dạng tiến hóa thuộc nguồn đã chọn. Chọn Tất cả khu vực để xem toàn bộ.",
 ["St. Nicholas status"]="Trạng thái St. Nicholas",
 ["Stand near the machine to play repeatedly. May spend Berry."]="Đứng gần máy để chơi.",
 ["Start and play each round. May spend Berry."]="Tự bắt đầu và chơi từng vòng.",
 ["Starting • current activity, co-op, hunt and recovery appear here"]="Đang tải trạng thái hoạt động.",
 ["Stat"]="Chỉ số",
 ["Stats"]="Chỉ số",
 ["Stock"]="Kho hàng",
 ["Stop Auto Hop • F6"]="Dừng đổi máy chủ • F6",
 ["Stop automation and restore changed settings."]="Dừng tự động và khôi phục nhân vật.",
 ["Stop scheduled hop retries. A teleport already processing in Roblox may still complete."]="Hủy lượt thử lại đã lên lịch. Không hủy dịch chuyển đang diễn ra.",
 ["Stop the route and pause automation."]="Hủy lộ trình và tạm dừng tự động.",
 ["Stops at target, attempt limit, party change or F8."]="Dừng khi đạt mục tiêu, hết lượt hoặc thiếu tài nguyên.",
 ["Submarine"]="Tàu ngầm",
 ["Target Abilities"]="Kỹ năng mục tiêu",
 ["Target HP (%)"]="HP mục tiêu (%)",
 ["Target Species"]="Loài cần bắt",
 ["Teleport to Ancient Giant"]="Đến Ancient Giant",
 ["Teleport to AniCenter"]="Đến AniCenter",
 ["Teleport to AniDance"]="Đến AniDance",
 ["Teleport to Area"]="Đến khu đã chọn",
 ["Teleport to Dabura"]="Đến Dabura",
 ["Teleport to Karoo Run"]="Đến Karoo Run",
 ["Teleport to Submarine"]="Đến tàu ngầm",
 ["Test Event Webhook"]="Thử webhook sự kiện",
 ["The entrance marker shows the route even when the raid is closed."]="Lối vào vẫn được đánh dấu khi raid đóng.",
 ["Throw the selected Shiny Catch Ball once per shiny without attacking."]="Dùng bóng Shiny đã chọn, không tấn công.",
 ["Trainer Surf Speed (studs/s)"]="Tốc độ lướt sóng (stud/s)",
 ["Trainers"]="Huấn luyện viên",
 ["Travel"]="Đến khu vực",
 ["Also available through encounter items."]="Có thể gọi bằng vật phẩm gặp quái.",
 ["Travel & range"]="Di chuyển và phạm vi",
 ["Travel and start the free dive when charged. Play the dive manually. F8 resumes automation."]="Tự đến và bắt đầu khi có lượt miễn phí. Bạn tự chơi phần lặn. F8 để tiếp tục.",
 ["Travel status"]="Trạng thái di chuyển",
 ["Travel to Marine Outpost during the event, enter the native guard encounter and challenge the King. Requires the story unlock. Death Note, Comet and Meteor retain priority."]="Đến Marine Outpost khi có sự kiện.",
 ["Travel to Route 1 and collect comets. Takes priority over Meteor Crash and Giant."]="Đến Route 1 và nhặt vật phẩm sao chổi.",
 ["Travel to Shibuya, collect the book and fight. Highest priority."]="Đến Shibuya và nhặt Death Note.",
 ["Unit Mode"]="Chọn quái",
 ["Unit Mode saves targets per area. Encounter Area controls travel."]="Lưu mục tiêu riêng cho từng khu. Chọn nơi di chuyển ở Khu cày quái.",
 ["Unload Aqua • End"]="Thoát Aqua • End",
 ["Unverified wild Pirate Hunter can be attacked. Other unverified wild targets pause for F7."]="Có thể đánh Pirate Hunter hoang dã chưa xác minh. Gặp loài khác chưa rõ sẽ chờ F7.",
 ["Use Auto Catch ball and weaken settings for the King encounter. Off fights until defeated."]="Dùng bóng và thiết lập giảm HP đã chọn. Tắt để đánh đến khi thắng.",
 ["Use the first stocked ball; only switch when empty. Only selected types may be used, including rare balls."]="Dùng bóng đầu tiên còn hàng theo thứ tự đã chọn. Chỉ đổi khi hết bóng.",
 ["Validate and save pasted JSON, back up the old config, then reload paused. F8 resumes."]="Kiểm tra JSON, sao lưu cấu hình cũ rồi tải lại ở trạng thái tạm dừng. Nhấn F8 để tiếp tục.",
 ["Visit Route 1, Shibuya and Route 2 once. Skip claimed rewards. Start outdoors."]="Ghé Route 1, Shibuya và Route 2 một lần. Bỏ qua thưởng đã nhận.",
 ["Visit selected trainers and accept rematches. Enable Auto Battle to fight."]="Tới từng huấn luyện viên đã chọn và nhận trận.",
 ["Visit the selected NPC, follow supported objectives and return for rewards. Enable Auto Battle for fights."]="Đến NPC đã chọn và làm nhiệm vụ theo từng bước.",
 ["WASD to move, Space to rise, Left Ctrl to descend."]="WASD để di chuyển, Space để lên cao, Ctrl trái để hạ xuống.",
 ["Wait for each map to load before continuing."]="Chờ tải xong từng map rồi mới đi tiếp.",
 ["Waiting for battle or items"]="Đang chờ trận hoặc vật phẩm",
 ["Waiting for map"]="Đang tải map",
 ["Waiting for movement"]="Đang chờ di chuyển",
 ["Walk Speed"]="Tốc độ đi bộ",
 ["Walk speed"]="Tốc độ đi bộ",
 ["Weaken Before Catch"]="Giảm HP trước khi bắt",
 ["Wild Farm Modes"]="Chế độ cày quái",
 ["Window position"]="Vị trí cửa sổ",
 ["World & events"]="Thế giới và sự kiện",
}
local function tr(text)
 if opt.language~="Tiếng Việt" or type(text)~="string" then return text end
 if vi[text] then return vi[text] end
 for _,prefix in ipairs({"Auto Catch After Fight - ","Auto Flee After Fight - ","Auto Hunt ","Auto Roll ","Save "}) do
  if text:sub(1,#prefix)==prefix then return vi[prefix]..text:sub(#prefix+1) end
 end
 if text:find("Now: ",1,true)==1 then
  return (text:gsub("Now: Ready","Hiện tại: Sẵn sàng"):gsub("Now: ","Hiện tại: "):gsub("Location: ","Vị trí: "):gsub("Paused • F8 to resume","Tạm dừng • F8 để tiếp tục"):gsub("Now: Ready","Hiện tại: Sẵn sàng"))
 end
 return text
end
local Kamio={}
function Kamio:CreateWindow(config)
 local callbacks={destroy={},open={},close={}}
 local function emit(kind)
  for _,fn in ipairs(callbacks[kind]) do pcall(fn) end
 end
local players=game:GetService("Players")
local runService=game:GetService("RunService")
local player=players.LocalPlayer
if not player and runService:IsClient() then
 players:GetPropertyChangedSignal("LocalPlayer"):Wait()
 player=players.LocalPlayer
end
if not player then
 warn("[Kamio] Use a LocalScript and start Play (F5). A server Script cannot show this menu.")
 return
end
local pg=player:WaitForChild("PlayerGui")
local input=game:GetService("UserInputService")
local tween=game:GetService("TweenService")
local gui=Instance.new("ScreenGui")
gui.Name="KamioMintLoading"
gui.ResetOnSpawn=false
gui.IgnoreGuiInset=true
gui.DisplayOrder=2147483647
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
gui.Enabled=true

local stopped=false
-- Screens the game creates for battle and cutscenes sit in PlayerGui at the
-- same top display order, so keep the menu in the executor's hidden UI layer.
local container=pg
local hidden=select(2,pcall(function() return gethui() end))
if typeof(hidden)=="Instance" then
 container=hidden
else
 local core=select(2,pcall(function() return game:GetService("CoreGui") end))
 if typeof(core)=="Instance" then
  local ok=pcall(function() gui.Parent=core end)
  if ok and gui.Parent==core then container=core end
 end
end
local attached=pcall(function() gui.Parent=container end)
if not attached or gui.Parent~=container then
 container=pg
 gui.Parent=pg
end

local function bringForward()
 if stopped then return end
 if gui.Parent~=container then
  local ok=pcall(function() gui.Parent=container end)
  if not ok or gui.Parent~=container then container=pg; gui.Parent=pg end
 end
 gui.Enabled=true
 if container~=pg then
  gui.DisplayOrder=2147483647
  return
 end
 local order=10000
 for _,other in ipairs(pg:GetChildren()) do
  if other~=gui and other:IsA("ScreenGui") and other.Enabled then
   order=math.max(order,other.DisplayOrder+1)
  end
 end
 gui.DisplayOrder=math.min(order,2147483647)
 local seen=false
 for _,other in ipairs(pg:GetChildren()) do
  if other==gui then
   seen=true
  elseif seen and other:IsA("ScreenGui") and other.Enabled and other.DisplayOrder>=gui.DisplayOrder then
   gui.Parent=nil
   gui.Parent=pg
   return
  end
 end
end
local rgb,xy=Color3.fromRGB,UDim2.fromOffset
local mint,white,muted=rgb(65,246,180),rgb(241,244,247),rgb(194,199,208)
local base,side,dark=rgb(12,13,16),rgb(17,18,22),rgb(22,23,28)
local line,field=rgb(39,41,48),rgb(33,35,41)
local selected,dim=rgb(20,51,43),rgb(168,175,188)
local regularFont,boldFont=Enum.Font.SourceSans,Enum.Font.SourceSansBold
pcall(function()
 regularFont,boldFont=Enum.Font.BuilderSansMedium,Enum.Font.BuilderSansBold
end)
local function new(kind,parent,props)
 local o=Instance.new(kind)
 for k,v in pairs(props) do o[k]=v end
 o.Parent=parent
 return o
end
local function round(o,r)
 new("UICorner",o,{CornerRadius=UDim.new(0,r)})
end
local function box(p,x,y,w,h,c,r,kind)
 local o=new(kind or "Frame",p,{Position=xy(x,y),Size=xy(w,h),BorderSizePixel=0,BackgroundColor3=c or dark,BackgroundTransparency=c and 0 or 1})
 if r then round(o,r) end
 return o
end
local originals=setmetatable({},{__mode="k"})
local redraw={}
local function label(p,s,x,y,w,h,size,c,bold,kind)
 local o=box(p,x,y,w,h,nil,nil,kind or "TextLabel")
 if kind=="TextBox" then o.Text=s else
  o.Text=tr(s)
  if type(s)=="string" and s~="" then originals[o]=s end
 end
 o.TextSize=math.max(12,size<=13 and size+1 or size)
 o.TextColor3=c or white
 o.Font=bold and boldFont or regularFont
 o.TextXAlignment=Enum.TextXAlignment.Left
 o.TextTruncate=Enum.TextTruncate.AtEnd
 return o
end
local function button(p,s,x,y,w,h,fn,c)
 local o=label(p,s,x,y,w,h,15,c,true,"TextButton")
 o.TextXAlignment=Enum.TextXAlignment.Center
 o.AutoButtonColor=false
 o.Activated:Connect(fn)
 round(o,7)
 o.MouseEnter:Connect(function() o.TextColor3=c==side and side or mint end)
 o.MouseLeave:Connect(function() o.TextColor3=c or white end)
 return o
end
local function solid(o,c)
 o.BackgroundColor3=c
 o.BackgroundTransparency=0
 return o
end
local function stroke(o)
 new("UIStroke",o,{Color=line,ApplyStrokeMode=Enum.ApplyStrokeMode.Border})
end
local function tint(object,properties)
 tween:Create(object,TweenInfo.new(.15,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),properties):Play()
end
-- Icons use native UI shapes, independent of font coverage and asset loading.
local function icon(parent,key,x,y,color)
 local holder=box(parent,x,y,20,20)
 holder.Name="Icon"
 local function bar(cx,cy,w,h,angle)
  local part=box(holder,cx,cy,w,h,color,20)
  part.AnchorPoint=Vector2.new(.5,.5)
  part.Rotation=angle or 0
  return part
 end
 local function lineTo(ax,ay,bx,by)
  local dx,dy=bx-ax,by-ay
  bar((ax+bx)/2,(ay+by)/2,math.sqrt(dx*dx+dy*dy)+1,2,math.deg(math.atan2(dy,dx)))
 end
 if key=="home" then
  lineTo(2,9,10,2) lineTo(10,2,18,9)
  bar(4,13,2,10) bar(16,13,2,10)
  bar(10,17,14,2) bar(10,15,2,5)
 elseif key=="person" then
  bar(10,6,8,8) bar(10,15,15,7)
 elseif key=="leaf" then
  lineTo(2,18,13,7)
  lineTo(5,14,4,10) lineTo(4,10,7,6) lineTo(7,6,17,3)
  lineTo(17,3,15,13) lineTo(15,13,11,16) lineTo(11,16,6,15)
 elseif key=="compass" then
  lineTo(3,17,8,6) lineTo(8,6,17,3)
  lineTo(17,3,13,13) lineTo(13,13,3,17)
  bar(10,10,4,4)
 elseif key=="pulse" then
  lineTo(1,11,5,11) lineTo(5,11,8,3) lineTo(8,3,12,17)
  lineTo(12,17,15,9) lineTo(15,9,19,9)
 elseif key=="keys" then
  bar(10,4,18,2) bar(10,16,18,2) bar(1,10,2,13) bar(19,10,2,13)
  for i=0,2 do bar(6+i*4,8,2,2) end
  bar(10,12,8,2)
 elseif key=="search" then
  for i=0,11 do
   local a,b=i*math.pi/6,(i+1)*math.pi/6
   lineTo(8+6*math.cos(a),8+6*math.sin(a),8+6*math.cos(b),8+6*math.sin(b))
  end
  lineTo(13,13,18,18)
 elseif key=="spark" then
  bar(10,10,2,18)
  bar(10,10,16,2)
  bar(10,10,5,11)
  bar(10,10,10,5)
  bar(10,10,7,7)
 elseif key=="up" then
  lineTo(10,3,10,18)
  lineTo(5,8,10,3)
  lineTo(15,8,10,3)
 elseif key=="eye" then
  for i=0,11 do
   local a,b=i*math.pi/6,(i+1)*math.pi/6
   lineTo(10+9*math.cos(a),10+6*math.sin(a),10+9*math.cos(b),10+6*math.sin(b))
  end
  bar(10,10,5,5)
 elseif key=="crossed" then
  for _,sign in ipairs({-1,1}) do
   lineTo(10-7*sign,17,10+7*sign,3)
   lineTo(10-7*sign,12,10-2*sign,17)
   lineTo(10+4*sign,4,10+7*sign,3)
  end
 elseif key=="bars" then
  for i=0,2 do bar(10-2*i,5+5*i,16-4*i,2) end
 elseif key=="gear" then
  for i=0,7 do
   local a=i*math.pi/4
   bar(10+7*math.cos(a),10+7*math.sin(a),4,3,i*45)
   bar(10+5*math.cos(a),10+5*math.sin(a),3,5,i*45)
  end
 elseif key=="down" then
  lineTo(5,8,10,13)
  lineTo(10,13,15,8)
 elseif key=="close" then
  bar(10,10,15,2,45)
  bar(10,10,15,2,-45)
 elseif key=="minus" then
  bar(10,10,13,2)

 end
 return holder
end
local function recolor(holder,color)
 for _,piece in ipairs(holder:GetChildren()) do piece.BackgroundColor3=color end
end
local function actionIcon(btn,key)
 local holder=icon(btn,key,7,7,white)
 btn.MouseEnter:Connect(function() recolor(holder,mint) end)
 btn.MouseLeave:Connect(function() recolor(holder,white) end)
end
local function centerText(parent,s,x,y,w,h,n,c)
 local t=label(parent,s,x,y,w,h,n,c,true)
 t.TextXAlignment=Enum.TextXAlignment.Center
 return t
end
local guiInset=36
pcall(function() guiInset=game:GetService("GuiService"):GetGuiInset().Y end)
guiInset=math.max(guiInset,36)
local root=box(gui,0,0,0,0)
root.Name="Surface"
root.Size=UDim2.fromScale(1,1)
local win=box(root,0,0,836,550,base,13)
win.Name="Window"
win.Visible=true
win.AnchorPoint=Vector2.new(.5,.5)
win.Position=UDim2.fromScale(.5,.5)
stroke(win)
win.UIStroke.Color=rgb(57,59,65)
local scale=new("UIScale",win,{})
local nav=box(win,0,0,180,550,side,13)
box(nav,153,0,27,550,side)
box(nav,179,0,1,550,line)
local brand=box(win,16,15,33,33)
local function slash(x,y,w,h,r)
 local part=box(brand,x,y,w,h,mint,2)
 part.AnchorPoint=Vector2.new(.5,.5)
 part.Rotation=r
end
slash(7,16,6,24,12)
slash(20,11,22,6,-41)
slash(20,23,17,6,46)
label(win,"Kamio",56,14,77,34,21,white,true)
local version=solid(centerText(win,trainers.version,124,22,48,18,11,mint),selected)
round(version,5)
box(nav,15,62,150,1,line)
box(nav,15,482,150,1,line)
local status=box(nav,14,494,157,42)
local avatar=box(status,0,3,36,36,selected,20)
centerText(avatar,string.upper(player.Name:sub(1,1)),0,0,36,36,16,mint)
local edge=box(status,25,26,14,14,side,8)
local dot=box(edge,3,3,8,8,muted,6)
label(status,player.DisplayName,47,0,108,22,13,white,true)
local state=label(status,"Idle",47,22,54,18,11,muted)
local meter=label(status,"",98,22,54,18,11,muted)
meter.TextXAlignment=Enum.TextXAlignment.Right
local function watch(key,initial,fn)
 gui:SetAttribute(key,initial)
 local function sync() fn(gui:GetAttribute(key)) end
 gui:GetAttributeChangedSignal(key):Connect(sync)
 sync()
end
watch("Status","Idle",function(v) state.Text=tostring(v) dot.BackgroundColor3=v=="Idle" and muted or mint end)
local title=label(win,"Farming",199,4,270,33,21,white,true)
local author=label(win,"",199,35,270,21,12,muted)
local function statusText(value)
 author.Text=tostring(value or "")
 gui:SetAttribute("Status",author.Text:match("^([^•]+)") or "Idle")
end
statusText(config.Author)
local searchShell=box(win,479,15,210,34,side,8)
stroke(searchShell)
icon(searchShell,"search",10,7,dim)
local search=label(searchShell,"",38,0,162,34,13,white,false,"TextBox")
search.Focused:Connect(function() tint(searchShell.UIStroke,{Color=mint}) end)
search.FocusLost:Connect(function() tint(searchShell.UIStroke,{Color=line}) end)
search.PlaceholderText=tr("Search controls")
search.PlaceholderColor3=dim
search.ClearTextOnFocus=false
local body=box(win,196,65,632,472,nil,nil,"ScrollingFrame")
body.Name="Controls"
body.CanvasSize=xy(0,0)
body.ScrollBarThickness=3
body.ScrollBarImageColor3=rgb(76,79,87)
body.ScrollingDirection=Enum.ScrollingDirection.Y
local panelScale,dialogScale,panel
local confirming=false
local drag,start,origin,slide
local connections={}
local function listen(event,fn)
 table.insert(connections,event:Connect(fn))
end
local function cleanup()
 if stopped then return end
 stopped=true
 drag,slide=nil,nil
 for _,connection in ipairs(connections) do connection:Disconnect() end
 table.clear(connections)
 emit("destroy")
end
gui.Destroying:Connect(cleanup)

-- Keep the main window's drag limits independent of the floating shortcuts.
local function fit(pos)
 local size=root.AbsoluteSize
 if size.X<1 or size.Y<1 then return end
 local factor=math.clamp(math.min((size.X-12)/836,(size.Y-12)/550),.01,1)
 scale.Scale=factor
 if panelScale then panelScale.Scale=math.clamp(math.min((size.X-16)/262,(size.Y-16)/202),.1,1) end
 if dialogScale then dialogScale.Scale=math.clamp(math.min((size.X-16)/360,(size.Y-16)/176),.1,1) end
 local x,y=418*factor,275*factor
 local px=math.round(pos and pos.X or size.X/2)
 local py=math.round(pos and pos.Y or size.Y/2)
 win.Position=xy(math.clamp(px,x,math.max(x,size.X-x)),math.clamp(py,y,math.max(y,size.Y-y)))
end
local function center() fit(nil) end
root:GetPropertyChangedSignal("AbsoluteSize"):Connect(center)
center()
win.ZIndex=6
local function setWindow(show)
 if stopped or confirming then return end
 drag,slide=nil,nil
 body.ScrollingEnabled=true
 if show then bringForward() end
 if win.Visible~=show then
  win.Visible=show
  emit(show and "open" or "close")
 end
end
local minimize=solid(button(win,"",741,15,34,34,function() setWindow(false) end),side)
minimize.Name="Minimize"
actionIcon(minimize,"minus")
local open=solid(button(root,"K",12,guiInset+8,44,44,function() setWindow(true) end,mint),side)
open.TextSize=21
open.Name="Restore"
open.Visible=false
open.ZIndex=7
win:GetPropertyChangedSignal("Visible"):Connect(function() open.Visible=not win.Visible end)

local shade=box(root,0,0,0,0,rgb(0,0,0),nil,"TextButton")
shade.Name="ExitConfirmation"
shade.Size=UDim2.fromScale(1,1)
shade.BackgroundTransparency=.38
shade.Text=""
shade.AutoButtonColor=false
shade.Active=true
shade.Visible=false
shade.ZIndex=10
local dialog=box(shade,0,0,360,176,dark,13)
dialog.AnchorPoint=Vector2.new(.5,.5)
dialog.Position=UDim2.fromScale(.5,.5)
dialogScale=new("UIScale",dialog,{Scale=1})
stroke(dialog)
label(dialog,"Exit Kamio?",22,15,314,32,20,white,true)
label(dialog,"This will close the menu and stop the script.",22,54,320,21,13,white)
label(dialog,"Run the script again to reopen Kamio.",22,77,320,21,13,muted)
local function confirmation(on)
 if stopped then return end
 confirming=on
 drag,slide=nil,nil
 body.ScrollingEnabled=true
 win.Interactable=not on
 panel.Interactable=not on
 shade.Visible=on
end
local cancel=solid(button(dialog,"Cancel",20,118,154,38,function() confirmation(false) end),field)
cancel.Name="Cancel"
local exit=solid(button(dialog,"Exit Kamio",186,118,154,38,function()
 if not confirming or stopped then return end
 cleanup()
 gui:Destroy()
end,side),rgb(255,124,129))
exit.Name="ConfirmExit"
local close=solid(button(win,"",783,15,34,34,function() confirmation(true) end),side)
close.Name="Exit"
actionIcon(close,"close")

local booted=false
local function recover()
 if stopped then return end
 if confirming then confirmation(false) end
 root.Visible=true
 if config.StartHidden and not booted then
  setWindow(false)
  open.Visible=true
 else
  setWindow(true)
 end
 booted=true
 center()
end
local service=game:GetService("GuiService")
listen(service.MenuClosed,function()
 if stopped then return end
 bringForward()
 root.Visible=true
 if win.Visible then
  fit(Vector2.new(win.Position.X.Offset,win.Position.Y.Offset))
 else
  open.Visible=true
 end
end)
listen(service.MenuOpened,function()
 if stopped then return end
 bringForward()
 root.Visible=true
 if not win.Visible then open.Visible=true end
end)
listen(pg.ChildAdded,function(other)
 if stopped or other==gui or not other:IsA("ScreenGui") then return end
 bringForward()
end)
pcall(function()
 listen(player:GetAttributeChangedSignal("InBattle"),bringForward)
end)
if container~=pg then
 pcall(function()
  listen(container.ChildAdded,function(other)
   if stopped or other==gui then return end
   bringForward()
  end)
 end)
end
local function pressed(i)
 return not confirming and not stopped and (i.UserInputType==Enum.UserInputType.MouseButton1 or i.UserInputType==Enum.UserInputType.Touch)
end
local grip=box(win,12,1,451,61)
grip.Active=true
grip.InputBegan:Connect(function(i)
 if pressed(i) then
  drag=i start=i.Position origin=Vector2.new(win.Position.X.Offset,win.Position.Y.Offset)
 end
end)

listen(input.InputChanged,function(i)
 local active=drag or slide and slide.input
 if not active or not (i==active or (active.UserInputType==Enum.UserInputType.MouseButton1 and i.UserInputType==Enum.UserInputType.MouseMovement)) then return end
 if drag then fit(origin+Vector2.new(i.Position.X-start.X,i.Position.Y-start.Y))
 else slide.update(i.Position.X) end
end)
listen(input.InputEnded,function(i)
 if drag==i then drag=nil end
 if slide and slide.input==i then slide=nil body.ScrollingEnabled=true end
end)
listen(input.InputBegan,function(i,used)
 if used or input:GetFocusedTextBox() then return end
 if i.KeyCode==Enum.KeyCode.Home then recover()
 elseif i.KeyCode==Enum.KeyCode.RightShift then setWindow(not win.Visible) end
end)
local pages,links={},{}
local current="Farming"
local render
local sectionIcons={Encounters="crossed",Movement="up",Profile="person",Players="person",Monitor="pulse",Interface="gear",Session="bars",Location="compass",Display="eye",Shortcuts="keys",Welcome="home",Speeds="pulse",Methods="gear"}
local function section(p,heading,column)
 local frame=box(body,2,2,304,42,dark,10)
 frame.Visible=false
 stroke(frame)
 icon(frame,sectionIcons[heading] or "spark",15,11,mint)
 label(frame,heading,44,0,212,42,15,white,true)
 box(frame,14,41,276,1,line)
 local group={frame=frame,rows={},key=string.lower(heading),column=column or 1}
 local arrow=icon(frame,"down",271,11,dim)
 group.arrow=arrow
 local headingButton=button(frame,"",0,0,304,42,function()
  group.closed=not group.closed
  render()
 end)
 headingButton.Name="Disclosure"
 headingButton.MouseEnter:Connect(function() recolor(arrow,mint) end)
 headingButton.MouseLeave:Connect(function() recolor(arrow,dim) end)
 table.insert(p.sections,group)
 return group
end
local empty=label(body,"No matching controls",12,10,500,40,14,muted)
render=function()
 local q=string.lower(search.Text)
 local y={2,2}
 title.Text=tr(current)
 for name,p in pairs(pages) do
  local active=name==current
  for _,group in ipairs(p.sections) do
   local offset=42
   local matched=false
   local collapsed=group.closed and q==""
   local last
   for _,r in ipairs(group.rows) do
    local show=active and not r.frame:GetAttribute("HiddenControl") and (string.find(group.key,q,1,true)~=nil or string.find(r.key,q,1,true)~=nil)
    matched=matched or show
    r.frame.Visible=show and not collapsed
    if r.frame.Visible then
     r.frame.Position=xy(3,offset)
     offset+=r.frame.Size.Y.Offset
     r.rule.Visible=true
     last=r
    end
   end
   if last then last.rule.Visible=false end
   group.frame.Visible=matched
   if matched then
    local col=group.column
    tint(group.arrow,{Rotation=collapsed and -90 or 0})
    group.frame.Position=xy(2+(col-1)*316,y[col])
    group.frame.Size=xy(304,offset+(collapsed and 0 or 5))
    y[col]+=group.frame.Size.Y.Offset+12
   end
  end
 end
 local bottom=math.max(y[1],y[2])
 empty.Visible=bottom==2
 body.CanvasSize=xy(0,math.max(0,bottom-9))
 for name,b in pairs(links) do
  tint(b,{BackgroundTransparency=name==current and 0 or 1})
  b.Caption.TextColor3=name==current and white or muted
  b.Mark.Visible=name==current
  recolor(b.Icon,name==current and mint or muted)
 end
end
local function row(p,s,h,extra)
 local group=p.target
 local height=h or 43
 local f=box(group.frame,3,0,298,height,dark,6)
 local rule=box(f,11,0,276,1,line)
 rule.Position=UDim2.new(0,11,1,-1)
 label(f,s,12,0,274,height,13,white,false).Name="Caption"
 f.MouseEnter:Connect(function() tint(f,{BackgroundColor3=rgb(28,30,35)}) end)
 f.MouseLeave:Connect(function() tint(f,{BackgroundColor3=dark}) end)
 table.insert(group.rows,{key=string.lower(s.." "..(extra or "")),frame=f,rule=rule})
 return f,group.rows[#group.rows]
end

-- Keep the reference shortcut panel in sync with the original switches.
gui:SetAttribute("ShowKeybinds",false)
local quick={}
listen(input.InputBegan,function(i,used)
 if used or stopped or confirming or input:GetFocusedTextBox() then return end
 if i.KeyCode==Enum.KeyCode.F4 then
  gui:SetAttribute("ShowKeybinds",not gui:GetAttribute("ShowKeybinds"))
 elseif quick[i.KeyCode] then quick[i.KeyCode]() end
end)
local elapsed,frames=0,0
listen(runService.RenderStepped,function(dt)
 elapsed+=dt frames+=1
 if elapsed>=.5 then
  meter.Text=math.round(frames/elapsed).." FPS"
  frames,elapsed=0,0
 end
end)
-- Floating shortcut panel. All controls share the existing client attributes.
panel=box(root,0,0,262,202,side,15)
panel.Name="Keybinds"
panel.Visible=false
panel.ZIndex=5
stroke(panel)
panelScale=new("UIScale",panel,{Scale=1})
local handle=box(panel,0,0,220,43)
handle.Active=false
icon(handle,"keys",13,12,mint)
label(handle,"Keybinds",42,0,170,44,15,white,true)
local hidePanel=button(panel,"",222,5,34,34,function()
 gui:SetAttribute("ShowKeybinds",false)
end)
actionIcon(hidePanel,"close")
local function bindRow(index,name,keyText,attribute)
 local y=44+(index-1)*38
 local item=button(panel,"",8,y,246,36,function()
  if attribute then
   local action=quick[Enum.KeyCode[keyText]]
   if action then action() end
  else
   setWindow(not win.Visible)
  end
 end)
 item.Name=name
 item.BackgroundColor3=field
 item.MouseEnter:Connect(function() tint(item,{BackgroundTransparency=.4}) end)
 item.MouseLeave:Connect(function() tint(item,{BackgroundTransparency=1}) end)
 local light=box(item,8,15,6,6,muted,6)
 light.Name="Indicator"
 local caption=label(item,name,25,0,122,36,13,white)
 local badge=solid(label(item,keyText,159,5,82,26,12,white),field)
 badge.TextXAlignment=Enum.TextXAlignment.Center
 badge.Font=boldFont
 round(badge,5)
 local function refresh()
  local enabled=win.Visible
  if attribute then enabled=gui:GetAttribute(attribute) end
  light.BackgroundColor3=enabled and mint or rgb(84,90,96)
  caption.TextColor3=enabled and white or muted
 end
 if attribute then
  gui:GetAttributeChangedSignal(attribute):Connect(refresh)
 else
  win:GetPropertyChangedSignal("Visible"):Connect(refresh)
 end
 refresh()
end
bindRow(1,"Menu","RShift")
bindRow(2,"Fly","F1","Fly")
bindRow(3,"WalkSpeed","F2","WalkSpeedEnabled")
bindRow(4,"NoClip","F3","NoClip")
panel.AnchorPoint=Vector2.new(1,0)
panel.Position=UDim2.new(1,-8,0,guiInset+8)
local function showPanel()
 panel.Visible=gui:GetAttribute("ShowKeybinds")
 if panel.Visible then
  local rightLimit=root.AbsoluteSize.X-280
  local half=418*scale.Scale
  if rightLimit>=half*2 and win.Position.X.Offset+half>rightLimit then
   fit(Vector2.new(rightLimit-half,win.Position.Y.Offset))
  end
 end
end
gui:GetAttributeChangedSignal("ShowKeybinds"):Connect(showPanel)
showPanel()
local quickKeys=solid(button(win,"",699,15,34,34,function()
 gui:SetAttribute("ShowKeybinds",not gui:GetAttribute("ShowKeybinds"))
end),side)
local keysIcon=icon(quickKeys,"keys",7,7,muted)
local function keyColor()
 local on=gui:GetAttribute("ShowKeybinds")
 recolor(keysIcon,on and mint or muted)
 tint(quickKeys,{BackgroundColor3=on and selected or side})
end
gui:GetAttributeChangedSignal("ShowKeybinds"):Connect(keyColor)
quickKeys.MouseEnter:Connect(function() recolor(keysIcon,mint) end)
quickKeys.MouseLeave:Connect(function() keyColor() end)
keyColor()

local rail=box(nav,0,64,180,416,nil,nil,"ScrollingFrame")
rail.ScrollBarThickness=3
rail.ScrollBarImageColor3=line
rail.ScrollingDirection=Enum.ScrollingDirection.Y
local groups={
 {"",{"Overview"}},
 {"Player",{"Movement","Player ESP"}},
 {"Anímon",{"Farming","Trainers","Battle","Catching","Quests & Items","Travel","Submarine","Pawn Shop","Events","Arcade","Auto Roll","Boss Hunt"}},
 {"Preferences",{"Settings"}},
}
local icons={"pulse","person","eye","leaf","person","crossed","spark","bars","compass","compass","spark","spark","keys","pulse","crossed","gear"}
local function arrange()
 local y=6
 for _,g in ipairs(groups) do
  if g.header then
   g.header.Position=xy(19,y)
   g.header.Text=tr(g[1])
   g.arrow.Rotation=g.closed and -90 or 0
   y+=30
  end
  for _,name in ipairs(g[2]) do
   local b=links[name]
   b.Visible=not g.closed
   b.Position=xy(10,y)
   if b.Visible then y+=39 end
  end
  y+=8
 end
 rail.CanvasSize=xy(0,y)
end
local idx=0
for _,g in ipairs(groups) do
 if g[1]~="" then
  g.header=button(rail,g[1],0,0,145,30,function() g.closed=not g.closed arrange() end,dim)
  g.header.TextXAlignment=Enum.TextXAlignment.Left
  g.header.TextSize=12
  g.arrow=icon(g.header,"down",123,5,dim)
 end
 for _,name in ipairs(g[2]) do
  idx+=1
  local b=solid(button(rail,"",0,0,160,36,function()
   current=name search.Text="" body.CanvasPosition=Vector2.zero render()
   body.Position=xy(196,71) tint(body,{Position=xy(196,65)})
  end,muted),selected)
  b.TextXAlignment=Enum.TextXAlignment.Left
  b.TextSize=13
  b.MouseEnter:Connect(function() if current~=name then tint(b,{BackgroundTransparency=.58}) end end)
  b.MouseLeave:Connect(function() tint(b,{BackgroundTransparency=current==name and 0 or 1}) end)
  box(b,0,8,3,20,mint,4).Name="Mark"
  icon(b,icons[idx],12,8,muted)
  label(b,name,42,0,115,36,13,muted,false).Name="Caption"
  b.MouseEnter:Connect(function() b.Caption.TextColor3=mint end)
  b.MouseLeave:Connect(function() b.Caption.TextColor3=current==name and white or muted end)
  links[name]=b
 end
end
search:GetPropertyChangedSignal("Text"):Connect(function() body.CanvasPosition=Vector2.zero render() end)
arrange()

local sections={
 Overview={{"Live status",1},{"World & events",2,"World & events"},{"Help",1,"Reading this panel"}},
 Farming={{"Encounters",1},{"Travel & range",2,"Encounter Area"},{"Unit Mode",2,"Farm Unit Area"},{"Recovery",1,"Auto Heal"}},
 Trainers={{"Trainers",1},{"Session",2,"Auto NPC"}},
 Battle={{"Battle",1},{"Alerts",2,"Discord Webhook"},{"Display",2,"Show Damage"},{"Automation",1,"Auto Swap"}},
 Catching={{"Catch settings",1},{"Catch targets",2,"Catch Area"},{"Shinies",2,"Auto Catch Shinies"}},
 ["Quests & Items"]={{"Rewards",1},{"Items",1,"Auto Collect"},{"Side quests",2,"Side Quest"}},
 Travel={{"Location",1},{"Destinations",2,"Teleport to Pawn"},{"Routes",2,"Destination"}},
 Submarine={{"Travel",1},{"Diving",2,"Diving"},{"Diving",2,"Refresh Diving"}},
 ["Pawn Shop"]={{"Shop",1},{"Purchase",2,"Auto Buy"},{"Stock",2,"Pawn Item"},{"Limits",2,"Pawn Quantity"}},
 Movement={{"Movement",1},{"Walk speed",2,"Custom Walk Speed"}},
 Events={{"Display",1},{"Collection",2,"Auto Collect"}},
 Arcade={{"AniDance",1},{"Karoo Run",2,"Teleport to Karoo"}},
 ["Player ESP"]={{"Players",1},{"Display",2,"Color"}},
 Settings={{"Interface",1},{"Performance",1,"Anti-AFK"},{"Session",2,"Save Now"}},
 ["Auto Roll"]={{"Session",1},{"Stats",2,"Stat"}},
 ["Boss Hunt"]={{"Monitor",1},{"Giant",1,"Auto Hunt Giant"},{"Dabura",2,"Auto Hunt Dabura"},{"St. Nicholas",1,"Auto Hunt St. Nicholas"},{"Krampus",1,"Auto Hunt Krampus"},{"Raid",2,"Auto Hunt Raid"},{"Travel",2,"Auto Hop"}},
}
local function route(p,s)
 if not sections[p.name] then sections[p.name]={{p.name,1}} end
 for _,entry in ipairs(sections[p.name]) do
  if not entry[3] or s:sub(1,#entry[3])==entry[3] then
   if not entry[3] and p.target then continue end
   if not p.groups[entry] then p.groups[entry]=section(p,entry[1],entry[2]) end
   p.target=p.groups[entry]
   break
  end
 end
end
local function invoke(opt,...)
 if stopped or not opt.Callback then return end
 local ok,err=pcall(opt.Callback,...)
 if not ok then warn("[Kamio] "..opt.Title.." - "..tostring(err)) end
end
local measure=game:GetService("TextService")
local function wrap(t,w)
 t.TextWrapped=true
 t.TextTruncate=Enum.TextTruncate.None
 local bounds=measure:GetTextSize(t.Text,t.TextSize,t.Font,Vector2.new(w-6,100000))
 local h=math.max(18,bounds.Y+4)
 t.Size=xy(w,h)
 return h
end
local function control(p,opt,width,space)
 route(p,opt.Title)
 local f,record=row(p,opt.Title,43,opt.Desc)
 local cap=f.Caption
 local desc=label(f,opt.Desc or "",12,0,274,18,12,muted)
 local function resize()
  local top=math.max(34,wrap(cap,width)+12)
  cap.Position=xy(12,(top-cap.Size.Y.Offset)/2)
  desc.Visible=desc.Text~=""
  desc.Position=xy(12,top-2)
  local h=top+(desc.Visible and wrap(desc,274)+5 or 0)
  h=math.max(43,h+(space or 4))
  f.Size=xy(298,h)
  record.key=(opt.Title.." "..cap.Text.." "..desc.Text):lower()
  return h
 end
 table.insert(redraw,resize)
 return f,resize(),resize,desc
end
local hotkeys={Fly={"Fly","F1"},["Custom Walk Speed"]={"WalkSpeedEnabled","F2"},Noclip={"NoClip","F3"}}
local methods={}
function methods:Toggle(opt)
 local key=self.name=="Movement" and hotkeys[opt.Title]
 local f,h=control(self,opt,key and 171 or 230)
 local y=opt.Desc and 9 or 12
 local on=opt.Value==true
 if key then
  round(solid(centerText(f,key[2],195,y-2,38,23,12,muted),field),5)
 end
 local track=box(f,248,y,37,20,field,20)
 local knob=box(track,3,3,14,14,muted,20)
 local function paint()
  if key then gui:SetAttribute(key[1],on) end
  tint(track,{BackgroundColor3=on and mint or rgb(63,66,76)})
  tint(knob,{BackgroundColor3=on and side or rgb(214,218,224),Position=xy(on and 20 or 3,3)})
 end
 local function flip()
  on=not on
  paint()
  invoke(opt,on)
 end
 if key then quick[Enum.KeyCode[key[2]]]=flip end
 button(f,"",0,0,298,h-1,flip).Name="Switch"
 table.insert(redraw,function() f.Switch.Size=xy(298,f.Size.Y.Offset-1) end)
 paint()
 return {Set=function(_,v) if on~=(v==true) then on=v==true paint() end end}
end
function methods:Button(opt)
 local f,h=control(self,opt,242)
 centerText(f,"›",258,0,28,35,20,mint)
 local action=button(f,"",0,0,298,h-1,function() invoke(opt) end)
 table.insert(redraw,function() action.Size=xy(298,f.Size.Y.Offset-1) end)
 return {}
end
function methods:Paragraph(opt)
 local f,_,resize,desc=control(self,opt,274)
 f.Caption.Font=boldFont
 resize()
 local function change(t,v)
  v=tostring(v or "")
  originals[t]=v
  v=tr(v)
  if t.Text==v then return end
  t.Text=v
  resize()
  if current==self.name then render() end
 end
 return {SetDesc=function(_,v) change(desc,v) end,SetTitle=function(_,v) change(f.Caption,v) end}
end
function methods:Input(opt)
 local f,h=control(self,opt,274,42)
 local shell=box(f,12,h-39,274,30,field,7)
 table.insert(redraw,function() shell.Position=xy(12,f.Size.Y.Offset-39) end)
 local t=label(shell,tostring(opt.Value or ""),9,0,256,30,13,white,false,"TextBox")
 t.PlaceholderText=opt.Placeholder or ""
 t.PlaceholderColor3=dim
 t.ClearTextOnFocus=false
 t.FocusLost:Connect(function() invoke(opt,t.Text) end)
 return {Set=function(_,v) t.Text=tostring(v or "") end}
end
function methods:Slider(opt)
 local spec=opt.Value
 local lo,hi=spec.Min,spec.Max
 local value=math.clamp(tonumber(spec.Default) or lo,lo,hi)
 route(self,opt.Title)
 local f=row(self,opt.Title,57)
 f.Caption.Size=xy(213,32)
 local val=label(f,"",228,0,57,32,12,mint,true)
 val.TextXAlignment=Enum.TextXAlignment.Right
 local track=box(f,18,38,261,4,rgb(60,64,72),4)
 local fill=box(track,0,0,0,4,mint,4)
 local knob=box(track,0,-4,12,12,white,8)

 local function paint(n)
  value=math.clamp(tonumber(n) or value,lo,hi)
  local a=(value-lo)/math.max(1,hi-lo)
  fill.Size=UDim2.fromScale(a,1)
  knob.Position=UDim2.new(a,-6,0,-4)

  val.Text=tostring(math.round(value))
 end
 paint(value)
 local hit=box(f,6,24,285,33)
 hit.Active=true
 hit.InputBegan:Connect(function(i)
  if not pressed(i) then return end
  local function update(x)

   local a=math.clamp((x-track.AbsolutePosition.X)/math.max(1,track.AbsoluteSize.X),0,1)
   local n=math.round(lo+a*(hi-lo))
   if value~=n then paint(n) invoke(opt,n) end
  end
  body.ScrollingEnabled=false
  slide={input=i,update=update}
  update(i.Position.X)
 end)

 return {Set=function(_,v) paint(v) end}
end
local function sameList(a,b)
   if #a~=#b then return false end
   for i=1,#a do
    if a[i]~=b[i] then return false end
   end
   return true
  end


function methods:Dropdown(opt)
 local multi=opt.Multi==true
 local values=table.clone(opt.Values or {})
 local inline=not opt.Desc and measure:GetTextSize(opt.Title,14,regularFont,Vector2.new(1000,100)).X<=100
 local frame,baseHeight,resize=control(self,opt,inline and 104 or 274,inline and 4 or 42)
 local bx,bw=inline and 117 or 12,inline and 168 or 274
 if inline then frame.Caption.Position=xy(12,0) frame.Caption.Size=xy(104,43) end
 local menu=box(frame,12,baseHeight,274,0,side,7,"ScrollingFrame")
 menu.Visible=false
 menu.ScrollBarThickness=3
 menu.ScrollBarImageColor3=muted
 menu.ScrollingDirection=Enum.ScrollingDirection.Y
 local function layout()
  local h=math.min(198,math.max(33,#values*33))
  menu.Size=xy(274,h)
  frame.Size=xy(298,baseHeight+(menu.Visible and h+8 or 0))
  render()
 end
 local b=solid(button(frame,"",bx,inline and 7 or baseHeight-39,bw,30,function()
  menu.Visible=not menu.Visible
  layout()
 end),field)
 local caption=label(b,"",10,0,bw-47,30,13,white)
 local arrow=icon(b,"down",bw-28,5,muted)
 menu:GetPropertyChangedSignal("Visible"):Connect(function() tint(arrow,{Rotation=menu.Visible and 180 or 0}) end)
local chosen=""
   local selections={}
   if multi then
    if type(opt.Value)=="table" then
     for _,v in ipairs(opt.Value) do
      if type(v)=="string" then table.insert(selections,v) end
     end
    end
   elseif opt.Value~=nil then
    chosen=(type(opt.Value)=="table" and tostring(opt.Value[1] or "")) or tostring(opt.Value)
   end

   local function captionText()
    if multi then
     if #selections==0 then
      caption.Text=tr("Select")
     elseif #selections==1 then
      caption.Text=tr(tostring(selections[1]))
     else
      caption.Text=tr("Select").." ("..#selections..")"
     end
    else
     caption.Text=tr(chosen~="" and chosen or "Select")
    end
   end


 local items={}
 local function rebuild()
  for _,item in ipairs(items) do item:Destroy() end
  table.clear(items)
  menu.CanvasSize=xy(0,#values*33)
  if #values==0 then table.insert(items,centerText(menu,"No options",0,0,270,33,13,dim)) end
  for i,v in ipairs(values) do
   local item=button(menu,tostring(v),2,(i-1)*33,266,33,function()
    if multi then
     local idx=table.find(selections,v)
     if idx then table.remove(selections,idx) else table.insert(selections,v) end
     rebuild()
     captionText()
     invoke(opt,table.clone(selections))
    else
     local changed=chosen~=v
     chosen=v
     menu.Visible=false
     layout()
     if changed then rebuild() captionText() invoke(opt,v) end
    end
   end)
   item.TextSize=13
   item.BackgroundColor3=selected
   item.BackgroundTransparency=((multi and table.find(selections,v)) or chosen==v) and 0 or 1
   table.insert(items,item)
  end
 end
 rebuild()
 captionText()
local handle={}
   table.insert(redraw,function()
    baseHeight=resize()
    if inline then frame.Caption.Position=xy(12,0);frame.Caption.Size=xy(104,43) end
    menu.Position=xy(12,baseHeight)
    b.Position=xy(bx,inline and 7 or baseHeight-39)
    captionText()
    layout()
   end)
   function handle:Show(enabled)
    frame:SetAttribute("HiddenControl",not enabled)
    if not enabled then menu.Visible=false end
    layout()
   end
   function handle:Refresh(list)
    values=table.clone(list or {})
    if multi then
     local kept={}
     for _,v in ipairs(selections) do
      if table.find(values,v) then table.insert(kept,v) end
     end
     selections=kept
    elseif chosen~="" and not table.find(values,chosen) then
     chosen=""
    end
    rebuild()
    captionText()

  layout()
 end
function handle:Select(value)
    if multi then
     local nextList={}
     if type(value)=="table" then
      for _,v in ipairs(value) do
       if type(v)=="string" and not table.find(nextList,v) then table.insert(nextList,v) end
      end
     elseif type(value)=="string" and value~="" then
      nextList={value}
     end
     if not sameList(nextList,selections) then
      selections=nextList
      rebuild()
      captionText()
      invoke(opt,table.clone(selections))
     end
    else
     local v=type(value)=="table" and value[1] or value
     if type(v)=="string" and v~=chosen then
      chosen=v
      rebuild()
      captionText()
      invoke(opt,v)
     end
    end
   end
   function handle:Set(value)
    handle:Select(value)
   end
   return handle
  end


local order={}
local api={UIElements={Main=win},ToggleKeys=true}
function api:Tab(info)
 local p=setmetatable({name=info.Title,groups={},sections={}},{__index=methods})
 pages[p.name]=p
 table.insert(order,p.name)
 if p.name=="Settings" then
  local settings=section(p,"Interface",2)
  local view={target=settings}
  local f=row(view,"Show Keybinds")
  f.Caption.Size=xy(171,43)
  round(solid(centerText(f,"F4",195,10,38,23,12,muted),field),5)
  local track=box(f,248,12,37,20,field,20)
  local knob=box(track,3,3,14,14,muted,20)
  local function sync()
   local on=gui:GetAttribute("ShowKeybinds")
   tint(track,{BackgroundColor3=on and mint or rgb(63,66,76)})
   tint(knob,{BackgroundColor3=on and side or rgb(214,218,224),Position=xy(on and 20 or 3,3)})
  end
  gui:GetAttributeChangedSignal("ShowKeybinds"):Connect(sync)
  sync()
  button(f,"",0,0,298,42,function() gui:SetAttribute("ShowKeybinds",not panel.Visible) end)
  local position=row(view,"Window position")
  position.Caption.Size=xy(175,43)
  solid(button(position,"Center",196,7,89,29,center,mint),field)
 end
 return p
end
function api:RefreshLanguage()
 for object,original in pairs(originals) do
  if object.Parent then object.Text=tr(original) end
 end
 search.Text=""
 search.PlaceholderText=tr("Search controls")
 for _,fn in ipairs(redraw) do fn() end
 arrange()
 render()
end
function api:SelectTab(index)
 current=order[index] or current
 search.Text=""
 body.CanvasPosition=Vector2.zero
 render()
end
function api:OnDestroy(fn) table.insert(callbacks.destroy,fn) end
function api:OnOpen(fn) table.insert(callbacks.open,fn) end
function api:OnClose(fn) table.insert(callbacks.close,fn) end
function api:SetAuthor(v) if not stopped then statusText(v) end end
function api:Destroy()
 if stopped then return end
 cleanup()
 gui:Destroy()
end
local holder=box(root,0,0,330,460)
holder.AnchorPoint=Vector2.new(1,0)
holder.Position=UDim2.new(1,-12,0,guiInset+12)
holder.ZIndex=8
new("UIListLayout",holder,{Padding=UDim.new(0,8),SortOrder=Enum.SortOrder.LayoutOrder})
local count=0
function Kamio:Notify(data)
 if stopped then return end
 count+=1
 local toast=box(holder,0,0,330,64,side,10)
 toast.LayoutOrder=-count
 stroke(toast)
 label(toast,data.Title or "Kamio",22,8,290,18,13,white,true)
 local msg=label(toast,data.Content or "",22,27,294,30,12,muted)
 local h=wrap(msg,294)+38
 toast.Size=xy(330,h)
 box(toast,10,10,4,h-20,mint,2)
 task.delay(data.Duration or 4,function() if toast.Parent then toast:Destroy() end end)
end
gui:SetAttribute("KamioMint",true)
gui.Name="Kamio"
recover()
-- Battle and cutscene screens are added to PlayerGui while the menu is open.
-- Re-check the layer so the window never ends up disabled or covered.
task.spawn(function()
 while not stopped do
  pcall(bringForward)
  task.wait(0.5)
 end
end)
return api
end
return Kamio
end)()
local win=WindUI:CreateWindow({
    Folder="AquaAnimon",Title="Aqua  /  Anímon",Author="Den v2 • Right Shift • Menu    F8 • Pause",
    Size=UDim2.fromOffset(630,476),SideBarWidth=166,Theme="Dark",ToggleKey=Enum.KeyCode.RightShift,
    Transparent=false,Resizable=true,ScrollBarEnabled=true,User={Enabled=false},StartHidden=true
})
local drops={held=nil,listening=nil,removing=nil,pending=nil,best=nil,sources={},marks={},retry=setmetatable({},{__mode="k"}),nextScan=0}
function drops.add(x)
    if x:IsA("ClickDetector") or x:IsA("ProximityPrompt") then drops.sources[x]=true end
end
function drops.clear()
    for _,gui in pairs(drops.marks) do gui:Destroy() end
    table.clear(drops.marks)
    if drops.held then pcall(function() drops.held:InputHoldEnd() end); drops.held=nil end
    drops.pending=nil
    drops.best=nil
end
function drops.inspect(x)
    local prompt=x:IsA("ProximityPrompt")
    if not x.Parent or x.MaxActivationDistance<=0 or (prompt and not x.Enabled) then return end
    local action=prompt and x.ActionText:lower():gsub("%W","") or ""
    local pickup=action:match("^pickup") or action:match("^collect") or action:match("^gather") or action:match("^grab") or action:match("^take")
    if prompt and not pickup and action~="" and action~="interact" then return end
    local obj=x.Parent
    if obj:IsA("Attachment") then obj=obj.Parent end
    if not obj or not obj:IsA("PVInstance") then return end
    local part=obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart",true)
    if not part then return end
    local v=obj
    local event,loot,label,known
    local folder=obj.Parent
    if not prompt and obj:IsA("Model") and obj.Name=="Present" and folder and folder.Name=="Present Spawn"
        and folder.Parent and folder.Parent.Name=="Map(Christmas)" then
        if os.clock()<(drops.presentBlockedUntil or 0) then return end
        event,known,label=true,true,"Christmas Present"
    end
    while v and v~=world do
        local name=v.Name:lower():gsub("%W","")
        if name=="npcs" or name=="sharedrooms" or name=="battlescenes" or name=="rooms" or name=="shootingstar"
            or name:find("shop") or name:find("door") or name:find("machine") or name:find("chest")
            or name:find("npc") or v:GetAttribute("TrainerParty") or v:FindFirstChildOfClass("Humanoid") then return end
        if name:find("event") or name=="worlddrops" or name=="worldpickups" or name=="meteordrops" or name=="cometdrops" or v:GetAttribute("EventId") or v:GetAttribute("EventName") or v:GetAttribute("EventDrop") or v:GetAttribute("WorldEvent") or v:GetAttribute("EventItem") then
            event=true
            if name=="stareventfx" and v~=obj then
                local comet=obj:FindFirstChild("Comet_low",true)
                if part.Name=="Comet_low" or comet or obj:FindFirstAncestor("Comet_low") then
                    label="Comet • "..obj.Name
                    known=true
                end
            elseif name=="deathnoteeventfx" and (obj.Name=="Note" or obj:FindFirstAncestor("Note")) then
                label="Death Note"
                known=true
            end
        end
        if v:GetAttribute("EventDrop") or v:GetAttribute("EventItem") or name:find("pickup") or name:find("drop") or name:find("collectible") or name:find("shard")
            or name:find("fragment") or name:find("item") or v:GetAttribute("ItemId") or v:GetAttribute("PickupId") then loot=true end
        v=v.Parent
    end
    if v~=world or not event then return end
    local hint=obj:FindFirstChildWhichIsA("ProximityPrompt",true)
    if hint then
        local a=hint.ActionText:lower()
        if a:find("talk") or a:find("buy") or a:find("open") or a:find("battle") or a:find("enter") or a:find("trade") or a:find("place") then return end
        pickup=pickup or a:find("pick up") or a:find("collect") or a:find("gather")
    end
    local title=label or (hint and hint.ObjectText~="" and hint.ObjectText) or obj.Name
    return {part=part,obj=obj,input=x,prompt=prompt,title=title,auto=not not (known or loot or pickup)}
end
function drops.presentSummary()
    local map=at(world,"Maps","Map(Christmas)") or at(world,"Map(Christmas)")
    local folder=map and map:FindFirstChild("Present Spawn")
    if not folder then return "Christmas Presents: map/spots not loaded" end
    local activeCount,spots=0,0
    for _,model in ipairs(folder:GetChildren()) do
        if model:IsA("Model") and model.Name=="Present" then
            spots+=1
            local input=model:FindFirstChildWhichIsA("ClickDetector")
            if input and input.MaxActivationDistance>0 then activeCount+=1 end
        end
    end
    local blocked=os.clock()<(drops.presentBlockedUntil or 0)
    return "Christmas Presents: "..activeCount.." collectible / "..spots.." loaded spots"
        ..(blocked and " • inventory full, retry later" or "")
end
function drops.lair(map)
    if not map then return end
    local key,title
    if map.Name=="Map1(Route1Cave)" then
        key,title="ToSecretLair","Secret Lair entrance"
    elseif map.Name=="Map1(SecretLair)" then
        key,title="ToRoute1Cave","Return to Route 1 Cave"
    else return end
    local obj=map:FindFirstChild(key,true)
    if not obj then return end
    local part=obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart",true)
    if part then return {part=part,title=title,guide=true,auto=false} end
end
function drops.scan(root)
    if not opt.eventESP and not opt.eventAuto and not drops.priority then
        if drops.listening then
            drops.listening:Disconnect()
            drops.removing:Disconnect()
            drops.listening=nil
            table.clear(drops.sources)
            drops.clear()
        end
        return
    end
    if not drops.listening then
        drops.listening=world.DescendantAdded:Connect(drops.add)
        drops.removing=world.DescendantRemoving:Connect(function(x) drops.sources[x]=nil end)
        for _,v in ipairs(world:GetDescendants()) do drops.add(v) end
    end
    local now=os.clock()
    if now<drops.nextScan then return end
    drops.nextScan=now+.45
    local found={}
    drops.best=nil
    for x in pairs(drops.sources) do
        local d=drops.inspect(x)
        if d and (not found[d.part] or not d.prompt) then found[d.part]=d end
    end
    if opt.eventESP then
        local guide=drops.lair(currentMap())
        if guide then found[guide.part]=guide end
    end
    for part,gui in pairs(drops.marks) do
        if not opt.eventESP or not found[part] then gui:Destroy(); drops.marks[part]=nil end
    end
    if not root then return end
    for part,d in pairs(found) do
        d.dist=(root.Position-part.Position).Magnitude
        if opt.eventESP then
            local gui=drops.marks[part]
            if not gui then
                gui=Instance.new("BillboardGui")
                gui.Name="AquaEventDrop"
                gui.Adornee=part
                gui.AlwaysOnTop=true
                gui.Size=UDim2.fromOffset(310,32)
                gui.StudsOffsetWorldSpace=Vector3.new(0,3,0)
                local text=Instance.new("TextLabel")
                text.Name="Caption"
                text.Size=UDim2.fromScale(1,1)
                text.BackgroundTransparency=1
                text.Font=Enum.Font.GothamBold
                text.TextStrokeTransparency=.15
                text.TextSize=14
                text.Parent=gui
                gui.Parent=pg
                drops.marks[part]=gui
            end
            gui.Caption.TextColor3=d.auto and Color3.fromRGB(255,219,98) or Color3.fromRGB(177,210,255)
            gui.Caption.Text=((d.auto or d.guide) and "" or "? ")..d.title.." • "..math.floor(d.dist).." studs"
        end
        if d.auto and (not drops.priority or d.title:sub(1,#drops.priority)==drops.priority) and now>=(drops.retry[part] or 0) and (not drops.best or d.dist<drops.best.dist) then drops.best=d end
    end
end
function drops.step(root,h)
    local now=os.clock()
    if (not opt.eventAuto and not drops.priority) or opt.fly or h.WalkSpeed<=0 or root.Anchored or player:GetAttribute("InIndoorArea")
        or player:GetAttribute("InRaid") or player:GetAttribute("InCutscene") or (not drops.priority and (trainers.target or recovery.pending)) then
        drops.pending=nil
        return false
    end
    if drops.held then return true end
    local d=drops.pending or drops.best
    if not d or (drops.retry[d.part] or 0)>now then return false end
    local fresh=drops.inspect(d.input)
    if not fresh or fresh.part~=d.part or not fresh.auto then drops.pending=nil; drops.best=nil; return false end
    local pos=d.part.Position
    local dist=(pos-root.Position).Magnitude
    if not drops.pending then
        if dist>d.input.MaxActivationDistance or dist>6 then
            local params=RaycastParams.new()
            params.FilterDescendantsInstances={player.Character,d.obj}
            params.RespectCanCollide=true
            local hit
            for _,offset in ipairs({Vector3.new(3,0,0),Vector3.new(-3,0,0),Vector3.new(0,0,3),Vector3.new(0,0,-3)}) do
                local r=world:Raycast(pos+offset+Vector3.new(0,4,0),Vector3.new(0,-12,0),params)
                if r and r.Normal.Y>.65 and (r.Position+Vector3.new(0,3,0)-pos).Magnitude<=d.input.MaxActivationDistance then hit=r.Position; break end
            end
            if not hit then drops.retry[d.part]=now+5; return false end
            halt()
            player.Character:PivotTo(CFrame.lookAt(hit+Vector3.new(0,3,0),Vector3.new(pos.X,hit.Y+3,pos.Z)))
            root.AssemblyLinearVelocity=Vector3.zero
        end
        halt()
        drops.pending=d
        d.at=now+.5
        say("Event • "..d.title)
        return true
    end
    if now<d.at then return true end
    drops.pending=nil
    drops.retry[d.part]=now+10
    if dist>d.input.MaxActivationDistance then return false end
    if d.prompt then
        local input=d.input
        if not pcall(function() input:InputHoldBegin() end) then return false end
        drops.held=input
        task.delay(input.HoldDuration+.1,function()
            if drops.held==input then drops.held=nil; if input.Parent then pcall(function() input:InputHoldEnd() end) end end
        end)
    else
        pcall(fireclickdetector,d.input)
    end
    if drops.priority then
        trainers.eventUntil=os.clock()+18
        trainers.eventName=d.title
        trainers.eventLoot=trainers.eventLoot or {boss=drops.priority}
        drops.emptyAt=nil
        drops.lastInput=d.input
    end
    say("Pickup requested • "..d.title)
    return true
end
local function stop()
    trainers.submarine.serial+=1
    if trainers.submarine.release then trainers.submarine.release() end
    trainers.submarine.drive=nil
    if trainers.submarine.request then
        local request=trainers.submarine.request
        trainers.submarine.request=nil
        if request.thread then pcall(task.cancel,request.thread) end
    end
    trainers.stopSurfDrive()
    trainers.restoreFastWildIntro()
    trainers.restoreFastFlee()
    if trainers.cancelHop then trainers.cancelHop(true) end
    if trainers.pawn and trainers.pawn.request and type(task.cancel)=="function" then pcall(task.cancel,trainers.pawn.request) end
    if trainers.pawn and trainers.pawn.opened then
        local close=at(game:GetService("ReplicatedStorage"),"PawnShop_Open")
        if close then pcall(function() close:Fire("close") end) end
    end
    if drops.listening then drops.listening:Disconnect(); drops.removing:Disconnect() end
    drops.clear()
    if not active then return end
    if opt.coopRole~="Off" and trainers.coopLeave and player:GetAttribute("InRaid")==true and not inBattle() then
        trainers.coopLeave("Co-op unloaded • leaving the lobby without Ready")
    end
    if loaded then pcall(saveConfig) end
    active=false
    for _,connection in pairs(watched) do connection:Disconnect() end
    for label in pairs(damageLabels) do if label.Parent then label:Destroy() end end
    for _,v in ipairs(conns) do v:Disconnect() end
    if added then added:Disconnect() end
    halt()
    restoreMove()
    showPlayers(nil)
    performance(true)
    env.AquaAnimonBoot=nil
    env.AquaAnimonClose=nil
end
local function unload()
    stop()
    pcall(function() win:Destroy() end)
end
env.AquaAnimonClose=unload
trainers.bindFastWildIntro()
trainers.bindFastFlee()
env.AquaAnimonStatus=function()
    local coopMembers,seen={},{}
    for _,target in ipairs(trainers.coopTargetList(opt)) do
        if not seen[target.id] then
            seen[target.id]=true
            table.insert(coopMembers,{id=target.id,name=target.name})
        end
    end
    return {build=trainers.version,battleEnabled=opt.battle,autoHeal=opt.autoHeal,slot=opt.healSlot,slots=recovery.slots(),npc=trainers.on,healPending=recovery.pending,healing=recovery.locked,status=status,overview=trainers.statusBoard.snapshot,focus=trustedFocus(),inputReady=ready(),paused=paused,chosen=tostring(chosenCell),pending=pendingThrow~=nil,picker=visible(mainUI("AniCellSelect_Ui")),coopRole=opt.coopRole,coopPeer=opt.coopPeerName,coopLabel=trainers.coopLabel(opt),coopInput=trainers.coopInputText(opt),coopMembers=coopMembers,coopMemberCount=#coopMembers,coopStatus=trainers.coop.message}
end
win:OnDestroy(stop)
menuFrame=win.UIElements.Main
win:OnClose(function() panelShown=false end)
if win.OnOpen then win:OnOpen(function() panelShown=true end) end
local function notify(msg)
    WindUI:Notify({Title="Aqua  /  Anímon",Content=msg,Duration=4})
end
local function button(page,title,desc,cb)
    return page:Button({Title=title,Desc=desc,Callback=cb})
end
local switches={}
function trainers.farmMode(mode)
    local other=mode=="npc" and "farm" or "npc"
    if mode=="npc" then
        opt.farm=false
        trainers.wild.session=nil
        trainers.weed,trainers.seaFarm=nil,nil
        anchor,bush,avoid,lockedArea=nil,nil,nil,nil
    else
        trainers.stop()
    end
    local switch=switches[other]
    if switch then
        switch.value=false
        if switch.ui then pcall(function() switch.ui:Set(false) end) end
    end
end
local function toggle(page,title,k,desc)
    switches[k]={value=opt[k]}
    switches[k].ui=page:Toggle({Title=title,Desc=desc,Value=opt[k],Callback=function(v)
        switches[k].value=v
        opt[k]=v
        if k=="huntClown" and trainers.clown then
            local c=trainers.clown
            c.serial=c.serial+1
            c.visit,c.done,c.packet,c.pending,c.blocked,c.inputAt,c.statue=nil,false,nil,nil,false,nil,nil
            c.attempts,c.nextAt,c.nextSync=0,0,0
        end
        if k=="farm" and v then trainers.farmMode("wild") end
        if not v and (k=="huntGiant" or k=="huntDabura" or k=="huntRaid" or k=="huntKrampus" or k=="huntNicholas") and trainers.hunt.releaseDisabled then
            trainers.hunt.releaseDisabled()
        end
        if k=="huntExecution" and not v and trainers.executionRelease then trainers.executionRelease() end
        if k=="autoHeal" and not v then recovery.failed=nil; recovery.pending,recovery.locked,recovery.swap=false,false,false end
        if k=="pawnAuto" and trainers.pawnNote then trainers.pawnNote(v and "Enabled • bosses/events first, then selected stock, then hop" or "Disabled");pcall(saveConfig) end
        if k=="farm" then trainers.wild.session=nil; trainers.weed=nil; trainers.seaFarm=nil; trainers.shoreTries=0; trainers.shoreClick=nil; anchor,bush,avoid,lockedArea=nil,nil,nil,nil end
    end})
end
local function slider(page,title,k,lo,hi)
    page:Slider({Title=title,Step=1,Value={Min=lo,Max=hi,Default=opt[k]},Callback=function(v)
        opt[k]=tonumber(v) or opt[k]
        if k=="range" then bush=nil end
    end})
end
local syncZone
local function choice(page,title,k,vals)
    return page:Dropdown({Title=title,Values=vals,Value=opt[k],Multi=false,Callback=function(v)
        local previous=opt[k]
        if k=="color" and v~=opt.color then opt.custom=nil end
        opt[k]=type(v)=="table" and v[1] or v
        if k=="RaidLoader" or k=="GiantLoader" or k=="DaburaLoader" or k=="KrampusLoader" or k=="NicholasLoader" then
            local render=trainers.hunt[k:gsub("Loader$","").."Render"]
            if render then render() end
            if previous~=opt[k] and not pcall(saveConfig) then notify("Loader selection save failed") end
        end
        
        if k=="area" then
            trainers.weed=nil; trainers.seaFarm=nil; trainers.shoreTries=0; trainers.shoreClick=nil
            trainers.caveState=nil
            anchor,bush,lockedArea=nil,nil,nil
            if syncZone then syncZone(opt.area) end
        end
    end})
end
local side={rows={},labels={},byId={},givers={},defs={},seen={},nextAt=0,refreshAt=0,revision=0,claimAt=0,
    loading=false,ready=false,menu=nil,sync=false,stamp="",key="",focus=nil,focusAt=0,attempts=0,mask="",goal=nil}
function side.reset()
    side.shadowRun=nil
    side.seen={}
    side.focus=nil
    side.attempts=0
    side.nextAt=os.clock()+.7
    side.goal=nil
    side.claimAt=0
end
function side.render()
    if not side.menu then return end
    local names,ids,labels={},{},{}
    local function add(id)
        local row=side.rows[id]
        local def=side.defs[id]
        local giver=side.givers[id]
        if not row and not giver then return end
        local name=(def and def.name) or (row and row.name) or id
        local status=row and (row.done and "[Done] " or "[Active] ") or ""
        local area=giver and tostring(giver.map):match("%((.-)%)")
        local title=status..(area and area.." / " or "")..(giver and giver.npc.." • " or "")..name
        if ids[title] then title=title.." ("..id..")" end
        ids[title],labels[id]=id,title
        table.insert(names,title)
    end
    for id in pairs(side.defs) do add(id) end
    for id in pairs(side.rows) do if not labels[id] then add(id) end end
    table.sort(names)
    local key=table.concat(names,"|")
    if key==side.key then return end
    side.labels,side.byId=ids,labels
    side.sync=true
    local ok,err=pcall(function()
        side.menu:Refresh(names)
        if labels[opt.sideId] then side.menu:Select(labels[opt.sideId]) end
    end)
    side.sync=false
    if ok then side.key=key else warn(tostring(err)) end
end
function side.receive(data)
    if type(data)~="table" or type(data.sideQuests)~="table" then return end
    local rows={}
    for _,q in pairs(data.sideQuests) do
        if type(q)=="table" and q.id then rows[q.id]=q end
    end
    side.rows=rows
    side.revision=side.revision+1
    side.ready=true
    side.render()
end
function side.shadowDecode(raw)
    if type(raw)~="table" then return nil end
    local state={count=0,defeated={},remaining={}}
    for id=1,10 do
        local key="ShadowTrainer"..id
        if type(raw[key])~="boolean" then return nil end
        state.defeated[key]=raw[key]
        if raw[key] then state.count+=1 else table.insert(state.remaining,id) end
    end
    return state
end
function side.refresh()
    if side.loading then return end
    side.loading=true
    side.refreshAt=os.clock()+12
    local rev=side.revision
    task.spawn(function()
        local ok,err=pcall(function()
            local rs=game:GetService("ReplicatedStorage")
            local rem=at(rs,"Remotes","QuestRemotes")
            if not rem then return end
            local defs=require(at(rs,"Data","QuestData"))
            side.defs=defs.SideQuests
            local raw=rem:GetAttribute("SideGivers")
            if raw then
                for id,list in pairs(http:JSONDecode(raw)) do
                    if list[1] then side.givers[id]=list[1] end
                end
            end
            local data=rem.Quest_GetState:InvokeServer()
            if not active then return end
            if rev==side.revision then side.receive(data) else side.render() end
            if opt.sideId=="adaptation" then
                local defeated=at(rs,"Remotes","Trainer_GetDefeated")
                if defeated then
                    local names={}
                    for i=1,10 do names[i]="ShadowTrainer"..i end
                    local result=defeated:InvokeServer(names)
                    if active then
                        side.shadowProgress=side.shadowDecode(result)
                        side.shadowProgressAt=os.clock()
                    end
                end
            end
        end)
        side.loading=false
        if not ok then warn("[Aqua] Side quests: "..tostring(err)) end
    end)
end
function side.done(id)
    local q=side.rows[id]
    return q and q.done==true
end
function side.setup(page)
    side.menu=page:Dropdown({Title="Side Quest • NPC",Values={},Multi=false,AllowNone=true,Callback=function(v)
        if side.sync then return end
        local id=side.labels[type(v)=="table" and v[1] or v]
        if id and id~=opt.sideId then
            opt.sideId=id
            side.reset()
            if side.done(id) then opt.sideQuest=false end
        end
    end})
    toggle(page,"Auto Side Quest","sideQuest","Visit the selected NPC, follow supported objectives and return for rewards. Enable Auto Battle for fights.")
    button(page,"Refresh Quests","Reload quest progress. [Done] means the objective is complete.",side.refresh)
    button(page,"Show Objective","Show the selected quest step and restart navigation.",function()
        local q=side.rows[opt.sideId]
        notify(q and q.text or side.byId[opt.sideId] or "Select a quest first.")
        side.reset()
        side.refresh()
    end)
    local event=at(game:GetService("ReplicatedStorage"),"Remotes","QuestRemotes","Quest_Update")
    if event then connect(event.OnClientEvent,side.receive) end
    side.refresh()
end
function drops.presentReceipt(kind,mask)
    if type(mask)~="number" then return end
    if kind=="full" then
        drops.presentBlockedUntil=os.clock()+60
        trainers.statusBoard.fields.presentReceipt="Inventory full (server confirmed)"
    elseif kind=="collect" then
        drops.presentBlockedUntil=nil
        trainers.statusBoard.fields.presentReceipt="Present collected (server confirmed)"
    elseif kind=="santa" then
        trainers.statusBoard.fields.presentReceipt="Santa refreshed present availability"
        local state=trainers.presents
        if state and state.job==game.JobId then
            state.done,state.retryAt,state.refresh=nil,nil,true
            table.clear(state.attempted)
        end
    end
end
function trainers.statusRefresh()
    local board=trainers.statusBoard
    local fields=board.fields
    local now=os.clock()
    local function note(key,value)
        local age=board.times[key] and now-board.times[key]
        return tostring(value or "Waiting for update")..(age and age>=15 and " ("..math.floor(age).."s ago)" or "")
    end
    local hunt=opt.huntExecution or opt.huntGiant or opt.huntDabura or opt.huntNicholas or opt.huntKrampus or opt.huntRaid or opt.huntNote or opt.huntStar or opt.huntClown
    local coop=opt.coopRole=="Off" and "Off" or trainers.coopLabel(opt).." • "..note("coop",trainers.coop.message or fields.coop)
    local heal
    if recovery.retry then
        heal=(recovery.phase or "Recovery").." • retry in "..math.max(0,math.ceil(recovery.retry.at-now)).."s"
    elseif recovery.running or recovery.pending or recovery.locked then heal=recovery.phase or "Pending" end
    local pawn=trainers.pawn
    local rs=game:GetService("ReplicatedStorage")
    local activeEvent=tostring(world:GetAttribute("ActiveEvent") or "")
    local eventId=activeEvent:lower():gsub("%W","")
    local current=status
    if recovery.running then current=recovery.phase or "Healing"
    elseif pawn and pawn.busy then current=pawn.message or "Pawn Shop processing"
    elseif trainers.presents and trainers.presents.busy then current="Presents • "..trainers.presents.message end
    local events={
        "World event: "..(activeEvent~="" and activeEvent or "not reported"),
        "The Execution: "..((eventId=="kingexecution" or world:GetAttribute("EventOpen_KingExecution")==true) and "ACTIVE • Marine Outpost" or "not observed"),
        "St. Nicholas: "..tostring(trainers.hunt.standingState and trainers.hunt.standingState("Nicholas") or "Checking"),
        "Death Note: "..((eventId=="deathnote" or world:FindFirstChild("DeathNoteEventFX")) and "observed" or "not observed"),
        "Comet Shower: "..((eventId=="starstudent" or eventId=="cometshower" or eventId=="cometstar" or world:FindFirstChild("StarEventFX")) and "observed" or "not observed"),
        "Meteor Crash: "..tostring(fields.meteor or "Checking"),
        "Ancient Giant: "..tostring(fields.giant or "Checking"),
        "Snowfall (Route 1): "..((eventId=="snowfall" or rs:FindFirstChild("SnowfallEventAssets")) and "observed" or "not observed"),
        "Santa Flyover: "..((eventId=="santa" or rs:FindFirstChild("SantaEventAssets")) and "observed" or "not observed"),
        drops.presentSummary(),
    }
    if fields.presentReceipt then table.insert(events,"Last gift update: "..fields.presentReceipt) end
    local snapshot={activity=current,paused=paused,location=tostring(player:GetAttribute("CurrentMap") or "Loading"),
        coop=coop,hunt=hunt and note("hunt",trainers.hunt.message or fields.hunt) or "Off",
        heal=heal,shop=pawn and (pawn.busy or opt.pawnAuto) and note("shop",pawn.message or fields.shop) or nil,
        presents=opt.huntPresents and (trainers.presents and trainers.presents.message or "Ready • Death Note takes priority") or nil,events=events}
    local activity,eventText=trainers.formatStatusBoard(snapshot)
    board.snapshot=snapshot
    if board.activityUI then board.activityUI:SetDesc(activity) end
    if board.eventsUI then board.eventsUI:SetDesc(eventText) end
end
do
    local overview=win:Tab({Title="Overview",Icon="eye"})
    trainers.statusBoard.activityUI=overview:Paragraph({Title="Live status",Desc="Starting • current activity, co-op, hunt and recovery appear here"})
    trainers.statusBoard.eventsUI=overview:Paragraph({Title="World & events",Desc="Checking native event state"})
    overview:Paragraph({Title="Reading this panel",Desc="Now is the current activity or blocker. Hunt/Shop notes are the latest subsystem updates; older notes show their age. Other tabs contain settings, not duplicate status panels. Right Shift: menu • F8: pause • F6: stop Auto Hop."})
    local receipt=at(game:GetService("ReplicatedStorage"),"Remotes","ChristmasRemotes","ChristmasPresent_State")
    if receipt then connect(receipt.OnClientEvent,drops.presentReceipt) end
end
local farm=win:Tab({Title="Farming",Icon="leaf"})
local npcPage=win:Tab({Title="Trainers",Icon="users"})
local chat=win:Tab({Title="Battle",Icon="swords"})
local shiny=win:Tab({Title="Catching",Icon="sparkles"})
local story=win:Tab({Title="Quests & Items",Icon="backpack"})
local travelPage=win:Tab({Title="Travel",Icon="map-pin"})
trainers.submarine.page=win:Tab({Title="Submarine",Icon="ship"})
trainers.pawnPage=win:Tab({Title="Pawn Shop",Icon="store"})
local move=win:Tab({Title="Movement",Icon="navigation"})
do
    local events=win:Tab({Title="Events",Icon="sparkles"})
    toggle(events,"Event ESP","eventESP","Gold = pickups. Blue = Secret Lair directions. ? = unverified object.")
    button(events,"Meteor Crash Guide","The entrance marker shows the route even when the raid is closed.",function()
        local g=drops.lair(currentMap())
        local root=rig()
        if g and root then
            notify(g.title.." • "..math.floor((root.Position-g.part.Position).Magnitude).." studs. Enable Event ESP for directions.")
        else
            notify("Enter Sukuna Cave from Route 1 and look for Secret Lair. Wait for the entrance marker to load.")
        end
    end)
    toggle(events,"Auto Death Note","huntNote","Travel to Shibuya, collect the book and fight. Highest priority.")
    toggle(events,"Auto Clown Pirate","huntClown","Enter Big Top and teleport beside the statue. Catch its wild Clown Pirate using your selected balls; fight crew only when intercepted. Locked statues wait rather than clearing every trainer.")
    toggle(events,"Auto The Execution","huntExecution","Travel to Marine Outpost during the event, enter the native guard encounter and challenge the King. Requires the story unlock. Death Note, Comet and Meteor retain priority.")
    toggle(events,"Catch King of the Pirates","catchExecution","Use Auto Catch ball and weaken settings for the King encounter. Off fights until defeated.")
    toggle(events,"Auto Comet Shower","huntStar","Travel to Route 1 and collect comets. Takes priority over Meteor Crash and Giant.")
    toggle(events,"Collect Presents Per Server","huntPresents","Death Note first, then Christmas Presents before Comet, bosses/raids, Pawn Shop and Wild/NPC. Existing battles/lobbies finish first. Auto Hop waits for a successful island check. Santa refreshes trigger another check.")
    toggle(events,"Auto Collect Events","eventAuto","Collect nearby event drops, including active Christmas Presents on the loaded island. Waits during battles, dialogue and travel; no automatic gift purchases or opening.")
    events:Paragraph({Title="Christmas events",Desc="Santa Flyover refreshes Christmas Presents on Christmas Island. Auto Collect Events uses only present spots the game enables for your account. Snowflakes are Wild reward currency, not ground pickups: the native seasonal reward table lists 10–20 on Christmas Island, or 10 in Route 1 during Snowfall. Reward eligibility is controlled by the game. View availability in Overview; existing Wild modes still decide whether to catch, fight or run."})
end
local arcade=win:Tab({Title="Arcade",Icon="gamepad-2"})
local esp=win:Tab({Title="Player ESP",Icon="eye"})
local perf=win:Tab({Title="Settings",Icon="settings"})
perf:Dropdown({Title="Language",Values={"English","Tiếng Việt"},Value=opt.language,Multi=false,Callback=function(value)
    local language=type(value)=="table" and value[1] or value
    if language~="English" and language~="Tiếng Việt" then return end
    opt.language=language
    win:RefreshLanguage()
    if not pcall(saveConfig) then notify("Save failed") end
end})
do
    local page=win:Tab({Title="Auto Roll",Icon="dice-5"})
    local rank={F=1,D=2,C=3,B=4,A=5,S=6,SS=7,SSS=8}
    local names,seen={},{}
    local ok,data=pcall(function() return require(game:GetService("ReplicatedStorage").Data.AnimonData) end)
    if ok then
        for _,entry in pairs(data.Abilities or {}) do
            local name=type(entry)=="table" and entry.name
            if type(name)=="string" and not seen[name] then
                table.insert(names,name)
                seen[name]=true
            end
        end
    end
    table.sort(names)
    local job
    local function finish(message)
        local current=job
        if current and message then trainers.debug("Roll","end"..message,message) end
        job=nil
        if current and current.ui then pcall(function() current.ui:Set(false) end) end
        if message then notify(message) end
    end
    local faces={HP="123882291419656",Attack="85127042305994",Defense="108300326341025",SpAttack="87488731512881",SpDefense="134600248143402",Speed="140341439096871"}
    local function shopRead(view,kind,stat)
        local card=at(view,"FocusCard")
        local row=at(view,"PartyRow")
        local ability=kind=="Ability"
        local start=at(view,ability and "AbilityRollDrop" or "AutoRollDrop","Start")
        if not row or not card or not start or start.Image~="rbxassetid://119807523425156" then return end
        local value,unit
        if ability then
            local label=at(card,"AbilityFace","Value")
            local detail=at(view,"StatsPanel","Details","Ability","Name")
            if card.Image~="rbxassetid://102987580949388" or not visible(label) or not detail then return end
            local name=label:GetAttribute("BitmapText")
            if type(name)~="string" or name=="" or name~=detail:GetAttribute("BitmapText") then return end
            value=name:upper()
        else
            local grade=at(view,"StatsPanel","Details","Rows",stat,"Grade")
            local face=at(card,"StatFace","Grade")
            if not faces[stat] or card.Image~="rbxassetid://"..faces[stat] or not grade or not face then return end
            if not visible(face) or grade.Image=="" or face.Image~=grade.Image then return end
            for k in pairs(rank) do
                if view:GetAttribute("Art_grade_"..k)==grade.Image then
                    if value then return end
                    value=k
                end
            end
        end
        for _,slot in ipairs(row:GetChildren()) do
            local glow=at(slot,"Circle","LeadGlow")
            if glow and glow.Enabled and visible(slot) then
                if unit then return end
                unit=glow
            end
        end
        if unit and value then return unit.Parent,value,at(view,"Btn_Roll"),view end
    end
    local function read(kind,stat)
        local view=at(pg,"Menus","RShop","Main","StatsView")
        if visible(view) then
            return shopRead(view,kind,stat)
        end
        local summary=at(mainUI("PartyV2_Ui"),"Main","Summary")
        local selected=at(summary,"Selected")
        local row=kind=="Ability" and at(summary,"Details","Ability") or at(summary,"Details","Rows",stat)
        if not visible(summary) or not selected or not visible(row) then return end
        local id=selected:GetAttribute("PartyIndex")
        local species=selected:GetAttribute("Species")
        local label=at(row,kind=="Ability" and "Name" or "Grade")
        local value=label and label:GetAttribute(kind=="Ability" and "BitmapText" or "Grade")
        if not id or not species or type(value)~="string" or value=="" then return end
        local btn=at(row,"Reroll")
        if not btn or (kind=="Ability" and not btn:GetAttribute("RerollAbility")) or (kind=="Stat" and btn:GetAttribute("RerollStat")~=stat) then return end
        return tostring(id).." / "..species,value:upper(),btn
    end
    local function reached(kind,value,target)
        if kind=="Ability" then
            for _,name in ipairs(target) do if value==name:upper() then return true end end
            return false
        end
        return rank[value] and rank[target] and rank[value]>=rank[target]
    end
    page:Paragraph({Title="RShop / Party Details",Desc="RShop: stop native Auto Roll, select a party unit and Ability or a matching stat. Uses Jewels. Keep Roll uncovered. Stops on any selected ability."})
    slider(page,"Max attempts per run","rollLimit",1,100)
    local function add(kind)
        local ui
        ui=page:Toggle({Title="Auto Roll "..kind,Value=false,Desc="Stops at target, attempt limit, party change or F8.",Callback=function(on)
            if not on then if job and job.kind==kind then job=nil end; return end
            local id,value,btn,shop=read(kind,opt.rollStat)
            local target=kind=="Ability" and table.clone(opt.rollAbilities) or opt.rollGrade
            local function reject(msg)
                notify(msg)
                task.defer(function() if ui then ui:Set(false) end end)
            end
            if job then reject("Stop the current roll first."); return end
            if paused or travelling or inBattle() or opt.farm or trainers.on or opt.sideQuest or opt.collect or opt.eventAuto then
                reject("Stop farming, travel and collection before rolling."); return
            end
            if not id or not usable(btn) then reject("Check party unit, selected stat and grade. Stop native Auto Roll first."); return end
            if not target or target=="" or (kind=="Ability" and #target==0) then reject("Select a target first."); return end
            if reached(kind,value,target) then reject("Target already reached."); return end
            local stage=shop and world:FindFirstChild("_StatsStage",true)
            if shop and (not stage or stage:FindFirstChild("StatsRollSilhouette")) then reject("Wait for the RShop animation to finish."); return end
            job={stage=stage,shop=shop,kind=kind,stat=opt.rollStat,target=target,id=id,ui=ui,left=math.clamp(math.floor(opt.rollLimit),1,100),nextAt=os.clock()+(shop and .35 or 1),button=btn}
            notify((shop and "RShop" or id).." • "..kind.." → "..(kind=="Ability" and table.concat(target,", ") or target).." • up to "..job.left.." attempts")
        end})
    end
    if #opt.rollAbilities==0 and seen[opt.rollAbility] then opt.rollAbilities={opt.rollAbility} end
    opt.rollAbility=""
    page:Dropdown({Title="Target Abilities",Values=names,Value=opt.rollAbilities,Multi=true,AllowNone=true,Callback=function(v)
        if type(v)~="table" then return end
        local targets={}
        for _,name in ipairs(v) do if seen[name] then table.insert(targets,name) end end
        if job and job.kind=="Ability" and table.concat(targets,"|")~=table.concat(job.target,"|") then
            finish("Targets changed. Restart Auto Roll Ability.")
        end
        opt.rollAbilities=targets
    end})
    add("Ability")
    choice(page,"Stat","rollStat",{"HP","Attack","Defense","SpAttack","SpDefense","Speed"})
    choice(page,"Minimum Grade","rollGrade",{"B","A","S","SSS"})
    add("Stat")
    function trainers.rollStep()
        local j=job
        if not j then return false end
        if paused or inBattle() or travelling or trainers.on or opt.farm or opt.sideQuest or opt.eventAuto or opt.collect then
            finish("Auto Roll stopped."); return false
        end
        local now=os.clock()
        if now<j.nextAt then return true end
        local id,value,btn,shop=read(j.kind,j.stat)
        local balance=tonumber(player:GetAttribute("Jewels"))
        if j.shop then
            if not visible(j.shop) or not j.id.Parent or (j.kind=="Stat" and (opt.rollStat~=j.stat or opt.rollGrade~=j.target)) then
                finish("RShop selection changed"); return true
            end
            if not j.stage.Parent then finish("RShop stage closed"); return true end
            local fx=j.stage:FindFirstChild("StatsRollSilhouette")
            if j.before then
                if id and id~=j.id then finish("Selected unit changed. Stopped."); return true end
                local elapsed=now-j.sentAt
                if elapsed>10 then finish("Result timed out. Check RShop and Jewels."); return true end
                if balance and balance~=j.before and balance~=j.before-1 then finish("Unexpected Jewel change. Stopped."); return true end
                if fx then
                    if j.fx and j.fx~=fx then finish("Another roll started. Stopped."); return true end
                    j.fx=fx
                    -- The same button becomes Skip during the initial spin only.
                    if not j.skipped and elapsed>=.18 and elapsed<.65 and player:GetAttribute("SkipRerolls")==true
                        and id==j.id and btn==j.button and ready() and not visible(at(mainUI("ConfirmBox_Ui"),"Box")) then
                        local pos=clickable(btn)
                        if pos and fx.Parent==j.stage and os.clock()-j.sentAt<.65 then
                            j.skipped=trainers.press(pos,.05,"RShop Skip")
                            if j.skipped then trainers.debug("Roll","skip"..j.left,"Skip sent") end
                        end
                    end
                    say("Auto Roll • waiting for animation")
                    return true
                end
                if not balance or balance==j.before then return true end
                if not id or j.lastGrade~=value then
                    j.lastGrade=value; j.stableAt=now
                    return true
                end
                if not j.fx and elapsed<2.6 then return true end
                if now-j.stableAt<.16 then return true end
                j.left=j.left-1
                j.before=nil
                trainers.debug("Roll","result"..j.left,string.format("%s • %s • %.2fs • %d left",j.kind=="Ability" and j.kind or j.stat,value,elapsed,j.left))
            elseif fx then finish("RShop is already rolling."); return true end
            if not balance or balance<1 then finish("No Jewels available"); return true end
        end
        if not j.shop and j.partyBalance then
            if not balance or balance==j.partyBalance then
                if now-j.sentAt>8 then finish("Party roll was not confirmed. Stopped.") end
                return true
            end
            if balance~=j.partyBalance-1 then finish("Unexpected Jewel change. Stopped."); return true end
            j.partyBalance=nil
        end
        if not id or not value or not btn or (j.kind=="Stat" and not rank[value]) then
            j.missing=j.missing or now
            if now-j.missing>3 then finish("Cannot read "..j.kind.." details. Check selection and native Auto Roll.") end
            return true
        end
        j.missing=nil
        if id~=j.id or shop~=j.shop then finish("Selected unit changed. Stopped."); return true end
        j.button=btn
        if reached(j.kind,value,j.target) then finish("Target reached • "..value); return true end
        if j.left<=0 then finish("Attempt limit reached • "..value); return true end
        if visible(at(mainUI("ConfirmBox_Ui"),"Box")) then finish("Review the game prompt before continuing."); return true end
        if not usable(btn) or not ready() or not clickable(btn) then
            say("Auto Roll • waiting for Reroll to be visible")
            return true
        end
        j.nextAt=now+(j.shop and .15 or 2)
        if click(btn,function()
            local who,current,button=read(j.kind,j.stat)
            return job==j and who==j.id and current==value and button==btn and not paused and not inBattle()
        end) then
            if j.shop then
                j.before=balance; j.sentAt=now; j.lastGrade=nil
                j.nextAt=now+.1; j.fx=nil; j.skipped=false
                trainers.debug("Roll","stat",(j.kind=="Ability" and j.kind or j.stat).." • waiting for result")
            else
                j.left=j.left-1
                j.partyBalance=balance; j.sentAt=now
            end
            say("Auto Roll • "..j.left.." attempts left")
        end
        return true
    end
end
local function pause()
    paused=not paused
    if paused and opt.coopRole~="Off" and player:GetAttribute("InRaid")==true and not inBattle() then
        trainers.coopLeave("Co-op paused • leaving the lobby without Ready")
    end
    if paused then halt(); restoreMove(); performance(true); showPlayers(nil) end
    notify(paused and "Paused • F8 to resume" or "Resumed")
end
switches.pause={value=paused}
switches.pause.ui=farm:Toggle({Title="Pause Automation",Desc="F8 to pause or resume. Right Shift to show or hide the menu.",Value=paused,Callback=function(v)
    switches.pause.value=v
    if paused~=v then pause() end
end})
toggle(farm,"Auto Wild Farm","farm","Choose Encounter Area to travel and farm automatically. Nearest and Lock Area stay local. Route 3 uses Surf.")
farm:Dropdown({Title="Wild Farm Modes",Desc="Multi-select OR: keep any matching encounter; Run from the rest. Unit Mode uses Farm Unit Area and Farm Units below. Shinies and catch targets stay protected. Empty = normal farming.",Values=trainers.wild.labels,Value=table.clone(opt.wildModes),Multi=true,AllowNone=true,Callback=function(value)
    opt.wildModes=trainers.normalizeWildModes(value)
    trainers.wild.session=nil
    trainers.held,trainers.alerted,trainers.sent,trainers.seenCount=nil,false,false,""
end})
farm:Paragraph({Title="Mode guide",Desc="Any match keeps the encounter. Shiny, Legend and Signature catch single targets. Item and Unit use Auto Battle. Protected hordes pause for manual catching."})
do
    local picker,zone,refreshing,checkAt,last
    local function refresh(force)
        if not force and checkAt and os.clock()<checkAt then return end
        checkAt=os.clock()+4
        local m=trainers.npcDisplayMap()
        if not m then return end
        local names={}
        for _,v in ipairs(trainers.list(m)) do table.insert(names,trainers.label(v)) end
        table.sort(names)
        local key=m.Name.."|"..table.concat(names,"|")
        if not force and key==last then return end
        zone=m.Name
        refreshing=true
        local saved=table.clone(opt.npcChoices[zone] or {})
        picker:Refresh(names)
        picker:Select(saved)
        refreshing=false
        last=key
    end
    picker=npcPage:Dropdown({Title="Trainers",Desc="Saved per map. While Auto NPC runs, this list stays pinned to its farming map through event trips. Locked/cooldown trainers remain listed but are not clicked.",Values={},Value={},Multi=true,AllowNone=true,Callback=function(v)
        if refreshing or not zone or type(v)~="table" then return end
        opt.npcChoices[zone]=table.clone(v)
        trainers.target=nil
        trainers.seen={}
        trainers.nextAt=os.clock()+1
        if #v==0 and trainers.on then trainers.stop(); notify("Trainer selection cleared") end
    end})
    trainers.refresh=refresh
    refresh(true)
    button(npcPage,"Refresh Trainers","Refresh the Auto NPC farming map while active; otherwise scan the current map. Turn Auto NPC off to choose another farming location.",function() refresh(true) end)
end
switches.npc={value=false}
switches.npc.ui=npcPage:Toggle({Title="Auto NPC",Desc="Visit selected trainers and accept rematches. Enable Auto Battle to fight.",Value=false,Callback=function(v)
    switches.npc.value=v
    if not v then trainers.stop(); return end
    if trainers.on then return end
    local m=currentMap()
    if not m or #trainers.groups(m)==0 or opt.fly or inBattle() or travelling then
        switches.npc.value=false
        pcall(function() switches.npc.ui:Set(false) end)
        trainers.debug("NPC","toggleFail","Auto NPC failed: map="..tostring(m and m.Name)..", groups="..tostring(m and #trainers.groups(m))..", fly="..tostring(opt.fly)..", battle="..tostring(inBattle())..", travelling="..tostring(travelling),true)
        notify("Wait for trainers, finish battle and disable Fly.")
        return
    end
    if #(opt.npcChoices[m.Name] or {})==0 then
        switches.npc.value=false
        pcall(function() switches.npc.ui:Set(false) end)
        trainers.debug("NPC","toggleNoNpc","Auto NPC failed: no trainer selected for "..tostring(m.Name),true)
        notify("Select a trainer first.")
        return
    end
    trainers.farmMode("npc")
    trainers.on,trainers.zone,trainers.seen,trainers.nextAt=true,m.Name,{},os.clock()+1
    notify("Auto NPC on • "..m.Name)
end})
if resumeTrainer then
    local m=currentMap()
    if m and not opt.fly and #(opt.npcChoices[m.Name] or {})>0 then
        trainers.farmMode("npc")
        trainers.on,trainers.zone,trainers.nextAt=true,m.Name,os.clock()+2
    end
end
toggle(npcPage,"Skip Trainer Intro","skipTrainerIntro","Finish the trainer camera introduction using the native handoff. Auto Trainer only. Move animations and server turn timing remain native.")
toggle(npcPage,"Fast Trainer Cycle","fastTrainerCycle","Reduce approach, interaction retry and post-battle idle waits. Round Delay still controls repeat rounds. Disable to restore normal pacing.")
toggle(npcPage,"Fast NPC Dialogue","fastNPCDialogue","Skip typing and continue only the selected Auto NPC trainer's active dialogue. Rematch Yes keeps its existing checks. Manual, quest, shop, nurse, raid and story dialogue are unchanged.")
toggle(npcPage,"Repeat NPC","repeatNPC","Repeat the route when rematches are available.")
slider(npcPage,"Round Delay (seconds)","npcDelay",1,600)
slider(npcPage,"Trainer Surf Speed (studs/s)","trainerSurfSpeed",16,60)
toggle(chat,"Auto Battle","battle","In Double battles, prefer attacks that can damage both remaining foes. Otherwise use the highest estimated damage. Skips immune attacks and empty PP; raid macros stay unchanged.")
toggle(chat,"Fast Battle","fastBattle","Shorten automatic Wild entry/reveal, confirmed Wild/Horde flee recall and exit fades. Keeps native battle handoff and shiny/item verification. Manual, raid and story intros are unchanged.")
choice(chat,"Move Learning","learnMode",{"Manual","Smart","Skip"})
chat:Paragraph({Title="Level-up moves",Desc="Smart upgrades similar attacks and skips uncertain choices. Skip keeps your four moves. Manual leaves the decision to you."})
toggle(chat,"Run from Hordes","skipHorde","Flee normal hordes. Hold for shinies, Target Species or unverified groups.")
chat:Input({Title="Discord Webhook • Shiny Encounter",Desc="Optional. Session only. Reports each confirmed shiny appearance, including shiny horde members, whether selected for catching or not. Clear to disable.",Value="",Placeholder="https://discord.com/api/webhooks/...",Callback=function(value)
    local url=tostring(value or ""):match("^%s*(.-)%s*$")
    trainers.webhook=url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$")
end})
toggle(chat,"Show Damage Estimates","showDamage","Includes buffs, STAB and type matchups. * marks estimated stats. Excludes critical hits.")
local function areas()
    updateMap()
    local seen,options={},{"Nearest","Lock Area"}
    for _,area in ipairs({"Route 1","Shibuya","Shibuya Shrine","Shibuya Sewers","Route 2","Route 3","Route 4","Christmas Island"}) do
        seen[area]=true
        table.insert(options,area)
    end
    for _,label in ipairs(trainers.caves) do
        seen[label]=true
        table.insert(options,label)
    end
    for obj,area in pairs(bushes) do
        if obj.Parent and not seen[area] then
            seen[area]=true
            table.insert(options,area)
        end
    end
    return options
end
local areaPicker=choice(farm,"Encounter Area","area",areas())
button(farm,"Refresh Areas","Scan the current map.",function()
    areaPicker:Refresh(areas())
end)
button(farm,"Set Farm Center","Lock Area uses the nearest encounter patch.",function()
    updateMap()
    local r=rig()
    if r and not inBattle() then anchor,bush,lockedArea,avoid=r.Position,nil,nil,nil; notify("Farm center saved") end
end)
slider(farm,"Search Radius (studs)","range",10,450)
if env.AquaResumeHealOnce then
    env.AquaResumeHealOnce=nil
    opt.autoHeal=true
end
toggle(farm,"Auto Heal","autoHeal","Return after battle if ANY selected party slot faints or runs out of attack PP. Works with Auto Battle, Auto Farm and Auto NPC.")
button(farm,"Instant Heal","Heal the whole party now and return here. Works with Auto Heal off.",function()
    recovery.instant()
end)
do
    local labels={"Slot 1","Slot 2","Slot 3","Slot 4","Slot 5"}
    local function selectedLabels()
        local values={}
        for _,slot in ipairs(recovery.slots()) do table.insert(values,labels[slot]) end
        return values
    end
    local picker,updating
    updating=true
    picker=farm:Dropdown({Title="Auto Heal Slots",Desc="Choose one or more party slots. ANY selected slot fainted or out of attack PP triggers healing after battle.",Values=labels,Value=selectedLabels(),Multi=true,AllowNone=false,Callback=function(values)
        if updating or type(values)~="table" then return end
        local slots={}
        for slot,label in ipairs(labels) do if table.find(values,label) then table.insert(slots,slot) end end
        if #slots==0 then
            updating=true
            picker:Select(selectedLabels())
            updating=false
            notify("Select at least one Auto Heal slot.")
            return
        end
        recovery.selectSlots(slots)
    end})
    updating=false
end
function trainers.buildCatchCatalog(encounters,dex,items,roaming,eventRaids)
    local catalog={zones={},areas={},aliases={}}
    local function key(name)
        return tostring(name):gsub("^Section%((.-)%)$","%1"):lower():gsub("%W","")
    end
    catalog.key=key
    local unlocks=type(roaming)=="table" and roaming.Unlocks
    for _,place in ipairs(encounters.Places or {}) do
        if type(place.name)=="string" and type(place.zones)=="table" then
            local entry=catalog.areas[place.name]
            if not entry then
                entry={map=place.map,species={},ids={},names={},localNames={}}
                catalog.areas[place.name]=entry
                table.insert(catalog.zones,place.name)
            end
            local function add(id)
                if entry.ids[id] then return end
                entry.ids[id]=true
                local unit=dex[id]
                if type(unit)~="table" then return end
                if type(unit.name)=="string" and not entry.names[unit.name] then
                    entry.names[unit.name]=true
                    table.insert(entry.species,unit.name)
                end
                for _,evolution in ipairs(unit.evolvesTo or {}) do
                    if type(evolution.into)=="number" then add(evolution.into) end
                end
            end
            catalog.aliases[key(place.name)]=place.name
            for _,zone in ipairs(place.zones) do
                catalog.aliases[key(zone)]=place.name
                local pool=(encounters.Tables or {})[zone]
                for _,spawn in ipairs(pool and pool.entries or {}) do
                    if type(spawn[1])=="number" then add(spawn[1]) end
                end
            end
            for _,name in ipairs(entry.species) do entry.localNames[name]=true end
            -- Quest and mastery roaming encounters are added outside normal zone pools.
            -- List every configured species; the game enforces its unlock requirements.
            if type(unlocks)=="table" then
                for _,unlock in pairs(unlocks) do
                    local id=type(unlock)=="table" and tonumber(unlock.speciesId)
                    if id and trainers.marineRoamingAllowed(place,unlock) then add(id) end
                end
            elseif dex[119] and dex[119].name=="Cursed King" then
                add(119)
            end
        end
    end
    -- Item summons are separate from grass, water and cave encounter pools.
    local itemArea={species={},ids={},names={},itemEncounters=true}
    local byEvent={}
    for id,unit in pairs(dex) do
        if type(id)=="number" and type(unit)=="table" then
            for _,name in ipairs({unit.name or "",unit.variantName or ""}) do
                local event=key(name:gsub("^The%s+",""))
                if event~="" and (not byEvent[event] or id<byEvent[event]) then byEvent[event]=id end
            end
        end
    end
    local eventNames={FullMetal="Fullmetal Alchemist",FestiveMage="Festive Last Great Mage"}
    local function addItemSpecies(id)
        if itemArea.ids[id] then return end
        local unit=dex[id]
        if type(unit)~="table" or type(unit.name)~="string" then return end
        itemArea.ids[id]=true
        -- Use the same canonical name as battle target matching, including variants.
        if not itemArea.names[unit.name] then
            itemArea.names[unit.name]=true
            table.insert(itemArea.species,unit.name)
        end
        for _,evolution in ipairs(unit.evolvesTo or {}) do
            if type(evolution.into)=="number" then addItemSpecies(evolution.into) end
        end
    end
    for _,item in pairs(items or {}) do
        if type(item)=="table" and type(item.eventUse)=="string"
            and (item.category=="encounter" or item.eventUse=="DeathGod") then
            local event=eventNames[item.eventUse] or item.eventUse
            local id=byEvent[key(event)]
            if id then addItemSpecies(id) end
        end
    end
    if #itemArea.species>0 then
        catalog.areas["Item Encounters"]=itemArea
        catalog.aliases[key("Item Encounters")]="Item Encounters"
        table.insert(catalog.zones,"Item Encounters")
    end
    local events={species={},ids={},names={},specialEncounters=true}
    local function addEvent(id)
        local unit=dex[id]
        if not events.ids[id] and type(unit)=="table" and type(unit.name)=="string" then
            events.ids[id]=true
            if not events.names[unit.name] then events.names[unit.name]=true;table.insert(events.species,unit.name) end
        end
    end
    for _,entry in pairs(eventRaids or {}) do
        if type(entry)=="table" and type(entry.speciesId)=="number" then addEvent(entry.speciesId) end
    end
    for id,unit in pairs(dex) do
        if type(unit)=="table" and unit.name=="King of the Pirates" then addEvent(id) end
    end
    if #events.species>0 then
        catalog.areas["Event Encounters"]=events
        catalog.aliases[key("Event Encounters")]="Event Encounters"
        table.insert(catalog.zones,"Event Encounters")
    end
    for old,name in pairs({["Dawn Island"]="Route 2",["Sukuna Cave"]="Cursed King's Cave",["Marine Ford"]="Route 4",["Marine Outpost"]="Route 4"}) do
        if catalog.areas[name] then catalog.aliases[key(old)]=name end
    end
    catalog.roaming={}
    for _,entry in pairs(catalog.areas) do
        table.sort(entry.species)
        entry.regular,entry.roam,entry.summons={},{},{}
        for _,name in ipairs(entry.species) do
            if entry.localNames and not entry.localNames[name] and itemArea.names[name] then
                table.insert(entry.summons,name)
            elseif entry.localNames and not entry.localNames[name] then
                table.insert(entry.roam,name)
                if not table.find(catalog.roaming,name) then table.insert(catalog.roaming,name) end
            else
                table.insert(entry.regular,name)
            end
        end
    end
    table.sort(catalog.roaming)
    table.sort(catalog.zones)
    return catalog
end
function trainers.migrateCatchTargets(catalog,targets)
    local result=table.clone(targets)
    local legacy={["Cursed King's Cave"]={"Sukuna Cave"},["Route 2"]={"Dawn Island"},["Route 3"]={"Dawn Island"},["Route 4"]={"Dawn Island"}}
    for name,oldNames in pairs(legacy) do
        local entry=catalog.areas[name]
        if entry and result[name]==nil then
            local list,seen,found={},{},false
            for _,old in ipairs(oldNames) do
                if type(targets[old])=="table" then
                    found=true
                    for _,unit in ipairs(targets[old]) do
                        if entry.names[unit] and not seen[unit] then
                            seen[unit]=true
                            table.insert(list,unit)
                        end
                    end
                end
            end
            if found then result[name]=list end
        end
    end
    return result
end
do
    local data=game:GetService("ReplicatedStorage").Data
    local animon=require(data.AnimonData)
    local roamingModule=data:FindFirstChild("RoamingEncounters")
    local roaming=roamingModule and require(roamingModule)
    local raidConfig=require(data.RaidConfig)
    trainers.catchCatalog=trainers.buildCatchCatalog(require(data.EncounterTables),animon.Anidex,animon.Items,roaming,raidConfig.EventRaids)
end
local zones,catchAreas=trainers.catchCatalog.zones,trainers.catchCatalog.areas
function trainers.targetLists(page,title,area,read,write)
    local controls,refreshing={},false
    local function values(group)
        local entry=catchAreas[area()]
        return entry and entry[group] or {}
    end
    for _,key in ipairs({"regular","roam","summons"}) do
        local group=key
        local list=values(group)
        controls[group]=page:Dropdown({
            Title=group=="regular" and title or group=="roam" and "Roaming" or "Item Encounters",
            Desc=group=="regular" and "Species and evolutions from the selected source." or group=="roam" and "Quest and mastery unlocks, including Cursed King." or "Also available through encounter items.",
            Values=list,Value=trainers.visibleShinySelections(read(),list),Multi=true,AllowNone=true,
            Callback=function(value)
                if refreshing or type(value)~="table" then return end
                write(trainers.mergeShinySelections(read(),values(group),value))
                pcall(saveConfig)
            end})
        controls[group]:Show(#list>0)
    end
    return function()
        refreshing=true
        for group,control in pairs(controls) do
            local list=values(group)
            control:Refresh(list)
            control:Select(trainers.visibleShinySelections(read(),list))
            control:Show(#list>0)
        end
        refreshing=false
    end
end
do
    local areas={}
    for _,name in ipairs(zones) do if catchAreas[name].map then table.insert(areas,name) end end
    if not table.find(areas,opt.farmUnitArea) then opt.farmUnitArea=areas[1] or "" end
    local picker
    farm:Dropdown({Title="Farm Unit Area",Desc="Unit Mode saves targets per area. Encounter Area controls travel.",Values=areas,Value=opt.farmUnitArea,Multi=false,Callback=function(v)
        local name=type(v)=="table" and v[1] or v
        if not table.find(areas,name) then return end
        opt.farmUnitArea=name
        trainers.wild.session=nil
        if picker then picker() end
        pcall(saveConfig)
    end})
    picker=trainers.targetLists(farm,"Farm Units",function() return opt.farmUnitArea end,
        function() return opt.farmUnitTargets[opt.farmUnitArea] or {} end,
        function(list) opt.farmUnitTargets[opt.farmUnitArea]=list;trainers.wild.session=nil end)
end
local function species(zone)
    local entry=catchAreas[zone]
    return entry and table.clone(entry.species) or {}
end
local function zoneFor(area)
    if table.find(trainers.caves,area) then
        return catchAreas["Cursed King's Cave"] and "Cursed King's Cave" or nil
    end
    return trainers.catchCatalog.aliases[trainers.catchCatalog.key(area)]
end
opt.targets=trainers.migrateCatchTargets(trainers.catchCatalog,opt.targets)
opt.zone=(catchAreas[opt.zone] and (catchAreas[opt.zone].itemEncounters or catchAreas[opt.zone].specialEncounters) and opt.zone) or zoneFor(opt.area) or zoneFor(opt.zone) or (catchAreas["Route 1"] and "Route 1") or zones[1] or "Route 1"
local function filtered(name)
    local result={}
    local allowed=species(name)
    for _,unit in ipairs(opt.targets[name] or {}) do
        if table.find(allowed,unit) then table.insert(result,unit) end
    end
    opt.targets[name]=result
    return table.clone(result)
end
filtered(opt.zone)
local unitPicker
watchCatch=function(enemy)
    if watched[enemy] then return end
    local zone=opt.zone
    local name=trainers.shinySpeciesName(enemy)
    local function confirmed()
        if not active or not enemy:GetAttribute("BattleCaught") then return end
        if not opt.catchOnce then return end
        local list=opt.targets[zone]
        local index=list and table.find(list,name)
        if not index then return end
        table.remove(list,index)
        local saved=pcall(saveConfig)
        if zone==opt.zone and unitPicker then
            pcall(unitPicker)
        end
        notify("Caught "..name.." • Removed from "..zone..(saved and "" or " • Save failed"))
    end
    watched[enemy]=enemy:GetAttributeChangedSignal("BattleCaught"):Connect(confirmed)
    confirmed()
end
function trainers.watchShinyEncounters()
    if (not trainers.webhook and not opt.catchOnce) or not inBattle() or os.clock()<(trainers.shinyWatchAt or 0) then return end
    trainers.shinyWatchAt=os.clock()+.25
    for _,enemy in ipairs(world:GetChildren()) do
        if enemy:IsA("Model") and enemy:GetAttribute("BattleOwner")==player.UserId and enemy:GetAttribute("ScoutSpecies")~=nil then
            if opt.catchOnce then watchCatch(enemy) end
            trainers.shinySeen(enemy)
        end
    end
end
button(shiny,"Open AniDex","Open the in-game AniDex. Right Shift hides Aqua.",function()
    local dex=at(pg,"Menus","AnidexV2_Ui")
    local event=game:GetService("ReplicatedStorage"):FindFirstChild("ToggleAnidex")
    if not dex or not event or not event:IsA("BindableEvent") then
        notify("AniDex is not ready yet.")
        return
    end
    if dex.Enabled then notify("AniDex is already open."); return end
    if world:GetAttribute("NoAnidex") or inBattle() or travelling or player:GetAttribute("DialogueOpen") or player:GetAttribute("InCutscene") then
        notify("AniDex is unavailable right now.")
        return
    end
    event:Fire()
end)
do
    local data=require(game:GetService("ReplicatedStorage").Data.AnimonData)
    local names,ids,labels={},{},{}
    for _,id in ipairs(data.CellOrder) do
        if data.CellTypes[id] then
            local item=data.Items[id]
            local label=item and item.name or id
            if ids[label] then label=label.." ("..id..")" end
            ids[label],labels[id]=id,label
            table.insert(names,label)
        end
    end
    trainers.cellLabels=labels
    local order={}
    for _,name in ipairs(names) do table.insert(order,ids[name]) end
    local function priorityUI(title,key,legacy)
        opt[key]=trainers.normalizeCatchCells(opt[key],opt[legacy],labels)
        local picker,promoter,refreshing
        local function describe()
            local lines={}
            for i,id in ipairs(opt[key]) do table.insert(lines,i..". "..labels[id]) end
            return #lines>0 and table.concat(lines," → ") or "No valid ball selected • catch paused"
        end
        local info=shiny:Paragraph({Title=title.." order",Desc=describe()})
        local initial={}
        for _,id in ipairs(opt[key]) do table.insert(initial,labels[id]) end
        local function changed()
            opt[legacy]=opt[key][1] or opt[legacy]
            info:SetDesc(describe())
            local selected={}
            for _,id in ipairs(opt[key]) do table.insert(selected,labels[id]) end
            refreshing=true
            if picker then picker:Select(selected) end
            if promoter then promoter:Refresh(selected);promoter:Select(selected[1]) end
            refreshing=false
            pcall(saveConfig)
        end
        picker=shiny:Dropdown({Title=title,Desc="Use the first stocked ball; only switch when empty. Only selected types may be used, including rare balls.",Values=names,Value=initial,Multi=true,AllowNone=false,Callback=function(value)
            if refreshing or type(value)~="table" then return end
            local selected={}
            for k,v in pairs(value) do
                local id=ids[v==true and k or v]
                if id then selected[id]=true end
            end
            local list=trainers.mergeCatchCells(opt[key],selected,order)
            if #list==0 then changed();return end
            opt[key]=list
            changed()
        end})
        promoter=shiny:Dropdown({Title=title.." • move to first",Desc="Choose a selected ball to move it to priority 1. Repeat to arrange the order shown above.",Values=initial,Value=labels[opt[key][1]],Multi=false,Callback=function(value)
            if refreshing then return end
            local id=ids[type(value)=="table" and value[1] or value]
            local index=id and table.find(opt[key],id)
            if not index or index==1 then return end
            table.remove(opt[key],index);table.insert(opt[key],1,id)
            changed()
        end})
    end
    priorityUI("Shiny Catch Ball","shinyCells","shinyCell")
    priorityUI("Catch Ball","catchCells","catchCell")
end
toggle(shiny,"Weaken Before Catch","weaken","Normal targets only. Max damage must be below HP. Critical hits can KO. Retries missed catches.")
slider(shiny,"Target HP (%)","catchHP",1,60)
toggle(shiny,"Catch Once","catchOnce","Remove each caught species from this area’s selection.")
local zonePicker=shiny:Dropdown({Title="Catch Area",Desc="Select a region, Item Encounters or Event Encounters. This does not change your farm destination.",Values=zones,Value=opt.zone,Multi=false,Callback=function(v)
    local name=type(v)=="table" and v[1] or v
    if not catchAreas[name] or name==opt.zone then return end
    opt.zone=name
    filtered(name)
    if unitPicker then unitPicker() end
    pcall(saveConfig)
end})
unitPicker=trainers.targetLists(shiny,"Target Species",function() return opt.zone end,picks,
    function(list) opt.targets[opt.zone]=list end)
syncZone=function(area)
    local name=zoneFor(area)
    local current=catchAreas[opt.zone]
    if name and name~=opt.zone and not (current and (current.itemEncounters or current.specialEncounters)) then zonePicker:Select(name) end
end
toggle(shiny,"Auto Catch Shinies","catch","Throw the selected Shiny Catch Ball once per shiny without attacking.")
toggle(shiny,"Catch Selected Shinies Only","shinyFilter","Filter all automatic shiny catches, including raid drops. Unselected shinies pause; webhooks still report them. Off catches all shinies as before.")
do
    local names,seen={},{}
    trainers.shinyNamesById={}
    trainers.catchNameAliases={}
    local dex=require(game:GetService("ReplicatedStorage").Data.AnimonData).Anidex
    for id,entry in pairs(dex) do
        if type(entry)=="table" and type(entry.name)=="string" then
            trainers.shinyNamesById[id]=entry.name
            trainers.catchNameAliases[entry.name]=entry.name
            if type(entry.model)=="string" then trainers.catchNameAliases[entry.model]=entry.name end
            if type(entry.variantName)=="string" then trainers.catchNameAliases[entry.variantName]=entry.name end
            if not seen[entry.name] then seen[entry.name]=true;table.insert(names,entry.name) end
        end
    end
    table.sort(names)
    local areaOptions=table.clone(zones)
    table.insert(areaOptions,"Roaming")
    table.insert(areaOptions,"Other / Special")
    table.insert(areaOptions,"All Areas")
    if not table.find(areaOptions,opt.shinyArea) then opt.shinyArea=zoneFor(opt.area) or opt.zone end
    if not table.find(areaOptions,opt.shinyArea) then opt.shinyArea=areaOptions[1] end
    local visible=trainers.shinyAreaSpecies(trainers.catchCatalog,names,opt.shinyArea)
    local picker,refreshing
    shiny:Dropdown({Title="Shiny Select Area",Desc="Choose a region, Roaming, Item Encounters or Event Encounters. Other selections stay saved.",Values=areaOptions,Value=opt.shinyArea,Multi=false,Callback=function(value)
        local area=type(value)=="table" and value[1] or value
        if not table.find(areaOptions,area) or area==opt.shinyArea then return end
        opt.shinyArea=area
        visible=trainers.shinyAreaSpecies(trainers.catchCatalog,names,area)
        if picker then
            refreshing=true
            picker:Refresh(visible)
            picker:Select(trainers.visibleShinySelections(opt.shinySpecies,visible))
            refreshing=false
        end
        pcall(saveConfig)
    end})
    picker=shiny:Dropdown({Title="Shiny Species To Catch",Desc="Species and evolutions in Shiny Select Area. Other areas' selections stay saved. Use Other / Special for non-wild units, or All Areas for the complete list.",Values=visible,Value=trainers.visibleShinySelections(opt.shinySpecies,visible),Multi=true,AllowNone=true,Callback=function(value)
        if refreshing or type(value)~="table" then return end
        opt.shinySpecies=trainers.mergeShinySelections(opt.shinySpecies,visible,value)
        pcall(saveConfig)
    end})
end
shiny:Paragraph({Title="Shiny Protection",Desc="Unverified wild Pirate Hunter can be attacked. Other unverified wild targets pause for F7."})
side.densToggle=story:Toggle({Title="Auto Den Rewards",Desc="Visit Route 1, Shibuya and Route 2 once. Skip claimed rewards. Start outdoors.",Value=false,Callback=function(v)
    if side.setDens then return side.setDens(v) end
    if v then
        notify("Den travel is still loading. Try again shortly.")
        if side.densToggle then side.densToggle:Set(false) end
    end
end})
story:Toggle({Title="Include Marine Outpost Den",Desc="Enable only after unlocking Map 4. Applies to the next run.",Value=false,Callback=function(v)
    side.includeMarine=v==true
end})
side.setup(story)
toggle(story,"Auto Dialogue","talk","Advance text without choosing purchases or move changes.")
toggle(chat,"Auto Swap","swap","Auto Battle also selects a teammate when prompted.")
toggle(chat,"Auto Continue","ending","Advance combat dialogue, full-screen Continue prompts, results and level-ups.")
toggle(story,"Auto Collect","collect","Collect nearby AniCells and Star Candies.")
slider(story,"Pickup Radius (studs)","radius",5,120)
local healMaps={["Route 1"]="Map1(TimberTown)",Shibuya="Map2(Shibuya)",["Dawn Island"]="Map3(DawnIsland)",["Marine Ford"]="Map4(MarineOutpost)"}
function trainers.updateRoutes(exits,places,start,destination,cameFrom)
    for _,entry in ipairs(places or {}) do
        local from,to=entry.fromMap,entry.toMap
        local supported=from=="Map(Christmas)" or to=="Map(Christmas)"
            or from=="Map3(SubmarineLab)" or to=="Map3(SubmarineLab)"
            or from=="Map3(BigTop)" or to=="Map3(BigTop)"
            or from=="Map4(MarineOutpost)" or to=="Map4(MarineOutpost)"
        local allowed=not entry.returnOnly or cameFrom==to
        if entry.returnDefault then
            for _,other in ipairs(places) do
                if other.returnOnly and other.fromMap==from and other.toMap==cameFrom then allowed=false end
            end
        end
        -- The event portal returns to its origin; it is never a general-purpose shortcut.
        if from=="Map(Christmas)" and start~=from then allowed=false end
        if to=="Map(Christmas)" and destination~=to then allowed=false end
        if supported and from~=to and allowed and type(entry.triggerPath)=="table" and #entry.triggerPath>0 then
            exits[from]=exits[from] or {}
            local path=table.clone(entry.triggerPath)
            path.surf=entry.surf==true
            path.largeGate=to=="Map3(BigTop)"
            exits[from][to]=path
        end
    end
end
local function mapPath(destination)
    local exits={
        ["Map2(ShibuyaMall)"]={["Map2(Shibuya)"]={"ToShibuya"}},
        ["Map1(TimberTown)"]={ ["Map2(Tunnel)"]={"Section(Route1)","TunnelEnter"}, ["Map1(Route1Cave)"]={"Triggers","CaveStart"} },
        ["Map2(Tunnel)"]={ ["Map1(TimberTown)"]={"Tunnel","ToRoute1"}, ["Map2(Shibuya)"]={"Tunnel","ToShibuya"} },
        ["Map2(Shibuya)"]={ ["Map2(ShibuyaMall)"]={"ToShibuyaMall"}, ["Map2(Tunnel)"]={"ToTunnel"}, ["Map2(ShibuyaStation)"]={"ToShibuyaStation"} },
        ["Map2(ShibuyaStation)"]={ ["Map2(Shibuya)"]={"ToShibuya"}, ["Map2(DevilsSewer)"]={"ShibuyaStation","DevilsSewerEntrance","DevilsSewerEnter"}, ["Map3(DawnIsland)"]={"NPCs","Misc","Conductor"} },
        ["Map2(DevilsSewer)"]={ ["Map2(ShibuyaStation)"]={"ToShibuyaStation"} },
        ["Map3(DawnIsland)"]={ ["Map2(ShibuyaStation)"]={"MapBuilds","Npcs","WaPieceGreeter"}, ["Map4(MarineOutpost)"]={"Surf","ToMarineFord"} },
        ["Map4(MarineOutpost)"]={ ["Map3(DawnIsland)"]={"ToDawnIsland"} },
        ["Map1(Route1Cave)"]={ ["Map1(TimberTown)"]={"Section(Route1Cave)","CaveExit"}, ["Map1(SecretLair)"]={"ToSecretLair"} },
        ["Map1(SecretLair)"]={ ["Map1(Route1Cave)"]={"ToRoute1Cave"} },
    }
    local start=player:GetAttribute("CurrentMap")
    if not start then return nil end
    if not trainers.placeRoutes then
        local ok,data=pcall(function() return require(game:GetService("ReplicatedStorage").Data.PlaceConfig) end)
        if ok and type(data.Places)=="table" then trainers.placeRoutes=data.Places end
    end
    trainers.updateRoutes(exits,trainers.placeRoutes,start,destination,player:GetAttribute("CameFromMap"))
    local queue={start}
    local paths={[start]={}}
    for i=1,20 do
        local current=queue[i]
        if not current or current==destination then break end
        for nextMap,path in pairs(exits[current] or {}) do
            if not paths[nextMap] then
                paths[nextMap]=table.clone(paths[current])
                table.insert(paths[nextMap],{from=current,to=nextMap,path=path})
                table.insert(queue,nextMap)
            end
        end
    end
    return paths[destination]
end
-- Submarine travel owns movement only while its bounded route is running.
function trainers.divingRemaining(data,elapsed)
    if type(data)~="table" or data.ok~=true then return nil end
    local freeAt,now=tonumber(data.freeAt),tonumber(data.now)
    if not freeAt or not now or freeAt~=freeAt or now~=now or math.abs(freeAt)==math.huge or math.abs(now)==math.huge then return nil end
    return math.max(0,math.ceil(freeAt-now-math.max(0,elapsed or 0)))
end
function trainers.divingText(data,elapsed)
    local seconds=trainers.divingRemaining(data,elapsed)
    if seconds==nil then return "Diving cooldown unavailable • refresh to retry" end
    local free=seconds==0 and "Free dive: READY" or ("Free dive in %d:%02d:%02d"):format(seconds//3600,seconds%3600//60,seconds%60)
    return free.."\nPaid dives available: "..math.max(0,math.floor(tonumber(data.paid) or 0))
end
function trainers.submarineStatus(message)
    local s=trainers.submarine
    s.message=message
    say("Submarine • "..message)
    if s.travelUI then s.travelUI:SetDesc(message) end
end
function trainers.refreshDiving(force)
    local s=trainers.submarine
    local now=os.clock()
    if s.data and s.divingUI then
        local age=now-s.fetchedAt
        s.divingUI:SetDesc(age>120 and "Diving status is stale • refresh to retry" or trainers.divingText(s.data,age))
    end
    if s.request or (not force and now<(s.refreshAt or 0)) then return end
    s.refreshAt=now+60
    local remote=at(game:GetService("ReplicatedStorage"),"Remotes","SubmarineRemotes","Sub_Dive")
    if not remote or not remote:IsA("RemoteFunction") then
        if s.divingUI and not s.data then s.divingUI:SetDesc("Waiting for Diving status") end
        return
    end
    local request={}
    s.request=request
    request.thread=task.spawn(function()
        local ok,data=pcall(function() return remote:InvokeServer("status") end)
        if not active or s.request~=request then return end
        s.request=nil
        if ok and trainers.divingRemaining(data,0)~=nil then
            s.data,s.fetchedAt=data,os.clock()
            if s.divingUI then s.divingUI:SetDesc(trainers.divingText(data,0)) end
        elseif s.divingUI then
            s.divingUI:SetDesc("Diving cooldown unavailable • refresh to retry")
        end
    end)
    task.delay(12,function()
        if s.request~=request then return end
        s.request=nil
        pcall(task.cancel,request.thread)
        if active and s.divingUI then s.divingUI:SetDesc("Diving status timed out • refresh to retry") end
    end)
end
function trainers.submarineWater(map,position,gateHeight)
    -- A tall Surf gate can have its center far above sea level.
    local half=(gateHeight or 0)*.5
    local rise=8+half
    local drop=math.max(25,half+8)
    local water=at(map,"Surf","OceanWater")
    if not water then return nil end
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character,at(map,"Surf","ShoreWalls"),at(map,"Surf","OceanBlockers")}
    params.RespectCanCollide=false
    local best,distance
    for radius=4,24,4 do
        for i=0,15 do
            local angle=i*math.pi/8
            local point=position+Vector3.new(math.cos(angle)*radius,0,math.sin(angle)*radius)
            local hit=world:Raycast(Vector3.new(point.X,position.Y+rise,point.Z),Vector3.new(0,-math.max(60,rise+drop),0),params)
            if hit and hit.Instance:IsDescendantOf(water) and position.Y-hit.Position.Y<=drop then
                local cost=(hit.Position-position).Magnitude
                if not distance or cost<distance then best,distance=hit.Position,cost end
            end
        end
    end
    return water,best
end
function trainers.submarineLeg(keepGoing)
    local s=trainers.submarine
    local token=s.serial
    local character=player.Character
    local deadline=os.clock()+100
    local function valid()
        return active and not paused and s.serial==token and player.Character==character and not inBattle()
            and not player:GetAttribute("InRaid") and (not keepGoing or keepGoing()) and os.clock()<deadline
    end
    local function waitFor(predicate,seconds,message)
        local untilTime=os.clock()+seconds
        while valid() and os.clock()<untilTime do
            if predicate() then return true end
            trainers.submarineStatus(message)
            task.wait(.15)
        end
        return false
    end
    s.leg=true
    local hold,camera,previous
    local function release()
        if hold then hold:Destroy();hold=nil end
        if camera then
            if camera.CameraType==Enum.CameraType.Scriptable then
                camera.CFrame=previous.cf
                camera.CameraType=previous.kind
            end
            camera=nil
        end
    end
    s.release=release
    local menuVisible=menuFrame and menuFrame.Visible
    if menuFrame then menuFrame.Visible=false end
    local ok,result=pcall(function()
        local map=currentMap()
        if not map or map.Name~="Map3(DawnIsland)" then return false end
        local gate
        if not waitFor(function()
            gate=at(map,"Surf","ToSubmarineLab")
            return gate and gate:IsA("BasePart") and at(map,"Surf","OceanWater")
        end,15,"Waiting for the black gate to load") then return false end
        if not character:GetAttribute("Surfing") then
            if not waitFor(function()
                local root,h=rig()
                return root and h and h.Health>0 and h.WalkSpeed>0 and not root.Anchored and not player:GetAttribute("InCutscene")
            end,15,"Waiting for Dawn Island") then return false end
            local root=rig()
            -- Dawn's tunnel opens on local +X. The opposite side is solid rock.
            local outward=gate.CFrame.RightVector
            local front=gate.Position+outward*(gate.Size.X*.5+35)
            local water,point=trainers.submarineWater(map,front+Vector3.yAxis*(8-gate.Size.Y*.5))
            if not point then return false end
            local hover=Vector3.new(front.X,point.Y+8,front.Z)
            hold=Instance.new("BodyPosition")
            hold.MaxForce=Vector3.new(1e6,1e6,1e6)
            hold.Position=hover
            character:PivotTo(CFrame.lookAt(hover,hover-outward))
            hold.Parent=root
            camera=world.CurrentCamera
            previous={cf=camera.CFrame,kind=camera.CameraType}
            camera.CameraType=Enum.CameraType.Scriptable
            camera.CFrame=CFrame.lookAt(hover+outward*10+Vector3.yAxis*9,point)
            root.AssemblyLinearVelocity=Vector3.zero
            root.AssemblyAngularVelocity=Vector3.zero
            task.wait(1.2)
            if not valid() then return false end
            local clicked,nextClick=false,0
            if not waitFor(function()
                if character:GetAttribute("Surfing")==true then release();return not player:GetAttribute("InCutscene") end
                local box=at(mainUI("ConfirmBox_Ui"),"Box")
                local q=at(box,"QuestionPanel","Question") or (box and box:FindFirstChild("Question",true))
                if visible(q) and q:IsA("TextLabel") and q.Text:upper():match("^%s*SURF%s*%?%s*$") then
                    local function allowed() return valid() and visible(q) and q.Text:upper():match("^%s*SURF%s*%?%s*$")~=nil end
                    click(at(box,"YesButton"),allowed)
                elseif not visible(box) then
                    local bubble=at(pg,"World","DialogueBubble","Bubble")
                    if visible(bubble) then
                        local close=at(game:GetService("ReplicatedStorage"),"Dialogue_ForceClose")
                        if close and close:IsA("BindableEvent") then close:Fire() else trainers.continueText(bubble) end
                    elseif not player:GetAttribute("InCutscene") and os.clock()>=nextClick then
                        nextClick=os.clock()+5
                        clicked=trainers.clickWater(map,water,root,point,true) or clicked
                    end
                end
                return false
            end,45,"Clicking nearby water and confirming SURF?") then
                trainers.submarineStatus(clicked and "Surf not confirmed • retry" or "Water click blocked • keep nearby water visible, then retry")
                return false
            end
        end
        -- Arm the native region gate from outside, then sail through its centre.
        local root=rig()
        local outside=gate.CFrame:PointToWorldSpace(Vector3.new(gate.Size.X*.5+28,0,0))
        local relative=gate.CFrame:PointToObjectSpace(root.Position)
        if relative.X<0 and math.abs(relative.Z)<gate.Size.Z*.5+12 then
            character:PivotTo(CFrame.new(outside.X,root.Position.Y,outside.Z))
            task.wait(.35)
        end
        for index,aim in ipairs({outside,gate.Position}) do
            local reached=waitFor(function()
                if player:GetAttribute("CurrentMap")=="Map3(SubmarineLab)" then return true end
                local r=rig()
                if not r or not character:GetAttribute("Surfing") then s.drive=nil;return false end
                s.drive={aim=aim,expires=os.clock()+.5}
                return flat(r.Position,aim)<2.5
            end,30,index==1 and "Surfing outside the black gate" or "Entering the submarine black gate")
            s.drive=nil
            trainers.stopSurfDrive()
            if not reached then return false end
            if index==1 then task.wait(.5) end
        end
        return waitFor(function()
            return player:GetAttribute("CurrentMap")=="Map3(SubmarineLab)" and currentMap()~=nil and not player:GetAttribute("InCutscene")
        end,25,"Waiting for Submarine Lab")
    end)
    release()
    s.release=nil
    s.drive,s.leg=nil,nil
    if active and menuFrame then menuFrame.Visible=menuVisible end
    trainers.stopSurfDrive()
    if not ok then trainers.debug("Submarine","travel",tostring(result),true) end
    if not ok or result~=true then
        trainers.submarineStatus(valid() and "Travel stopped • check Surf or the gate, then retry" or "Travel cancelled or timed out")
        return false
    end
    trainers.submarineStatus("Arrived at Submarine Lab")
    return true
end
local function healDoor(map)
    local saved=opt.healLocations[map.Name]
    local reference=map.Name=="Map2(Shibuya)" and Vector3.new(-13.53,.397,-68.32)
    if type(saved)=="table" and #saved==3 then reference=Vector3.new(saved[1],saved[2],saved[3]) end
    local door,score=nil,math.huge
    for _,v in ipairs(map:GetDescendants()) do
        if v.Name=="EntranceTrigger" and v:IsA("BasePart") and v.Parent.Name=="AniCenter" and not v:FindFirstAncestor("BattleScenes") then
            local cost=reference and (v.Position-reference).Magnitude or v.Position.X
            if cost<score then door,score=v,cost end
        end
    end
    if door then
        local pos=door.Position
        opt.healLocations[map.Name]={pos.X,pos.Y,pos.Z}
    end
    return door
end
if not healMaps[opt.healZone] then opt.healZone="Route 1" end
choice(travelPage,"Healing Center","healZone",{"Route 1","Shibuya","Dawn Island","Marine Ford"})
function trainers.travelPrompt(line,dest)
    for _,bad in ipairs({"trade","purchase","buy ","sell ","robux","rematch","battle","quest","invite","gift","delete"}) do
        if line:find(bad,1,true) then return false end
    end
    local name=dest:match("%((.-)%)") or ""
    name=name:gsub("(%l)(%u)","%1 %2"):lower()
    if #name>0 and line:find(name,1,true) then return true end
    if dest=="Map3(DawnIsland)" and line:find("route 2",1,true) then return true end
    for _,word in ipairs({"travel","teleport","board","train","ride","surf","enter","leave","depart","return to","go to","proceed","continue"}) do
        if line:find("%f[%a]"..word.."%f[%A]") then return true end
    end
    return false
end
trainers.travelSurf={}
function trainers.travelSurfLeg(leg,keepGoing)
    local s=trainers.travelSurf
    local origin=leg.from
    local camera,previous,hold,home,character
    local function allowed()
        return active and not paused and not inBattle() and not player:GetAttribute("InRaid")
            and (not keepGoing or keepGoing())
    end
    local function release()
        if hold then
            hold:Destroy();hold=nil
            if home and character==player.Character and player:GetAttribute("CurrentMap")==origin
                and not character:GetAttribute("Surfing") and not player:GetAttribute("InCutscene") and not inBattle() then
                character:PivotTo(home)
            end
        end
        s.drive,s.map=nil,nil
        trainers.stopSurfDrive()
        if camera and previous then pcall(function() camera.CameraType=previous.kind;camera.CFrame=previous.cf end) end
        camera,previous=nil,nil
    end
    local ok,result=pcall(function()
        local map,root,h,gate,stable
        if trainers.currentRoomName()=="Room(AniCenter)" then
            local room=at(world,"SharedRooms","Room(AniCenter)")
            local exit=room and (room:FindFirstChild("ExitTrigger",true) or room:FindFirstChild("AniDoor"))
            if not exit or not exit:IsA("BasePart") then return false end
            say("Travel - leaving AniCenter")
            local deadline=os.clock()+15
            repeat
                if not allowed() or os.clock()>deadline then return false end
                local r,hum=rig()
                if r and hum and not r.Anchored and hum.WalkSpeed>0 and not player:GetAttribute("InCutscene") then
                    if (r.Position-exit.Position).Magnitude>12 then player.Character:PivotTo(exit.CFrame*CFrame.new(0,2,5)) end
                    hum:MoveTo(exit.Position)
                end
                task.wait(.4)
            until not trainers.currentRoomName() and not player:GetAttribute("InIndoorArea")
        end
        local gateReady=false
        local deadline=os.clock()+90
        while not gateReady and os.clock()<=deadline do
            if not allowed() then return false end
            if player:GetAttribute("CurrentMap")==leg.to then return true end
            map=currentMap();root,h=rig()
            gate=map and map.Name==origin and at(map,table.unpack(leg.path))
            local cover=at(pg,"ChunkFadeGui")
            cover=cover and cover:FindFirstChildWhichIsA("Frame")
            local loading=cover and visible(cover) and cover.BackgroundTransparency<.98
            if gate and gate:IsA("BasePart") and root and h and h.Health>0 and h.WalkSpeed>0 and not root.Anchored
                and not player:GetAttribute("InCutscene") and not loading then
                stable=stable or os.clock()
                gateReady=os.clock()-stable>=1.2
            else stable=nil end
            if not gateReady then
                say("Travel • waiting for Marineford map and Surf gate")
                task.wait(.25)
            end
        end
        if not gateReady then say("Travel • Surf gate load timed out");return false end
        say("Travel • finding water beside Marineford gate")
        local localPoint=gate.Size.X<gate.Size.Z and Vector3.new(gate.Size.X*.5+20,0,0) or Vector3.new(0,0,gate.Size.Z*.5+20)
        local outside=gate.CFrame:PointToWorldSpace(localPoint)
        local otherSide=gate.CFrame:PointToWorldSpace(-localPoint)
        if (root.Position-otherSide).Magnitude<(root.Position-outside).Magnitude then outside,otherSide=otherSide,outside end
        if player.Character:GetAttribute("Surfing")~=true then
            local hover=Vector3.new(outside.X,gate.Position.Y+2,outside.Z)
            local water,point=trainers.submarineWater(map,hover,gate.Size.Y)
            if not point then
                outside=otherSide
                hover=Vector3.new(outside.X,gate.Position.Y+2,outside.Z)
                water,point=trainers.submarineWater(map,hover,gate.Size.Y)
            end
            if not water or not point then say("Travel • no nearby water at the Marineford gate");return false end
            hover=Vector3.new(outside.X,point.Y+8,outside.Z)
            character=player.Character
            home=character:GetPivot()
            hold=Instance.new("BodyPosition")
            hold.MaxForce=Vector3.new(1e6,1e6,1e6)
            hold.Position=hover
            player.Character:PivotTo(CFrame.lookAt(hover,point+Vector3.new(0,0,5)))
            root.AssemblyLinearVelocity=Vector3.zero
            hold.Parent=root
            camera=world.CurrentCamera
            previous={kind=camera.CameraType,cf=camera.CFrame}
            camera.CameraType=Enum.CameraType.Scriptable
            camera.CFrame=CFrame.lookAt(hover+Vector3.new(0,9,12),point)
            task.wait(1.2)
            local untilAt,nextClick,attempt=os.clock()+35,0,0
            say("Travel • activating Surf for Marineford")
            while allowed() and currentMap()==map and os.clock()<untilAt and player.Character:GetAttribute("Surfing")~=true do
                local box=at(mainUI("ConfirmBox_Ui"),"Box")
                local q=at(box,"QuestionPanel","Question") or (box and box:FindFirstChild("Question",true))
                if visible(q) and q.Text:upper():match("^%s*SURF%s*%?%s*$") then
                    click(at(box,"YesButton"),function() return allowed() and visible(q) and q.Text:upper():match("^%s*SURF%s*%?%s*$")~=nil end)
                elseif not visible(box) and os.clock()>=nextClick and not player:GetAttribute("InCutscene") then
                    nextClick=os.clock()+5
                    attempt+=1
                    local detector=at(water,"ClickDetector")
                    if attempt%3==2 and detector and (root.Position-point).Magnitude<=detector.MaxActivationDistance then
                        pcall(fireclickdetector,detector)
                    elseif attempt%3==0 then
                        trainers.clickWater(map,water,root,point)
                    else
                        trainers.clickWater(map,water,root,point,true)
                    end
                end
                task.wait(.25)
            end
            if player.Character:GetAttribute("Surfing")~=true then say("Travel • Surf confirmation failed");return false end
            release()
        end
        s.map=origin
        say("Travel • sailing through Marineford gate")
        for _,aim in ipairs({outside,gate.Position}) do
            local untilAt=os.clock()+60
            local reached=false
            repeat
                if not allowed() then return false end
                if player:GetAttribute("CurrentMap")==leg.to then return true end
                root,h=rig()
                if not root or not h or player.Character:GetAttribute("Surfing")~=true then say("Travel • Surf ended before the gate");return false end
                local offset=root.Position-aim
                reached=Vector3.new(offset.X,0,offset.Z).Magnitude<2.5
                s.drive={aim=aim,expires=os.clock()+.7}
                task.wait(.15)
            until reached or os.clock()>untilAt
            if not reached then say("Travel • Surf path blocked; retry from open water");return false end
        end
        local untilAt=os.clock()+20
        repeat
            task.wait(.25)
            if player:GetAttribute("CurrentMap")==leg.to then return true end
        until not allowed() or os.clock()>untilAt
        say("Travel • Marineford gate did not confirm")
        return false
    end)
    release()
    if not ok then trainers.debug("Travel","marine-surf",tostring(result),true) end
    return ok and result==true
end

local function followMaps(path,dest,zone,heal,keepGoing)
    local lastGate
    for i=1,#path+1 do
        local leg=path[i]
        if leg and leg.from=="Map3(DawnIsland)" and leg.to=="Map3(SubmarineLab)" then
            if not trainers.submarineLeg(keepGoing) then return false end
            continue
        end
        if leg and leg.path.surf and (leg.from=="Map4(MarineOutpost)" or leg.to=="Map4(MarineOutpost)") then
            if not trainers.travelSurfLeg(leg,keepGoing) then return false end
            continue
        end
        local expected=leg and leg.from or dest
        local gate=leg and leg.path[#leg.path]
        local outbound=gate=="Conductor"
        local train=outbound or gate=="WaPieceGreeter"
        local ticket=outbound and "Wa Piece Train -> Route 2" or "Wa Piece Train -> Shibuya Station"
        local confirmTransition=leg~=nil
        local attempts,retryAt=0,0
        local untilTime=os.clock()+120
        local stable,previous,previousRoot,previousMap
        local stage=("Step %d/%d • %s"):format(i,#path+1,expected)
        while true do
            if keepGoing and not keepGoing() then return end
            if not active or paused or inBattle() or player:GetAttribute("InRaid") then return end
            local map=currentMap()
            if confirmTransition and map and map.Name==leg.to then break end
            local root,h=rig()
            local fade=at(pg,"ChunkFadeGui")
            local cover=fade and fade:FindFirstChildWhichIsA("Frame")
            local loading=cover and visible(cover) and cover.BackgroundTransparency<.98
            if lastGate and map and map.Name==lastGate.from then
                local box=at(mainUI("ConfirmBox_Ui"),"Box")
                local question=box and box:FindFirstChild("Question",true)
                local yes=at(box,"YesButton")
                local bubble=at(pg,"World","DialogueBubble","Bubble")
                if not visible(box) and visible(bubble) and (lastGate.path[#lastGate.path]=="Conductor" or lastGate.path[#lastGate.path]=="WaPieceGreeter") then
                    trainers.continueText(bubble)
                    retryAt=os.clock()+3
                elseif visible(question) and question:IsA("TextLabel") and usable(yes) then
                    local line=question.Text:lower()
                    if trainers.travelPrompt(line,lastGate.to) then
                        local sent=click(yes,function()
                            return travelling and active and not paused and not inBattle() and currentMap()==map
                                and visible(question) and question.Text:lower()==line and usable(yes)
                        end)
                        if sent then say("Travel • waiting for map change"); trainers.debug("Travel","yes","Yes sent • "..lastGate.to)
                        elseif os.clock()>=busyUntil then say("Travel • waiting for Yes button to be clear") end
                    end
                    retryAt=os.clock()+5
                end
            end
            local point
            local reason="waiting for map"
            if map and map.Name==expected then
                reason="waiting for transition"
                if leg and leg.path.surf and not (player.Character and player.Character:GetAttribute("Surfing")==true) then
                    notify("Enter Surf before travelling to "..leg.to)
                    return false
                end
                if root and h and h.Health>0 and h.WalkSpeed>0 and not root.Anchored and not player:GetAttribute("InCutscene") and not loading then
                    if leg then
                        point=map
                        for _,key in ipairs(leg.path) do point=point and (point:FindFirstChild(key) or point:FindFirstChild(key,true)) end
                        reason="waiting for gate "..leg.path[#leg.path]
                    elseif heal then
                        point=healDoor(map)
                        reason="waiting for AniCenter"
                    else
                        point=map:FindFirstChildWhichIsA("BasePart",true) and map
                        reason="waiting for terrain"
                    end
                end
            end
            if point and (point==map or point:IsA("PVInstance")) then
                if point~=previous or root~=previousRoot or map~=previousMap then stable=os.clock() end
                previous,previousRoot,previousMap=point,root,map
                if os.clock()-stable>=1.2 and os.clock()>=retryAt and attempts<5 then
                    if leg or heal then
                        lastGate=leg
                        local cf=point:GetPivot()
                        local offset=leg and 2 or 1
                        if leg and leg.path.largeGate and point:IsA("BasePart") then
                            -- Native region gates must first see the player outside their full bounds.
                            local outside=point.Size.Z/2+18
                            player.Character:PivotTo(cf*CFrame.new(0,0,outside))
                            root.AssemblyLinearVelocity=Vector3.zero
                            task.wait(2)
                            if not active or paused or inBattle() or (keepGoing and not keepGoing()) then return end
                            if currentMap()~=map then break end
                            player.Character:PivotTo(cf)
                        elseif train then
                            local detector=point:FindFirstChildWhichIsA("ClickDetector",true)
                            if not detector or point:GetAttribute("TravelNPC")~=ticket then
                                notify("Train NPC unavailable • "..gate); return
                            end
                            local pos=cf:PointToWorldSpace(Vector3.new(0,1,-5))
                            player.Character:PivotTo(CFrame.lookAt(pos,Vector3.new(cf.Position.X,pos.Y,cf.Position.Z)))
                            root.AssemblyLinearVelocity=Vector3.zero
                            task.wait(.65)
                            if not active or paused or inBattle() or (keepGoing and not keepGoing()) then return end
                            if currentMap()==map and detector.Parent and not player:GetAttribute("InCutscene") then
                                local distance=(root.Position-cf.Position).Magnitude
                                if distance<=detector.MaxActivationDistance then fireclickdetector(detector) end
                            end
                        elseif confirmTransition and attempts>0 then
                            -- Re-enter from outside the trigger if the first touch was missed.
                            local z=(attempts%2==1 and 1 or -1)*6
                            player.Character:PivotTo(cf*CFrame.new(0,2,z))
                            h:MoveTo(cf.Position)
                        else
                            player.Character:PivotTo(cf*CFrame.new(0,offset,0))
                        end
                        root.AssemblyLinearVelocity=Vector3.zero
                        root.AssemblyAngularVelocity=Vector3.zero
                    end
                    if not confirmTransition then break end
                    attempts=attempts+1
                    retryAt=os.clock()+9
                end
                reason=attempts>0 and ("waiting for "..leg.to.." • "..gate.." "..attempts.."/5") or "waiting for stability"
            else
                previous=nil
            end
            if not visible(at(mainUI("ConfirmBox_Ui"),"Box")) then say(stage.." • "..reason) end
            if os.clock()>=untilTime then notify(stage.." • Timed out after 120s "..reason); return end
            task.wait(.25)
        end
    end
    if heal then pcall(saveConfig) end
    notify((heal and "At AniCenter • " or "Arrived • ")..zone)
    return true
end
function trainers.npcSaveHome()
    if not trainers.on or trainers.npcHome or opt.sideQuest or inBattle() or trainers.currentRoomName() then return end
    local map=currentMap()
    if not map or map.Name~=trainers.zone or not player.Character then return end
    trainers.npcHome={map=trainers.zone,cf=player.Character:GetPivot(),character=player.Character,job=game.JobId}
    trainers.target=nil
    trainers.fastNPCSession=nil
    trainers.sailing,trainers.shore,trainers.shoreClick=nil,nil,nil
    trainers.shoreTries=0
end
local function travelTask(callback)
    if travelling then notify("Travelling"); return end
    trainers.npcSaveHome()
    travelling=true
    halt()
    trainers.stopSurfDrive()
    task.spawn(function()
        local ok,err=pcall(callback)
        travelling=false
        if not ok then warn(tostring(err)); notify("Travel interrupted") end
    end)
end
function trainers.wildTravel(root)
    local area=opt.area
    local dest=trainers.wildMaps[area]
    if not dest then return false end
    local function allowed()
        return active and opt.farm and opt.area==area and not paused and not trainers.on and not opt.sideQuest
            and not opt.fly and not inBattle() and not player:GetAttribute("InRaid") and not recovery.running
            and not recovery.pending and not trainers.hopPending
    end
    updateMap()
    if not map or not allowed() or player:GetAttribute("InCutscene") then halt();return true end
    if trainers.currentRoomName() then halt();say("Wild - leave the room first");return true end
    local now=os.clock()
    if area=="Shibuya Sewers" and map.Name=="Map2(ShibuyaStation)" then
        for obj,label in pairs(bushes) do
            if label==area and obj:IsDescendantOf(map) then dest=map.Name;break end
        end
    end
    if map.Name~=dest then
        halt()
        if trainers.wildRetryArea==area and now<(trainers.wildRetryAt or 0) then say("Wild - waiting to retry "..area);return true end
        trainers.wildRetryArea,trainers.wildRetryAt=area,now+12
        local route=mapPath(dest)
        if not route then say("Wild - no route to "..area);return true end
        anchor,bush,avoid,lockedArea=nil,nil,nil,nil
        trainers.caveState,trainers.weed=nil,nil
        restoreMove()
        travelTask(function()
            if allowed() and not followMaps(route,dest,area,false,allowed) then trainers.wildRetryAt=os.clock()+12 end
        end)
        return true
    end
    trainers.wildRetryAt=nil
    if area=="Route 3" or trainers.caveSelected() then return false end
    local pos=root.Position
    if anchor and bush and bushes[bush]==area and bush:IsDescendantOf(map) and (anchor-pos).Magnitude<=opt.range then return false end
    local nearest,dist=nil,math.huge
    for obj,label in pairs(bushes) do
        if label==area and obj:IsDescendantOf(map) and (not trainers.badLanding or obj~=trainers.badLanding or now>=trainers.retryLanding) then
            local d=(where(obj)-pos).Magnitude
            if d<dist then nearest,dist=obj,d end
        end
    end
    if not nearest then halt();say("Wild - loading "..area);return true end
    local point=where(nearest)
    if dist<=math.min(55,opt.range) and math.abs(pos.Y-point.Y)<18 then
        if not anchor or (anchor-point).Magnitude>opt.range then anchor=pos end
        return false
    end
    halt()
    if now<(trainers.nextWildLanding or 0) then return true end
    trainers.nextWildLanding=now+3
    local params=RaycastParams.new()
    params.RespectCanCollide=true
    params.FilterDescendantsInstances={player.Character,nearest}
    local hit=world:Raycast(point+Vector3.new(0,6,0),Vector3.new(0,-24,0),params)
    if not hit or hit.Normal.Y<.6 or hit.Material==Enum.Material.Water then
        trainers.badLanding,trainers.retryLanding=nearest,now+15
        say("Wild - no safe ground at "..area);return true
    end
    restoreMove()
    anchor,bush,avoid,lockedArea=hit.Position,nil,nil,nil
    player.Character:PivotTo(CFrame.new(anchor+Vector3.new(0,3,0)))
    root.AssemblyLinearVelocity=Vector3.zero
    say("Wild - arriving at "..area)
    return true
end
function trainers.npcHomeValid(home)
    return home and trainers.on and trainers.zone==home.map and home.job==game.JobId and home.character==player.Character
end
function trainers.npcResume()
    local home=trainers.npcHome
    if not home then return false end
    if not trainers.npcHomeValid(home) then trainers.npcHome=nil;return false end
    if paused or not active or travelling or inBattle() or player:GetAttribute("InRaid") or recovery.running or recovery.pending
        or trainers.hunt.busy or trainers.hunt.session or trainers.raidDrop or trainers.hopPending then return false end
    local function allowed()
        return active and not paused and trainers.npcHome==home and trainers.npcHomeValid(home) and not opt.fly
            and not inBattle() and not player:GetAttribute("InRaid") and not recovery.running and not recovery.pending
            and not trainers.hunt.busy and not trainers.hunt.session and not trainers.raidDrop
            and not drops.watch() and not trainers.eventFight and not trainers.eventLoot
            and (not opt.huntPresents or (trainers.presents and trainers.presents.done))
    end
    if not allowed() then return false end
    if currentMap() and currentMap().Name==home.map then trainers.npcHome=nil;trainers.nextAt=0;return false end
    if trainers.currentRoomName() then say("Auto NPC • leave the current room to return to farming");return true end
    if os.clock()<(home.retryAt or 0) then say("Auto NPC • waiting to retry farming return");return true end
    travelTask(function()
        if not allowed() then return end
        say("Auto NPC • returning to "..home.map)
        local route=mapPath(home.map)
        local returned=route and followMaps(route,home.map,"Auto NPC farming map",false,allowed)
        if returned and allowed() then
            local root,h=rig()
            if root and h and h.Health>0 and h.WalkSpeed>0 and not root.Anchored and not trainers.currentRoomName() then
                halt()
                player.Character:PivotTo(home.cf)
                root.AssemblyLinearVelocity=Vector3.zero
                task.wait(.3)
                if allowed() and currentMap() and currentMap().Name==home.map and (player.Character:GetPivot().Position-home.cf.Position).Magnitude<8 then
                    trainers.npcHome=nil
                    trainers.target=nil
                    trainers.nextAt=0
                    say("Auto NPC • back at farming location")
                    return
                end
            end
        end
        if trainers.npcHome==home then home.retryAt=os.clock()+5;say("Auto NPC • farming return pending; retrying") end
    end)
    return true
end
function trainers.queueLoader()
    if trainers.hunt.queued then return true end
    local queue=queue_on_teleport or queue_on_tp
    if type(queue)~="function" then return false end
    local queued=([[local env=getgenv()
local function running()
    local boot=env.AquaAnimonBoot
    return type(env.AquaAnimonClose)=="function"
        or (type(boot)=="table" and type(boot.at)=="number" and os.clock()-boot.at<150)
end
if running() then return end
local deadline=os.clock()+120
local function ready()
    if not game:IsLoaded() then return false end
    local player=game:GetService("Players").LocalPlayer
    local storage=game:GetService("ReplicatedStorage")
    local data=storage:FindFirstChild("Data")
    local modules=storage:FindFirstChild("Modules")
    local remotes=storage:FindFirstChild("Remotes")
    return player and player:FindFirstChild("PlayerGui")
        and data and data:FindFirstChild("AnimonData")
        and modules and modules:FindFirstChild("BattleGuiModules")
        and remotes and remotes:FindFirstChild("RaidRemotes")
end
while not ready() do
    if running() or (game:IsLoaded() and game.GameId~=9936837729) then return end
    if os.clock()>=deadline then warn("[Aqua] Game data still loading; queued execution skipped");return end
    task.wait(.5)
end
if game.GameId~=9936837729 or running() then return end
local path="AquaAnimon-hopfix-"..%q..".luau"
if type(isfile)=="function" and isfile(path) then
    loadstring(readfile(path))()
else
    local source=game:HttpGet("https://raw.githubusercontent.com/aquapy1075-blip/AquaAnimon/main/AquaAnimon.luau")
    if not running() then loadstring(source)() end
end]]):format(trainers.version)
    local ok,result=pcall(queue,queued)
    if ok and result~=false then trainers.hunt.queued=true;return true end
    return false
end
function trainers.coopNote(message)
    local c=trainers.coop
    if c.message==message then return end
    local ownsStatus=status=="Co-op • "..tostring(c.message)
    c.busyNote=nil
    c.message=message
    if ownsStatus then say("Co-op • "..message) end
    if c.ui then pcall(function() c.ui:SetDesc(message) end) end
end
function trainers.coopTargets()
    if opt.coopRole~="Host" and opt.coopRole~="Member" then return {} end
    local targets=trainers.coopTargetList(opt)
    if #targets<1 or #targets>7 then return {} end
    for _,target in ipairs(targets) do if target.id==player.UserId then return {} end end
    return targets
end
function trainers.coopSignature()
    local parts={}
    for _,target in ipairs(trainers.coopTargets()) do
        table.insert(parts,tostring(target.id)..":"..target.name:lower())
    end
    return tostring(opt.coopRole).."/"..table.concat(parts,",")
end
function trainers.coopReset()
    trainers.coop.busyNote=nil
    trainers.coop.absent=nil
    local c=trainers.coop
    c.generation=c.generation+1
    c.applyRequest,c.target,c.presence,c.pending,c.resolving,c.roundActive,c.readySent,c.boss=nil,nil,nil,nil,nil,nil,nil,nil
    c.refs,c.check,c.packet,c.packetAt,c.awaitingGate=nil,nil,nil,nil,nil
    c.nextPoll,c.nextFollow=0,0
    c.linkTarget,c.linkAt,c.linkPresence,c.linkPending,c.following,c.lastFollow,c.presenceAt=nil,nil,nil,nil,nil,nil,nil
    c.nextLink=0
    c.linkFallbackUntil=nil
    c.linkHere,c.linkBlockedJob=nil,nil
end
function trainers.coopConfigured()
    local targets=trainers.coopTargets()
    if opt.coopRole=="Host" or opt.coopRole=="Member" then return #targets>=1 and #targets<=7 end
    return false
end
function trainers.coopApplyPartner(name)
    local c=trainers.coop
    local previousText=trainers.coopInputText(opt)
    local function syncInput(text)
        c.candidate=text
        if c.inputUI then pcall(function() c.inputUI:Set(text) end) end
    end
    if opt.coopRole~="Host" and opt.coopRole~="Member" then
        syncInput(previousText)
        notify("Choose Host or Member before applying co-op names.")
        return
    end
    if travelling or inBattle() or player:GetAttribute("InRaid") or c.following or c.awaitingGate or c.roundActive or trainers.hopPending or trainers.raidDrop then
        syncInput(previousText)
        notify("Finish travel, raid or co-op activity before changing names.")
        return
    end
    local role=opt.coopRole
    local names,reason=trainers.parseCoopNames(name,role)
    if not names then
        syncInput(previousText)
        notify(reason or "Invalid co-op names")
        return
    end
    local previous={
        coopRole=opt.coopRole,coopPeerId=opt.coopPeerId,coopPeerName=opt.coopPeerName,
        coopMembers=table.clone(opt.coopMembers or {}),
    }
    trainers.coopReset()
    local generation=c.generation
    local request={generation=generation,role=role,names=names,previous=previous,previousText=previousText,started=os.clock()}
    c.resolving,c.applyRequest=request.started,request
    trainers.coopNote("Resolving "..#names..(#names==1 and " co-op target" or " co-op targets"))
    local function current()
        return active and c.generation==generation and c.applyRequest==request
    end
    local function fail(message)
        if not current() then return end
        c.applyRequest,c.resolving=nil,nil
        opt.coopRole,opt.coopPeerId,opt.coopPeerName=previous.coopRole,previous.coopPeerId,previous.coopPeerName
        opt.coopMembers=table.clone(previous.coopMembers)
        syncInput(previousText)
        trainers.coopNote(message)
        notify(message)
    end
    task.spawn(function()
        local results,threads={},{}
        for index=1,#names do
            local slot,username=index,names[index]
            local thread=task.spawn(function()
                local ok,id=pcall(function() return Players:GetUserIdFromNameAsync(username) end)
                if results[slot]~=nil then return end
                if not ok or type(id)~="number" or id~=id or id<=0 or id==math.huge or id%1~=0 then
                    results[slot]={ok=false,reason="Lookup failed for @"..username.."; previous targets kept"}
                elseif id==player.UserId then
                    results[slot]={ok=false,reason="Use a different Roblox account than your own; previous targets kept"}
                else
                    results[slot]={ok=true,id=id,name=username}
                end
            end)
            if thread~=nil then table.insert(threads,thread) end
        end
        local deadline=os.clock()+20
        while current() do
            local complete=true
            for index=1,#names do if results[index]==nil then complete=false;break end end
            if complete or os.clock()>=deadline then break end
            task.wait(.05)
        end
        if not current() then
            for _,thread in ipairs(threads) do if type(task.cancel)=="function" then pcall(task.cancel,thread) end end
            return
        end
        local complete=true
        for index=1,#names do if results[index]==nil then complete=false;break end end
        if not complete then
            for _,thread in ipairs(threads) do if type(task.cancel)=="function" then pcall(task.cancel,thread) end end
            fail("Co-op name lookup timed out; previous targets kept")
            return
        end
        local resolved,ids={},{}
        for index=1,#names do
            local item=results[index]
            if not item or not item.ok then fail(item and item.reason or "Co-op name lookup failed; previous targets kept");return end
            if ids[item.id] then fail("Duplicate Roblox account for @"..item.name.."; previous targets kept");return end
            ids[item.id]=true
            table.insert(resolved,{id=item.id,name=item.name})
        end
        if not current() then return end
        if opt.coopRole~=role then fail("Co-op role changed; previous targets kept");return end
        local nextMembers,nextId,nextName={},0,""
        if role=="Host" then
            nextMembers=resolved
            nextId,nextName=resolved[1].id,resolved[1].name
        else
            nextId,nextName=resolved[1].id,resolved[1].name
            for index=2,#resolved do table.insert(nextMembers,resolved[index]) end
        end
        opt.coopRole,opt.coopMembers,opt.coopPeerId,opt.coopPeerName=role,nextMembers,nextId,nextName
        local saved=pcall(function()
            saveConfig()
            local stored=http:JSONDecode(readfile(file))
            assert(type(stored)=="table" and stored.coopRole==role and stored.coopPeerId==nextId and stored.coopPeerName==nextName,"Co-op roster read-back mismatch")
            assert(type(stored.coopMembers)=="table","Co-op roster missing from saved config")
            local expected=nextMembers
            assert(#stored.coopMembers==#expected,"Co-op roster count read-back mismatch")
            for index,item in ipairs(expected) do
                local other=stored.coopMembers[index]
                assert(type(other)=="table" and other.id==item.id and other.name==item.name,"Co-op roster read-back mismatch")
            end
        end)
        if not saved then
            fail("Could not save co-op targets; previous targets restored")
            return
        end
        if not current() then return end
        c.applyRequest,c.resolving=nil,nil
        trainers.coopReset()
        local canonical=trainers.coopInputText(opt)
        syncInput(canonical)
        local message
        if role=="Host" then
            message="Host roster saved • "..trainers.coopLabel(opt)
        else
            message="Partner @"..nextName.." • "..nextId.." • "..trainers.coopLabel(opt).." • Link lookup + Roblox friend fallback"
        end
        trainers.coopNote(message)
        notify(message)
    end)
end
function trainers.coopBind()
    local c=trainers.coop
    if os.clock()<(c.nextBind or 0) then return end
    c.nextBind=os.clock()+5
    local event=at(game:GetService("ReplicatedStorage"),"Remotes","RaidRemotes","Raid_LobbyTick")
    if event and c.boundTick~=event then
        c.boundTick=event
        connect(event.OnClientEvent,function(packet)
            if not active or type(packet)~="table" or player:GetAttribute("InRaid")~=true then return end
            local members={}
            for _,member in ipairs(type(packet.members)=="table" and packet.members or {}) do
                if type(member)=="table" then
                    table.insert(members,{userId=member.userId,slot=member.slot,ready=member.ready,fighting=member.fighting,lead=member.lead,leadSpecies=member.leadSpecies})
                end
            end
            c.packet={members=members,endsAt=packet.endsAt,finished=packet.finished,battling=packet.battling}
            c.packetAt=os.clock()
        end)
    end
    if not c.boundPlayer then
        c.boundPlayer=true
        connect(player:GetAttributeChangedSignal("InRaid"),function()
            c.packet,c.packetAt=nil,nil
            if player:GetAttribute("InRaid")~=true then c.readySent,c.refs,c.check=nil,nil,nil end
        end)
    end
end
function trainers.coopPollFriend()
    local c=trainers.coop
    local now=os.clock()
    if c.pending or now<(c.nextPoll or 0) then return end
    local request={generation=c.generation,peerId=opt.coopPeerId,started=now}
    c.pending=request
    c.nextPoll=now+35
    task.spawn(function()
        local ok,friends=pcall(function() return player:GetFriendsOnlineAsync(200) end)
        if not active or c.pending~=request or c.generation~=request.generation then return end
        c.pending=nil
        c.target=nil
        if not ok or type(friends)~="table" then c.presence="Friend lookup failed; retrying"; return end
        c.target,c.presence=trainers.coopFriendTarget(friends,request.peerId,game.PlaceId,game.JobId)
        c.presenceAt=os.clock()
    end)
end
function trainers.coopPollLink()
    local c=trainers.coop
    local now=os.clock()
    if opt.coopRole~="Member" or c.linkPending or now<(c.nextLink or 0) then return end
    c.nextLink=now+8
    local remote=at(game:GetService("ReplicatedStorage"),"Remotes","TravelRemotes","Travel_Find")
    if not remote then c.linkPresence="Link lookup unavailable • using friends";return end
    local request={generation=c.generation,peerId=opt.coopPeerId,name=opt.coopPeerName,started=now}
    c.linkPending=request
    task.spawn(function()
        local ok,packet=pcall(function() return remote:InvokeServer(request.name) end)
        if not active or c.linkPending~=request or c.generation~=request.generation or opt.coopRole~="Member" or opt.coopPeerId~=request.peerId then return end
        c.linkPending=nil
        c.linkTarget=nil
        if not ok then c.linkPresence="Link lookup failed • using friends";return end
        c.linkTarget,c.linkPresence=trainers.coopLinkTarget(packet,request.peerId,game.JobId)
        c.linkAt=os.clock()
        c.linkHere=type(packet)=="table" and packet.ok==true and packet.userId==request.peerId and packet.key=="Main" and packet.jobId==game.JobId
        c.linkBlockedJob=c.linkPresence=="Host server full" and packet.jobId or nil
        if trainers.hopSlowReason(c.linkPresence) then c.nextLink=os.clock()+30 end
    end)
end
function trainers.coopFollow(jobId,method)
    local c=trainers.coop
    if not active or opt.coopRole~="Member" or c.following or travelling or inBattle() or player:GetAttribute("InRaid") or paused
        or opt.fly or player:GetAttribute("InCutscene") or player:GetAttribute("DialogueOpen") or Players:GetPlayerByUserId(opt.coopPeerId) then return end
    method=method=="link" and "link" or "friend"
    c.nextFollow=os.clock()+3
    if not pcall(saveConfig) then
        c.nextFollow=os.clock()+30
        c.target,c.presence=nil,"Cannot follow until the co-op config is saved"
        trainers.coopNote(c.presence)
        return
    end
    if not trainers.queueLoader() then
        c.nextFollow=os.clock()+30
        c.target,c.presence=nil,"Executor teleport queue unavailable; auto-follow paused"
        trainers.coopNote(c.presence)
        return
    end
    local generation,peerId=c.generation,opt.coopPeerId
    local request={generation=generation,jobId=jobId,method=method}
    c.following=request
    travelTask(function()
        local function valid()
            return active and not paused and c.generation==generation and c.following==request and opt.coopRole=="Member"
                and opt.coopPeerId==peerId and not Players:GetPlayerByUserId(peerId) and not inBattle()
                and not player:GetAttribute("InRaid") and not player:GetAttribute("InCutscene") and not player:GetAttribute("DialogueOpen") and not opt.fly
        end
        if not valid() then if c.following==request then c.following=nil end;return end
        local service=game:GetService("TeleportService")
        local failed=false
        local conn=service.TeleportInitFailed:Connect(function(who,_,message,place,options)
            if who==player and place==game.PlaceId and (not options or options.ServerInstanceId=="" or options.ServerInstanceId==jobId) then
                failed=true
                request.failure=message
                if c.following==request and c.generation==generation then trainers.coopNote("Follow failed • "..tostring(message).." • trying alternate route") end
            end
        end)
        local nativeConn
        local nativeFailed=method=="link" and at(game:GetService("ReplicatedStorage"),"Remotes","TravelRemotes","Travel_Failed")
        if nativeFailed then
            nativeConn=nativeFailed.OnClientEvent:Connect(function(message)
                if c.following~=request or c.generation~=generation then return end
                failed=true;request.failure=message
                trainers.coopNote("Link join failed • "..tostring(message):sub(1,120).." • trying friend fallback")
            end)
        end
        c.lastFollow=method
        trainers.coopNote("Following Host @"..opt.coopPeerName.." • "..method.." • "..jobId:sub(1,8))
        task.spawn(function()
            request.ok,request.result=pcall(function()
                if not valid() then return {ok=false,message="Follow cancelled"} end
                if method=="link" then
                    local remote=at(game:GetService("ReplicatedStorage"),"Remotes","TravelRemotes","Travel_Go")
                    if not remote then return {ok=false,message="Link travel unavailable"} end
                    return remote:InvokeServer("Main",jobId)
                end
                service:TeleportToPlaceInstance(game.PlaceId,jobId,player)
                return {ok=true}
            end)
            request.done=true
            if request.expired and c.following==request and c.generation==generation then
                c.following=nil
                c.nextFollow=os.clock()+30
            end
        end)
        local deadline=os.clock()+30
        while valid() and not failed and os.clock()<deadline do
            if request.done and (not request.ok or type(request.result)~="table" or request.result.ok~=true) then break end
            task.wait(.25)
        end
        conn:Disconnect()
        if nativeConn then nativeConn:Disconnect() end
        if c.generation~=generation or c.following~=request then return end
        local stillValid=valid()
        request.expired=true
        if request.done then c.following=nil end
        if method=="link" then c.linkTarget=nil else c.target=nil end
        if method=="link" then c.linkFallbackUntil=os.clock()+8 end
        c.nextFollow=os.clock()+3
        if trainers.hopSlowReason(request.failure) then c.nextFollow=os.clock()+30 end
        if not request.done then
            trainers.coopNote("Follow request pending • holding duplicate teleports")
        elseif not request.ok or type(request.result)~="table" or request.result.ok~=true then
            local message=type(request.result)=="table" and request.result.message or request.result
            trainers.coopNote("Follow failed • "..tostring(message):sub(1,120).." • trying alternate route")
            if trainers.hopSlowReason(message) then c.nextFollow=os.clock()+30 end
        elseif not failed and stillValid then
            trainers.coopNote("Follow not completed • retrying with a fresh lookup")
        end
    end)
end
function trainers.coopLeave(reason)
    local c=trainers.coop
    trainers.coopNote(reason)
    if os.clock()<(c.leaveAt or 0) then return end
    c.leaveAt=os.clock()+3
    local remotes=at(game:GetService("ReplicatedStorage"),"Remotes","RaidRemotes")
    local lineup=remotes and remotes:FindFirstChild("Raid_Lineup")
    if lineup and c.refs then pcall(function() lineup:FireServer(c.refs,false) end) end
    c.readySent=nil
    local leave=remotes and remotes:FindFirstChild("Raid_Leave")
    if leave and not inBattle() then pcall(function() leave:FireServer() end) end
end
function trainers.coopReadyState(committed)
    local c=trainers.coop
    if opt.coopRole=="Off" then return "ready" end
    if c.resolving or c.applyRequest then return "wait","Resolving co-op roster" end
    local targets=trainers.coopTargets()
    if not trainers.coopConfigured() or #targets==0 then return "wait","Apply the co-op roster before raiding" end
    if player:GetAttribute("InRaid")==true and trainers.hunt.coopSnapshot then
        local packet=trainers.hunt.coopSnapshot()
        if packet then c.packet,c.packetAt=packet,os.clock() end
    end
    if not trainers.coopGroupPresent(opt.coopRole,targets,Players) then
        local missing="teammate"
        for _,target in ipairs(targets) do
            local ok,present=pcall(function() return Players:GetPlayerByUserId(target.id) end)
            if ok and not present then missing=target.name;break end
        end
        local endsAt=c.packet and tonumber(c.packet.endsAt)
        if endsAt and endsAt-world:GetServerTimeNow()<=3 then
            return "leave",missing.." missing near lobby timeout"
        end
        return "wait","Waiting for teammate @"..missing.." in this server"
    end
    local age=os.clock()-(c.packetAt or -100)
    local now=world:GetServerTimeNow()
    return trainers.coopGroupLobbyDecision(opt.coopRole,player.UserId,targets,c.packet,age,now,committed)
end
function trainers.coopAwaitReady(refs,valid,check)
    if opt.coopRole=="Off" then return true end
    local c=trainers.coop
    local signature=trainers.coopSignature()
    local generation=c.generation
    local deadline=os.clock()+100
    c.awaitingGate=true
    c.refs=refs
    local ok,ready=pcall(function()
        while active and not paused and valid() and check() and not inBattle() and os.clock()<deadline do
            if c.generation~=generation or signature~=trainers.coopSignature() or not trainers.coopConfigured() then break end
            local decision,reason=trainers.coopReadyState(false)
            if decision=="ready" or decision=="started" then return true end
            trainers.coopNote(reason)
            say("Co-op • "..reason)
            if decision=="leave" then break end
            task.wait(.25)
        end
        return false
    end)
    c.awaitingGate=nil
    if ok and ready then return true end
    if active and not inBattle() and not (c.packet and (c.packet.finished==true or c.packet.battling==true)) then
        trainers.coopLeave("Co-op Ready withheld • settings, lineup, roster or lobby changed; retrying")
    end
    return false
end
function trainers.coopMarkReady(refs,check)
    if opt.coopRole=="Off" then return end
    local c=trainers.coop
    c.refs,c.check,c.readySent,c.roundActive=refs,check,true,true
    local names={}
    for _,target in ipairs(trainers.coopTargets()) do table.insert(names,"@"..target.name) end
    trainers.coopNote(opt.coopRole.." Ready • "..table.concat(names,", "))
end
function trainers.coopMonitor()
    local c=trainers.coop
    if c.awaitingGate or not c.refs or not c.check or inBattle() or player:GetAttribute("InRaid")~=true then return end
    if c.packet and (c.packet.finished==true or c.packet.battling==true) then return end
    local decision,reason=trainers.coopReadyState(c.readySent==true)
    if decision=="started" then return end
    local targets=trainers.coopTargets()
    if c.readySent and not trainers.coopGroupPresent(opt.coopRole,targets,Players) then
        decision,reason="leave","Teammate disconnected before raid start"
    end
    local ok,matched=pcall(c.check)
    matched=ok and matched
    local remote=at(game:GetService("ReplicatedStorage"),"Remotes","RaidRemotes","Raid_Lineup")
    if decision=="leave" then trainers.coopLeave(reason)
    elseif decision=="ready" and matched and not c.readySent and remote then
        local sent=pcall(function() remote:FireServer(c.refs,true) end)
        if sent then c.readySent=true else trainers.coopNote("Ready retry failed; waiting for lobby") end
    elseif (decision~="ready" or not matched) and c.readySent and remote then
        pcall(function() remote:FireServer(c.refs,false) end)
        c.readySent=nil
        trainers.coopNote(reason or "Own lineup changed • Ready withdrawn")
    end
end
function trainers.coopPrune(now)
    local c=trainers.coop
    if now<(c.nextRosterCheck or 0) then return end
    c.nextRosterCheck=now+1
    local role=opt.coopRole
    if role=="Off" or c.resolving or c.applyRequest or trainers.importing then c.absent=nil;return end
    local targets=trainers.coopTargets()
    if #targets==0 or (role=="Member" and not Players:GetPlayerByUserId(targets[1].id)) then
        c.absent=nil
        return
    end
    local absent=c.absent or {}
    c.absent=absent
    local kept,removed={},{}
    for i,item in ipairs(targets) do
        if role=="Host" or i>1 then
            local id=item.id
            if Players:GetPlayerByUserId(id) then
                absent[id]=nil
            else
                absent[id]=absent[id] or now
            end
            if absent[id] and now-absent[id]>600 then
                table.insert(removed,"@"..item.name)
            else
                table.insert(kept,item)
            end
        end
    end
    if #removed==0 or paused or travelling or trainers.hopPending or c.following or c.awaitingGate
        or inBattle() or player:GetAttribute("InRaid") or trainers.hunt.busy or trainers.hunt.session or trainers.raidDrop then return end
    opt.coopMembers=kept
    if role=="Host" then
        opt.coopPeerId=kept[1] and kept[1].id or 0
        opt.coopPeerName=kept[1] and kept[1].name or ""
        if #kept==0 then opt.coopRole="Off" end
    end
    trainers.coopReset()
    c.absent=absent
    trainers.hunt.next,trainers.hunt.wantHop=0,nil
    c.candidate=trainers.coopInputText(opt)
    local saved=pcall(saveConfig)
    if c.inputUI then pcall(function() c.inputUI:Set(c.candidate) end) end
    if role~=opt.coopRole and c.roleUI then pcall(function() c.roleUI:Select(opt.coopRole) end) end
    local message="Absent over 10 min • removed "..table.concat(removed,", ")
        ..(opt.coopRole=="Off" and " • Co-op Off" or "")..(saved and "" or " • save failed")
    trainers.coopNote(message)
    notify(message)
end
function trainers.coopBusyNote(targets)
    local c=trainers.coop
    for _,target in ipairs(targets) do
        local ok,reason=pcall(function()
            local peer=Players:GetPlayerByUserId(target.id)
            if not peer then return "not in server" end
            if peer:GetAttribute("InBattle")==true then return "InBattle" end
            -- A teammate can enter the next lobby before Host. Only the
            -- post-round barrier needs to wait for raid cleanup.
            if c.roundActive and peer:GetAttribute("InRaid")==true then return "InRaid" end
        end)
        if not ok or reason then
            trainers.coopNote("Waiting for @"..target.name.." • "..(ok and reason or "status unavailable"))
            c.busyNote=c.message
            return true
        end
    end
    c.busyNote=nil
    trainers.coopNote("Together in server • "..trainers.coopLabel(opt))
    return false
end
function trainers.coopTick()
    local c=trainers.coop
    if opt.coopRole=="Off" then return false end
    trainers.coopBind()
    if not active or paused then return false end
    local meteorPending=trainers.hunt.meteorPending and trainers.hunt.meteorPending()
    if not (opt.huntGiant or opt.huntRaid or opt.huntNicholas or opt.huntKrampus or (opt.huntDabura and (meteorPending or opt.huntHop))) and player:GetAttribute("InRaid")~=true then return false end
    if c.resolving and os.clock()-c.resolving>20 then
        local request=c.applyRequest
        c.generation=c.generation+1
        c.applyRequest,c.resolving=nil,nil
        if request and request.previous then
            opt.coopRole,opt.coopPeerId,opt.coopPeerName=request.previous.coopRole,request.previous.coopPeerId,request.previous.coopPeerName
            opt.coopMembers=table.clone(request.previous.coopMembers or {})
            c.candidate=request.previousText
            if c.inputUI then pcall(function() c.inputUI:Set(request.previousText) end) end
        end
    end
    if c.resolving or c.applyRequest then
        trainers.coopNote("Resolving co-op roster")
        say("Co-op • "..c.message)
        return not inBattle() and player:GetAttribute("InRaid")~=true
    end
    if not trainers.coopConfigured() then
        trainers.coopNote("Apply a Host or Member roster before enabling co-op hunts")
        say("Co-op • "..c.message)
        return not inBattle() and player:GetAttribute("InRaid")~=true
    end
    if inBattle() or player:GetAttribute("InRaid")==true then
        if inBattle() and player:GetAttribute("InRaid")==true then c.roundActive=true end
        trainers.coopMonitor()
        return false
    end
    if travelling or trainers.raidDrop then return false end
    if trainers.hunt.session and trainers.hunt.session.seen then return false end
    local targets=trainers.coopTargets()
    if c.roundActive then
        if opt.coopRole=="Host" then
            if trainers.coopBusyNote(targets) then
                say("Co-op • "..c.message)
                return true
            end
        else
            local host=targets[1] and Players:GetPlayerByUserId(targets[1].id)
            if host and (host:GetAttribute("InBattle")==true or host:GetAttribute("InRaid")==true) then
                trainers.coopNote("Waiting for Host to finish battle, catch and rewards")
                say("Co-op • "..c.message)
                return true
            end
        end
        c.roundActive=nil
    end
    if not trainers.coopGroupPresent(opt.coopRole,targets,Players) then
        local hostPresent=opt.coopRole=="Member" and targets[1] and Players:GetPlayerByUserId(targets[1].id)
        if opt.coopRole=="Member" and not hostPresent then
            if c.pending and os.clock()-c.pending.started>20 then c.pending=nil; c.presence="Friend lookup timed out; retrying" end
            if c.linkPending and os.clock()-c.linkPending.started>20 then c.linkPending=nil; c.linkPresence="Link lookup timed out • using friends";c.nextLink=os.clock()+8 end
            trainers.coopPollLink()
            trainers.coopPollFriend()
            local target,method=trainers.coopFollowChoice(c,os.clock())
            if not c.following then trainers.coopNote(target and "Host found • preparing "..method.." follow" or c.linkPresence or c.presence or "Finding Host • Link + friends") end
            if target and not c.following and os.clock()>=(c.nextFollow or 0) then trainers.coopFollow(target,method) end
        else
            local missing={}
            for _,target in ipairs(targets) do
                local ok,peer=pcall(function() return Players:GetPlayerByUserId(target.id) end)
                if not ok or not peer then table.insert(missing,"@"..target.name) end
            end
            trainers.coopNote(#missing>0 and ("Waiting for "..table.concat(missing,", ").." to join this server") or "Waiting for co-op teammates to join this server")
        end
        say("Co-op • "..c.message)
        return true
    end
    if opt.coopRole=="Host" and trainers.coopBusyNote(targets) then
        say("Co-op • "..c.message)
        return true
    end
    trainers.coopNote("Together in server • "..trainers.coopLabel(opt))
    return false
end
function trainers.hopSlowReason(reason)
    local text=tostring(reason or ""):lower()
    return text:find("429",1,true)~=nil or text:find("flood",1,true)~=nil or text:find("throttl",1,true)~=nil
        or text:find("too many requests",1,true)~=nil or text:find("too many teleport",1,true)~=nil
end
function trainers.hopRetryDelay(failures,reason)
    if trainers.hopSlowReason(reason) then return math.min(120,30*2^math.min(2,math.max(0,failures-1))) end
    return math.min(8,2^math.min(3,math.max(0,failures-1)))
end
function trainers.hopNote(message)
    say(message)
    trainers.hunt.message=message
    if trainers.hunt.recoveryStatus then trainers.hunt.recoveryStatus(message) end
end
function trainers.scheduleHopRetry(auto,reason)
    if not active then return end
    trainers.hopFailures=(trainers.hopFailures or 0)+1
    local delay=trainers.hopRetryDelay(trainers.hopFailures,reason)
    delay=math.max(delay,(trainers.hopRateLimitUntil or 0)-os.clock())
    delay=math.ceil(delay)
    if trainers.hopSlowReason(reason) then trainers.hopRateLimitUntil=os.clock()+delay end
    trainers.hopRetry={auto=auto,at=os.clock()+delay,reason=reason}
    if auto then trainers.hunt.next=os.clock()+delay;trainers.hunt.wantHop=nil end
    trainers.hopNote("Hop • "..tostring(reason).." • retry in "..delay.."s")
    trainers.debug("Travel","retry",tostring(reason).." • retry in "..delay.."s",true)
    notify(tostring(reason):sub(1,180).." • retry in "..delay.."s")
end
function trainers.cancelHop(quiet)
    trainers.hopSerial=(trainers.hopSerial or 0)+1
    trainers.hopRetry=nil
    trainers.hopFailures=0
    if trainers.hopPending and trainers.hopPending.conn then trainers.hopPending.conn:Disconnect() end
    trainers.hopPending=nil
    if trainers.hopFetch and type(task.cancel)=="function" then pcall(task.cancel,trainers.hopFetch) end
    trainers.hopFetch=nil
    if not quiet then notify("Current hop retry cancelled. Disable Auto Hop to stop future hunt requests. A Roblox teleport already processing may still complete.") end
end
function trainers.stopAutoHop()
    opt.huntHop=false
    trainers.cancelHop(true)
    trainers.hunt.wantHop=nil
    trainers.hunt.next=0
    local switch=switches.huntHop
    if switch then
        switch.value=false
        if switch.ui then pcall(function() switch.ui:Set(false) end) end
    end
    local saved=pcall(saveConfig)
    notify(saved and "Auto Hop OFF • pending retries cancelled (F6)" or "Auto Hop OFF • could not save setting")
end
function trainers.fetchHopServers(url,serial)
    local done,ok,data=false,false,nil
    local thread=task.spawn(function()
        ok,data=pcall(function()
            local send=request or http_request
            local failure
            if type(send)=="function" then
                local sent,response=pcall(send,{Url=url,Method="GET"})
                if sent and type(response)=="table" then
                    local status=tonumber(response.StatusCode or response.Status)
                    if status==200 then
                        local decoded,value=pcall(function() return http:JSONDecode(response.Body) end)
                        if decoded and type(value)=="table" and type(value.data)=="table" then return value end
                        failure="request returned invalid server data"
                    elseif status==429 then
                        local retryAfter=30
                        for key,value in pairs(type(response.Headers)=="table" and response.Headers or {}) do
                            if tostring(key):lower()=="retry-after" then retryAfter=math.max(30,tonumber(value) or 30) end
                        end
                        trainers.hopRateLimitUntil=os.clock()+retryAfter
                        error("HTTP 429 • server list rate limited",0)
                    else failure="HTTP "..tostring(status or "unknown") end
                else failure=tostring(response):sub(1,120) end
            end
            local got,value=pcall(function() return http:JSONDecode(game:HttpGet(url)) end)
            if got and type(value)=="table" and type(value.data)=="table" then return value end
            error(failure or (got and "HttpGet returned invalid server data" or tostring(value):sub(1,120)),0)
        end)
        done=true
    end)
    trainers.hopFetch=thread
    local deadline=os.clock()+10
    while not done and active and (trainers.hopSerial or 0)==serial and os.clock()<deadline do task.wait(.1) end
    if trainers.hopFetch==thread then trainers.hopFetch=nil end
    if not done and type(task.cancel)=="function" then pcall(task.cancel,thread) end
    if not active or (trainers.hopSerial or 0)~=serial then return nil,"cancelled" end
    if not done then return nil,"Server list request timed out" end
    if not ok or type(data)~="table" or type(data.data)~="table" then return nil,"Server list unavailable • "..tostring(data):sub(1,140) end
    return data
end
function trainers.collectHopCandidates(servers,current,visited,now,slots,seen,fresh,recent)
    for _,server in ipairs(servers) do
        local id=type(server)=="table" and server.id
        local playing=type(server)=="table" and tonumber(server.playing)
        local capacity=type(server)=="table" and tonumber(server.maxPlayers)
        if type(id)=="string" and id~="" and id~=current and not seen[id] and playing and capacity and capacity-playing>=slots then
            seen[id]=true
            if (tonumber(visited[id]) or 0)<now-1200 then table.insert(fresh,id)
            else table.insert(recent,id) end
        end
    end
end
function trainers.hopTick()
    local pending=trainers.hopPending
    if pending and travelling then return true end
    if pending then
        if pending.origin~=game.JobId then trainers.cancelHop(true);return false end
        if pending.failed or os.clock()>=pending.deadline then
            if pending.conn then pending.conn:Disconnect() end
            trainers.hopPending=nil
            trainers.scheduleHopRetry(pending.auto,pending.failed or "Teleport not confirmed; still in the same server")
        else
            trainers.hopNote("Hop • waiting for Roblox • "..math.max(0,math.ceil(pending.deadline-os.clock())).."s")
            return true
        end
    end
    local retry=trainers.hopRetry
    if not retry then return false end
    if opt.coopRole=="Member" then trainers.hopRetry=nil;return false end
    if retry.auto then
        if not opt.huntHop or paused or not trainers.hunt.signature or trainers.hunt.signature()~=retry.auto then trainers.hopRetry=nil;return false end
        if os.clock()>=retry.at then trainers.hopRetry=nil;trainers.hunt.next=0;trainers.hunt.wantHop=nil end
        return false
    end
    if inBattle() or player:GetAttribute("InRaid") or recovery.running then return false end
    trainers.hopNote("Hop • retry in "..math.max(0,math.ceil(retry.at-os.clock())).."s")
    if not travelling and os.clock()>=retry.at then
        trainers.hopRetry=nil
        if not trainers.hop(false) then retry.at=os.clock()+5;trainers.hopRetry=retry end
    end
    return true
end
function trainers.giftsBeforeHop()
    if not opt.huntPresents then return true end
    local state=trainers.presentState()
    if state.done and not state.busy then return true end
    trainers.hunt.wantHop=nil
    trainers.hunt.next=os.clock()+2
    return false
end
function trainers.hop(auto)
    if auto and not trainers.giftsBeforeHop() then return false end
    if auto and trainers.executionPending and trainers.executionPending() then trainers.hunt.wantHop=nil;trainers.hunt.next=0;return false end
    if trainers.hopPending then return false end
    if os.clock()<(trainers.hopRateLimitUntil or 0) then
        if not trainers.hopRetry then trainers.scheduleHopRetry(auto,"HTTP 429 • server list rate limited") end
        return false
    end
    if trainers.hopRetry and os.clock()<trainers.hopRetry.at then
        if auto then trainers.hunt.next=trainers.hopRetry.at end
        return false
    end
    local targets=trainers.coopTargets()
    if not trainers.coopGroupHopAllowed(opt.coopRole,targets,Players,auto) then
        notify(opt.coopRole=="Member" and "Member follows Host; it never hops independently." or "Wait for every raider to be present and free before hopping.")
        return
    end
    if travelling or inBattle() or player:GetAttribute("InRaid") then notify("Finish travel or battle first."); return end
    local serial=trainers.hopSerial or 0
    trainers.hopRetry=nil
    travelTask(function()
        halt()
        local cursor=nil
        local ids={}
        local recent={}
        local seen={}
        local portalMode=auto and opt.hopMode=="AniPortal Events"
        if portalMode and next(trainers.portalHopRanks(opt)) then
            local remote=at(game:GetService("ReplicatedStorage"),"Remotes","PortalRemotes","Portal_Servers")
            local packets,pending={},0
            local function request(kind)
                pending+=1
                task.spawn(function()
                    local ok,data=pcall(function() return remote and remote:InvokeServer(kind) end)
                    if ok then packets[kind]=data end
                    pending-=1
                end)
            end
            if opt.huntDabura or opt.huntNote or opt.huntStar or opt.huntExecution or opt.huntClown then request("events") end
            if opt.huntNicholas then request("raids") end
            local deadline=os.clock()+8
            while pending>0 and active and (trainers.hopSerial or 0)==serial and os.clock()<deadline do task.wait(.1) end
            if not active or (trainers.hopSerial or 0)~=serial or trainers.hunt.signature()~=auto then return end
            local ok,config=pcall(function() return require(game:GetService("ReplicatedStorage").Data.RaidConfig) end)
            local response=trainers.portalPacket(packets.events,packets.raids,ok and config or nil)
            ids=trainers.portalHopCandidates(response,opt,game.JobId,world:GetServerTimeNow(),opt.huntVisited,os.time(),trainers.coopRequiredSlots(opt)) or {}
            if #ids==0 and not (opt.huntRaid or opt.huntGiant or opt.huntNicholas or opt.huntKrampus) then
                trainers.hunt.next=os.clock()+20
                trainers.hopNote("AniPortal • no eligible event server; retrying in 20s")
                return
            end
            trainers.debug("Travel","portal",#ids>0 and ("AniPortal • "..#ids.." matching event servers") or "AniPortal • continuing Classic search for other enabled bosses")
        end
        for page=1,(#ids>0 and 0 or 5) do
            local url=("https://games.roblox.com/v1/games/%s/servers/Public?sortOrder=Asc&excludeFullGames=true&limit=100"):format(tostring(game.PlaceId))
            if cursor then url=url.."&cursor="..http:UrlEncode(cursor) end
            local data,reason=trainers.fetchHopServers(url,serial)
            if not data then
                if reason~="cancelled" then trainers.scheduleHopRetry(auto,reason) end
                return
            end
            trainers.collectHopCandidates(data.data,game.JobId,opt.huntVisited,os.time(),trainers.coopRequiredSlots(opt),seen,ids,recent)
            cursor=type(data.nextPageCursor)=="string" and data.nextPageCursor or nil
            if #ids>0 or not cursor or cursor=="" then break end
        end
        if #ids==0 and #recent>0 then
            table.sort(recent,function(a,b) return (tonumber(opt.huntVisited[a]) or 0)<(tonumber(opt.huntVisited[b]) or 0) end)
            for i=1,math.min(6,#recent) do table.insert(ids,recent[i]) end
            trainers.debug("Travel","recent","No fresh server; retrying the oldest visited open servers")
        end
        if #ids==0 then trainers.scheduleHopRetry(auto,"No other open server found"); return end
        local service=game:GetService("TeleportService")
        local function valid()
            if not active or (trainers.hopSerial or 0)~=serial then return false end
            if not trainers.coopGroupHopAllowed(opt.coopRole,trainers.coopTargets(),Players,auto) then return false end
            return not auto or (opt.huntHop and not drops.watch() and not (trainers.clownBusy and trainers.clownBusy()) and not trainers.eventFight
                and not (trainers.eventUntil and os.clock()<trainers.eventUntil) and not paused
                and (opt.huntNote or opt.huntStar or opt.huntExecution or opt.huntClown or opt.huntGiant or opt.huntRaid or opt.huntNicholas or opt.huntKrampus or opt.huntDabura)
                and trainers.hunt.signature()==auto and (not opt.huntDabura or trainers.hunt.hopMeteor==trainers.hunt.meteorPending()))
        end
        if not valid() then return end
        for id,t in pairs(opt.huntVisited) do if t<os.time()-1200 then opt.huntVisited[id]=nil end end
        opt.huntVisited[game.JobId]=os.time()
        if not pcall(saveConfig) then notify("Cannot save hunt settings"); if auto then trainers.scheduleHopRetry(auto,"Cannot save hunt settings"); return end end
        if auto or opt.coopRole~="Off" or queue_on_teleport or queue_on_tp then
            if not trainers.queueLoader() then notify("Teleport queue unavailable"); if auto or opt.coopRole~="Off" then trainers.scheduleHopRetry(auto,"Teleport queue unavailable"); return end end
        end
        for attempt=1,math.min(6,#ids) do
            if not valid() or (auto and not trainers.giftsBeforeHop()) then return end
            if not active or inBattle() or player:GetAttribute("InRaid") then return end
            local id=table.remove(ids,portalMode and 1 or math.random(#ids))
            trainers.debug("Travel","pick"..attempt,"Server "..string.sub(id,1,8).." • attempt "..attempt)
            local failed=false
            local processing=false
            local pending={auto=auto,origin=game.JobId,deadline=os.clock()+60}
            local conn=service.TeleportInitFailed:Connect(function(who,result,msg,place,options)
                if who==player and place==game.PlaceId and (not options or options.ServerInstanceId=="" or options.ServerInstanceId==id) then
                    if tostring(result):find("IsTeleporting",1,true) then processing=true
                    else failed=true;pending.failed=tostring(result).." • "..tostring(msg) end
                    trainers.debug("Travel","hop"..attempt,tostring(result).." • "..tostring(msg),true)
                end
            end)
            say("Joining another server • attempt "..attempt)
            pending.conn=conn
            trainers.hopPending=pending
            local ok,err=pcall(function() service:TeleportToPlaceInstance(game.PlaceId,id,player) end)
            if not ok and tostring(err):lower():find("previous teleport",1,true) then processing=true end
            local deadline=os.clock()+.5
            while active and ok and not failed and not processing and os.clock()<deadline do task.wait(.05) end
            if not active or (trainers.hopSerial or 0)~=serial then
                conn:Disconnect()
                if trainers.hopPending==pending then trainers.hopPending=nil end
                return
            end
            if processing or (ok and not failed) then
                trainers.hopNote("Hop • waiting for Roblox teleport confirmation")
                return
            end
            conn:Disconnect()
            if trainers.hopPending==pending then trainers.hopPending=nil end
            opt.huntVisited[id]=os.time()
            if not ok then trainers.debug("Travel","hop"..attempt,tostring(err),true) end
            local reason=pending.failed or tostring(err)
            if trainers.hopSlowReason(reason) then trainers.scheduleHopRetry(auto,reason);return end
            task.wait(.15)
        end
        trainers.scheduleHopRetry(auto,"Could not join another server")
    end)
    return true
end
button(travelPage,"Hop Server","Fast retries: 1–8s after ordinary failures; explicit rejected targets move on after 0.15s. Rate limits and pending Roblox teleports are still respected.",function() trainers.hop(false) end)
button(travelPage,"Cancel Hop Retry","Stop scheduled hop retries. A teleport already processing in Roblox may still complete.",function() trainers.cancelHop() end)
function trainers.bossTravel(giant)
    if paused or opt.fly or inBattle() or player:GetAttribute("InRaid") then notify("Resume, turn off Fly and finish battle first."); return end
    local zone=giant and "Map3(DawnIsland)" or "Map1(SecretLair)"
    local title=giant and "Ancient Giant" or "Dabura"
    local marker=giant and "AncientGiantRaidWalkTo" or "DaburaRaidWalkTo"
    local function allowed()
        return active and not paused and not inBattle() and not player:GetAttribute("InRaid")
    end
    travelTask(function()
        halt()
        if trainers.on then trainers.stop() end
        opt.farm,opt.sideQuest,opt.collect,opt.eventAuto=false,false,false,false
        local route=mapPath(zone)
        if not route then notify("No route to "..title.." from here."); return end
        if #route>0 and not followMaps(route,zone,title.." area",false,allowed) then return end
        local deadline=os.clock()+20
        repeat
            if not allowed() then return end
            local m=currentMap()
            local r,h=rig()
            if m and m.Name==zone and r and h and h.WalkSpeed>0 and not r.Anchored and not player:GetAttribute("InCutscene") then
                local spot=m:FindFirstChild(marker,true)
                if spot and spot:IsA("PVInstance") and not spot:FindFirstAncestor("BattleScenes") then
                    local pos=spot:GetPivot().Position+Vector3.new(0,3,0)
                    player.Character:PivotTo(CFrame.new(pos))
                    task.wait(1)
                    local after=rig()
                    if after and currentMap()==m and (after.Position-pos).Magnitude<12 then
                        notify("At "..title.." raid entrance."); return
                    end
                    notify(title.." position not confirmed."); return
                end
            end
            say("Waiting for "..title.." raid marker")
            task.wait(.5)
        until os.clock()>deadline
        notify(giant and "Ancient Giant marker not loaded." or "Dabura marker missing. Check Meteor Crash.")
    end)
end
button(travelPage,"Teleport to Ancient Giant","Dawn Island • Stops farming, quests and collection.",function() trainers.bossTravel(true) end)
button(travelPage,"Teleport to Dabura","Meteor Crash • Secret Lair via Sukuna Cave. Stops farming, quests and collection.",function() trainers.bossTravel(false) end)

function recovery.nurseRefused(bubble)
    local text=bubble and bubble:FindFirstChild("DialogueText",true)
    if not visible(bubble) or not text or not text:IsA("TextLabel") or not text.Text:find("I couldn't heal your Animon just now",1,true) then return false end
    recovery.nurseClosing=true
    local close=at(game:GetService("ReplicatedStorage"),"Dialogue_ForceClose")
    if close and close:IsA("BindableEvent") then close:Fire() end
    trainers.debug("Heal","refused","Nurse refused healing; repositioning before retry",true)
    return true
end
function recovery.settleNurse(allowed,seconds)
    local deadline=os.clock()+(seconds or 20)
    local nextInput=0
    repeat
        if not allowed() then return false end
        local r,h=rig()
        local nurse=at(world,"SharedRooms","Room(AniCenter)","Nurse","HumanoidRootPart")
        if not r or not h or not nurse or player:GetAttribute("InIndoorArea")~=true or (r.Position-nurse.Position).Magnitude>=160 then return false end
        local bubble=at(pg,"World","DialogueBubble","Bubble")
        local showing=visible(bubble)
        local confirm=at(mainUI("ConfirmBox_Ui"),"Box")
        if visible(confirm) then
            if os.clock()>=nextInput then recovery.nurseStep(bubble);nextInput=os.clock()+1 end
            task.wait(.15)
            continue
        end
        if not showing and h.WalkSpeed>0 and not r.Anchored and not player:GetAttribute("InCutscene") then recovery.nurseClosing=nil;return true end
        if (showing or recovery.nurseClosing or player:GetAttribute("DialogueOpen")==true) and not player:GetAttribute("InDoorTransition") and os.clock()>=nextInput then
            nextInput=os.clock()+1
            if showing then
                if not recovery.nurseRefused(bubble) then recovery.nurseStep(bubble) end
            else
                local close=at(game:GetService("ReplicatedStorage"),"Dialogue_ForceClose")
                if close and close:IsA("BindableEvent") then close:Fire() end
            end
        end
        task.wait(.15)
    until os.clock()>=deadline
    return false
end
function recovery.nurseFallback()
    local r,h=rig()
    local nurse=at(world,"SharedRooms","Room(AniCenter)","Nurse","HumanoidRootPart")
    if not recovery.running or not r or not h or not nurse or paused or inBattle()
        or player:GetAttribute("InRaid") or player:GetAttribute("InIndoorArea")~=true
        or player:GetAttribute("InCutscene") or r.Anchored or h.WalkSpeed<=0
        or (r.Position-nurse.Position).Magnitude>6
        or visible(at(pg,"World","DialogueBubble","Bubble"))
        or visible(at(mainUI("ConfirmBox_Ui"),"Box")) then return false end
    local now=os.clock()
    local previous=recovery.nurseRequest
    if previous and (not previous.done or now-previous.started<8) then return false end
    local remotes=at(game:GetService("ReplicatedStorage"),"Remotes","AniCenterRemotes")
    local request=at(remotes,"AniCenter_HealRequest")
    local plain=at(remotes,"AniCenter_Heal")
    if not (request and request:IsA("RemoteFunction")) and not (plain and plain:IsA("RemoteEvent")) then return false end
    local pending={started=now}
    recovery.nurseRequest=pending
    trainers.debug("Heal","native-request","Nurse click did not open dialogue; requesting native heal")
    task.spawn(function()
        local ok,result,reason=pcall(function()
            if request and request:IsA("RemoteFunction") then return request:InvokeServer() end
            plain:FireServer()
        end)
        pending.done=true
        pending.accepted=ok and result==true
        trainers.debug("Heal","native-reply",not ok and ("Native heal error: "..tostring(result))
            or result==false and ("Native heal refused: "..tostring(reason))
            or result==true and "Native heal accepted; verifying party HP/PP"
            or "Native heal sent; awaiting party HP/PP",not ok or result==false)
    end)
    return true
end

function recovery.directNurse(allowed,huntCheck)
    local room=at(world,"SharedRooms","Room(AniCenter)")
    local nurse=at(room,"Nurse","HumanoidRootPart")
    local detector=at(room,"Nurse","ClickDetector")
    if not nurse or not detector then return false end
    for attempt=1,3 do
        if not allowed() then return false end
        local distanceLimit=math.min(4.5,detector.MaxActivationDistance-1)
        if distanceLimit<2 then return false end
        local pos=nurse.Position+nurse.CFrame.LookVector*math.min(3,distanceLimit-1)
        player.Character:PivotTo(CFrame.lookAt(pos,nurse.Position))
        task.wait(.6)
        if not allowed() then return false end
        local r,h=rig()
        if not r or not h then return false end
        local sent=false
        if (r.Position-nurse.Position).Magnitude<=distanceLimit then sent=pcall(fireclickdetector,detector) end
        trainers.debug("Heal","direct-nurse"..attempt,"Direct nurse visit "..attempt.."/3",not sent)
        local openedAt=os.clock()
        local deadline=openedAt+50
        local nextClick,nextCheck=0,0
        local fullAt
        repeat
            if not allowed() then return false end
            local now=os.clock()
            local bubble=at(pg,"World","DialogueBubble","Bubble")
            if recovery.nurseRefused(bubble) then break end
            if now>=nextCheck then
                nextCheck=now+1
                if recovery.confirmed(huntCheck) then fullAt=fullAt or now else fullAt=nil end
            end
            if not visible(bubble) and not fullAt and now-openedAt>=3 then recovery.nurseFallback() end
            if now>=nextClick then recovery.nurseStep(bubble,sent); nextClick=now+1.25 end
            if fullAt and now-fullAt>=1 and not visible(bubble) and h.WalkSpeed>0 and not r.Anchored and not player:GetAttribute("InCutscene") then return true end
            if not visible(bubble) and not fullAt and (r.Position-nurse.Position).Magnitude>30 then break end
            task.wait(.1)
        until os.clock()>deadline
    end
    return false
end
function recovery.perform(huntValid,huntCheck)
    local origin=currentMap()
    local root=rig()
    local home=huntValid and recovery.visit and recovery.visit.home or (not huntValid and recovery.home)
    local label=recovery.manual and "Instant Heal" or huntValid and "Raid Heal" or "Auto Heal"
    local function phase(text)
        recovery.phase=label.." • "..text
        say(recovery.phase)
        if trainers.hunt.recoveryStatus then trainers.hunt.recoveryStatus(recovery.phase) end
    end
    local function allowed()
        return active and not paused and ((huntValid and huntValid()) or (not huntValid and recovery.enabled())) and not inBattle() and not player:GetAttribute("InRaid")
    end
    local function waitFor(check,seconds,interval)
        local deadline=os.clock()+seconds
        repeat
            if not allowed() then return false end
            if check() then return true end
            task.wait(interval or .2)
        until os.clock()>deadline
        return false
    end
    if not origin or not root or not allowed() then return end
    local alreadyFull=recovery.confirmed(huntCheck)
    if recovery.manual and home and home.indoor and alreadyFull then return true end
    if alreadyFull and not trainers.currentRoomName() then
        trainers.debug("Heal","full","Party already recovered")
        if home and home.cf and (root.Position-home.cf.Position).Magnitude>15 then
            if not allowed() then return false end
            phase("restoring saved return point")
            player.Character:PivotTo(home.cf)
            if not waitFor(function() local r=rig(); return r and (r.Position-home.cf.Position).Magnitude<15 end,8) then return false end
        end
        if not huntCheck then recovery.pending=false; recovery.checkAt=nil; recovery.last=os.clock() end
        return true
    end
    halt()
    local function roomParts()
        local room=at(world,"SharedRooms","Room(AniCenter)")
        local exit=room and room:FindFirstChild("ExitTrigger",true)
        if not exit or not exit:IsA("BasePart") then exit=at(room,"AniDoor") end
        return at(room,"Nurse","HumanoidRootPart"),at(room,"Nurse","ClickDetector"),exit
    end
    local function inside()
        local r=rig()
        local nurse=roomParts()
        local name=trainers.currentRoomName()
        return (not name or name=="Room(AniCenter)") and player:GetAttribute("InIndoorArea")==true and r and nurse and (r.Position-nurse.Position).Magnitude<160
    end
    local function outsideRoom()
        return not trainers.currentRoomName() and not inside()
    end
    if not inside() and trainers.currentRoomName() then
        trainers.debug("Heal","other-room","Exit the current room before healing",true)
        return false,"Exit the current room before healing"
    end
    -- Caves have no streamed outdoor AniCenter. Keep the original shared-nurse
    -- visit there; requiring a door in an unloaded map can never succeed.
    if not inside() and not healDoor(origin) then
        phase("direct nurse recovery")
        if not recovery.directNurse(allowed,huntCheck) then return false,"Direct nurse heal not yet confirmed" end
        trainers.debug("Heal","ok","Full party HP and PP confirmed (direct nurse)")
        if home and home.cf then
            if not allowed() then return false end
            phase("returning directly")
            player.Character:PivotTo(home.cf)
            if not waitFor(function() local r=rig(); return r and (r.Position-home.cf.Position).Magnitude<15 end,8) then return false end
        end
        if not huntValid then
            recovery.checkAt,recovery.home=nil,nil
            recovery.pending,recovery.locked=false,false
            recovery.last=os.clock()
        end
        return true
    end
    local function walkTo(pos,arrived,seconds)
        local r,h=rig()
        if not r or not h or not inside() or not allowed() then return false end
        local path=Paths:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4})
        local ok=pcall(function() path:ComputeAsync(r.Position,pos) end)
        local points=ok and path.Status==Enum.PathStatus.Success and path:GetWaypoints() or {{Position=pos}}
        path:Destroy()
        if #points>64 then return false end
        local deadline=os.clock()+seconds
        for index,point in ipairs(points) do
            if not allowed() or not inside() then return false end
            if point.Action==Enum.PathWaypointAction.Jump then h.Jump=true end
            local nextMove=0
            local reached=waitFor(function()
                local current,hum=rig()
                if arrived and arrived() then return true end
                if not current or not hum or current~=r or not inside() then return false end
                if (not arrived or index<#points) and flat(current.Position,point.Position)<2 and math.abs(current.Position.Y-point.Position.Y)<6 then return true end
                if hum.WalkSpeed>0 and not current.Anchored and not player:GetAttribute("InCutscene") and os.clock()>=nextMove then
                    if hum.WalkSpeed>16 then hum.WalkSpeed=16 end
                    nextMove=os.clock()+.75
                    hum:MoveTo(point.Position)
                end
                return false
            end,math.max(0,math.min(8,deadline-os.clock())),.05)
            if not reached or os.clock()>deadline then h:MoveTo(r.Position); return false end
            if arrived and arrived() then h:MoveTo(r.Position); return true end
        end
        h:MoveTo(r.Position)
        return not arrived or arrived()
    end
    if not inside() then
        phase("finding entrance")
        local m=currentMap()
        local entrance=m and healDoor(m)
        local entryCF=entrance and entrance.CFrame
        if not entryCF then return false,"Loaded heal map has no AniCenter entrance" end
        phase("entering AniCenter")
        trainers.debug("Heal","entrance","Teleporting to AniCenter entrance")
        for attempt=1,3 do
            if not allowed() then return false end
            if inside() then break end
            player.Character:PivotTo(entryCF*CFrame.new(0,1,attempt==1 and 0 or 5))
            local r,h=rig()
            if r then r.AssemblyLinearVelocity=Vector3.zero end
            if h and attempt>1 then h:MoveTo(entryCF.Position) end
            if waitFor(inside,12) then break end
        end
        if not inside() then trainers.debug("Heal","enter-failed","AniCenter entry not confirmed; nurse untouched",true); return false end
    end
    phase("waiting for indoor movement")
    if not recovery.settleNurse(allowed,20) then return false,"Nurse dialogue or indoor transition still pending" end
    local nurse,detector,door=roomParts()
    local healed=alreadyFull
    for attempt=1,alreadyFull and 0 or 3 do
        if not allowed() then return end
        phase("walking to nurse")
        -- ClickDetector range permits dialogue farther away than server healing.
        local distanceLimit=math.min(4.5,detector.MaxActivationDistance-1)
        if distanceLimit<2 then return false end
        local pos=nurse.Position+nurse.CFrame.LookVector*math.min(2,distanceLimit-1)
        local r,h=rig()
        if not r or not h then return end
        if not recovery.settleNurse(allowed,12) then return false,"Nurse dialogue still pending before walking" end
        if not walkTo(pos,function() local current=rig(); return current and (current.Position-nurse.Position).Magnitude<=distanceLimit end,30) then
            trainers.debug("Heal","walk-failed","Nurse walking path blocked; staying inside",true)
            return false
        end
        task.wait(.6)
        if not allowed() then return end
        phase("nurse "..attempt.."/3")
        local distance=(r.Position-nurse.Position).Magnitude
        local ok,result=false,"out of range"
        if inside() and distance<=distanceLimit then ok,result=pcall(fireclickdetector,detector) end
        local sent=ok and result~=false
        trainers.debug("Heal","nurse"..attempt,string.format("Nurse %d/3 • %.1f studs • ",attempt,distance)..(sent and "waiting for dialogue" or tostring(result)),not sent)
        local started=false
        local quiet=os.clock()
        local nextClick=quiet+1
        local nextCheck=quiet+1
        local confirmedAt
        local refused=false
        waitFor(function()
            local bubble=at(pg,"World","DialogueBubble","Bubble")
            local now=os.clock()
            if recovery.nurseRefused(bubble) then refused=true; return true end
            if not inside() then return true end
            if now>=nextCheck then
                nextCheck=now+1
                if recovery.confirmed(huntCheck) then confirmedAt=confirmedAt or now else confirmedAt=nil end
            end
            if confirmedAt and now-confirmedAt>=1 and not visible(bubble) and h.WalkSpeed>0 and not r.Anchored and not player:GetAttribute("InCutscene") then return true end
            if visible(bubble) then
                started=true
                if now>=nextClick then
                    recovery.nurseStep(bubble)
                    nextClick=now+1.25
                end
                quiet=now
            elseif h.WalkSpeed<=0 or r.Anchored or player:GetAttribute("InCutscene") then
                quiet=now
            elseif not started then
                if now-quiet>=3 then recovery.nurseFallback() end
                if now-quiet>10 then return true end
            end
            return false
        end,sent and 55 or 1)
        if not allowed() then return end
        if refused then
            if not recovery.settleNurse(allowed,12) then return false,"Nurse refusal still closing; retrying inside" end
        end
        if inside() and confirmedAt and os.clock()-confirmedAt>=1 and recovery.confirmed(huntCheck) and not visible(at(pg,"World","DialogueBubble","Bubble"))
            and h.WalkSpeed>0 and not r.Anchored and not player:GetAttribute("InCutscene") then trainers.debug("Heal","ok","Full party HP and PP confirmed"); healed=true; break end
        trainers.debug("Heal","retry"..attempt,started and "Party recovery not confirmed" or "No nurse dialogue",true)
        task.wait(3)
    end
    if not healed then
        return false,"Full HP/PP not confirmed; retrying nurse inside"
    end
    if not allowed() then return end
    if recovery.manual and home and home.indoor then
        phase("returning to starting point")
        return walkTo(home.cf.Position,function()
            local r=rig()
            return r and (r.Position-home.cf.Position).Magnitude<3
        end,20)
    end
    if inside() then
        if not door then return false,"AniCenter exit trigger missing" end
        phase("leaving AniCenter")
        if not walkTo(door.Position,outsideRoom,30) then
            if not outsideRoom() then
                if not allowed() or not inside() or not recovery.confirmed(huntCheck) then return false end
                local r,h=rig()
                if not r or not h or r.Anchored or h.WalkSpeed<=0 or player:GetAttribute("InCutscene") then return false end
                trainers.debug("Heal","exit-fallback","Exit walking path blocked; approaching native exit trigger",true)
                player.Character:PivotTo(door.CFrame+Vector3.new(0,2,0))
                h:MoveTo(door.Position)
            end
        end
        if not waitFor(outsideRoom,20) then return false end
        if not waitFor(function() local r,h=rig(); return r and h and h.WalkSpeed>0 and not r.Anchored and not player:GetAttribute("InCutscene") end,15) then return false end
    end
    if not home then
        trainers.debug("Heal","no-return","Heal complete • visit began inside, no outside return point")
        if huntValid then return recovery.confirmed(huntCheck) end
        recovery.checkAt=nil
        recovery.pending,recovery.locked=false,false
        recovery.last=os.clock()
        return true
    end
    phase("returning directly")
    trainers.debug("Heal","back","Returning to "..home.zone)
    if not home.cf or not allowed() then return false end
    player.Character:PivotTo(home.cf)
    if not waitFor(function() local r=rig(); return r and (r.Position-home.cf.Position).Magnitude<15 and not trainers.currentRoomName() end,8) then return false,"Direct return position not confirmed" end
    if huntValid then return recovery.confirmed(huntCheck) end
    recovery.checkAt=nil
    recovery.home=nil
    trainers.nextAt=os.clock()+2
    recovery.pending,recovery.locked=false,false
    recovery.last=os.clock()
    return true
end
function recovery.run(huntValid,huntCheck)
    if recovery.running or inBattle() or player:GetAttribute("InRaid")==true then return false end
    local owner=huntValid and "raid" or "farm"
    if not recovery.visit or recovery.visit.owner~=owner then
        local home=not trainers.currentRoomName() and {cf=player.Character:GetPivot(),zone=player:GetAttribute("CurrentMap")} or nil
        recovery.visit={owner=owner,home=home}
    end
    recovery.running=true
    recovery.phase=(huntValid and "Raid Heal" or "Auto Heal").." • starting"
    local ok,result,reason=pcall(recovery.perform,huntValid,huntCheck)
    recovery.running=nil
    if ok and result==true then
        recovery.failed,recovery.retry,recovery.visit=nil,nil,nil
    elseif active and not paused then
        recovery.failed=nil
        recovery.retry={owner=owner,valid=huntValid,check=huntCheck,at=os.clock()+5}
        trainers.debug("Heal","retry",tostring(reason or (ok and recovery.phase or result)).." • retry in 5s",true)
    end
    return result==true
end
function recovery.instant()
    if travelling or recovery.running or recovery.manual or recovery.retry or recovery.locked
        or trainers.hopPending or trainers.hunt.busy or trainers.hunt.session or trainers.raidDrop
        or inBattle() or player:GetAttribute("InRaid") then
        notify("Instant Heal • finish the current battle, trip or heal first")
        return
    end
    local root,h=rig()
    local character=player.Character
    local zone=player:GetAttribute("CurrentMap")
    local room=trainers.currentRoomName()
    if not root or not h or h.Health<=0 or root.Anchored or not zone or not currentMap()
        or player:GetAttribute("InCutscene") or player:GetAttribute("DialogueOpen")
        or character:GetAttribute("Surfing") or opt.fly or (room and room~="Room(AniCenter)") then
        notify("Instant Heal • stand on land outside or in an AniCenter first")
        return
    end
    local home=not room and {cf=character:GetPivot(),zone=zone} or recovery.manualHome
    if home and (home.zone~=zone or home.character and home.character~=character) then home=nil end
    home=home or {cf=character:GetPivot(),zone=zone,indoor=true}
    home.character=character
    recovery.manualHome=home
    local wasPaused=paused
    local function valid()
        return active and not paused and player.Character==character and h.Health>0
            and player:GetAttribute("CurrentMap")==zone and not inBattle() and not player:GetAttribute("InRaid")
    end
    recovery.manual=true
    recovery.checkRequest,recovery.checking=nil,nil
    travelTask(function()
        if wasPaused then paused=false end
        local previous=recovery.visit
        recovery.visit={owner="manual",home=home}
        recovery.running=true
        local ok,done,reason=pcall(recovery.perform,valid)
        recovery.running,recovery.manual,recovery.visit=nil,nil,previous
        if wasPaused then paused=true end
        if not active then return end
        if ok and done==true then
            recovery.manualHome,recovery.pending,recovery.home,recovery.failed=nil,false,nil,nil
            recovery.checkAt,recovery.checkFailed=nil,nil
            notify("Instant Heal • party HP and PP full")
        else
            notify("Instant Heal • "..tostring(ok and (reason or "interrupted • retry when ready") or done))
        end
    end)
end
function drops.watch()
    local now=os.clock()
    local raw=tostring(world:GetAttribute("ActiveEvent") or "")
    local id=raw:lower():gsub("%W","")
    if raw~=drops.lastEvent then
        drops.lastEvent=raw
        drops.done={}
    end
    local note=id=="deathnote" or world:FindFirstChild("DeathNoteEventFX")
    local star=id=="starstudent" or id=="cometshower" or id=="cometstar" or world:FindFirstChild("StarEventFX")
    if opt.huntNote and note and now>=(drops.done.Note or 0) then return "Note","Death Note",healMaps.Shibuya,"Shibuya" end
    if opt.huntStar and star and now>=(drops.done.Star or 0) then return "Star","Comet",healMaps["Route 1"],"Route 1" end
end
function drops.runPriority()
    local now=os.clock()
    local id,title,dest,zone=drops.watch()
    if trainers.eventUntil and not inBattle() and now>trainers.eventUntil then trainers.eventUntil=nil end
    local raid=trainers.hunt.session or trainers.raidDrop or player:GetAttribute("InRaid")
    if drops.lastInput and now>(trainers.eventUntil or 0) then drops.lastInput=nil end
    if drops.lastInput and not drops.lastInput:IsDescendantOf(world) then
        drops.lastInput=nil
    end
    if inBattle() then
        if not raid and trainers.eventUntil and now<trainers.eventUntil and not trainers.eventFight then
            trainers.eventFight=true
            trainers.eventUntil=nil
        end
        return false
    end
    if trainers.eventFight then
        trainers.eventFight=nil
        trainers.eventUntil=now+5
    end
    if raid or paused then return false end
    if drops.priority~=title then
        drops.priority=title
        drops.pending=nil
        drops.best=nil
        drops.nextScan=0
        drops.emptyAt=nil
        drops.attempts={}
        trainers.hunt.wantHop=nil
        trainers.hunt.next=0
    end
    if travelling or trainers.hunt.busy or opt.fly then return false end
    if trainers.eventUntil and now<trainers.eventUntil then
        if visible(at(pg,"World","DialogueBubble","Bubble")) then
            trainers.continueText(at(pg,"World","DialogueBubble","Bubble"))
            return true
        end
        if advance(at(pg,"BattleNotify")) or advance(at(pg,"Battle","LevelUp_Ui")) then return true end
        if not id then return false end
    end
    if not id then return false end
    if visible(at(pg,"World","DialogueBubble","Bubble")) then trainers.continueText(at(pg,"World","DialogueBubble","Bubble")); return true end
    local m=currentMap()
    local root,h=rig()
    if not m or not root or not h or player:GetAttribute("InCutscene") then return true end
    if m.Name~=dest then
        local path=mapPath(dest)
        if not path then drops.done[id]=now+15; say("No route to "..zone); return true end
        travelTask(function()
            local function valid() return active and not paused and not inBattle() and drops.watch()==id end
            if not followMaps(path,dest,zone,false,valid) and valid() then drops.done[id]=os.clock()+15 end
        end)
        return true
    end
    drops.scan(root)
    local d=drops.pending or drops.best
    if d and (drops.attempts[d.part] or 0)<3 then
        local before=drops.retry[d.part]
        drops.step(root,h)
        if drops.retry[d.part]~=before then drops.attempts[d.part]=(drops.attempts[d.part] or 0)+1 end
    elseif d then
        drops.retry[d.part]=now+60
        drops.best=nil
        drops.pending=nil
    end
    drops.emptyAt=drops.emptyAt or now
    if now-drops.emptyAt>14 and not drops.pending and not drops.held then
        drops.done[id]=now+60
        trainers.debug("Events",id,title.." - no more reachable pickups; recheck in 60s")
    end
    return true
end
trainers.execution={}
function trainers.executionOpen()
    return trainers.executionAvailable(opt,{activeEvent=world:GetAttribute("ActiveEvent"),
        open=world:GetAttribute("EventOpen_KingExecution"),endsAt=world:GetAttribute("ActiveEventEndsAt"),
        unlocked=player:GetAttribute("FoundDaniel")},world:GetServerTimeNow())
end
function trainers.executionRelease()
    local e=trainers.execution
    if e.ownsBattle then
        trainers.eventFight=nil
        trainers.eventUntil=nil
        e.ownsBattle=nil
    end
end
function trainers.executionPending()
    local e=trainers.execution
    local visit=game.JobId.."|"..tostring(world:GetAttribute("ActiveEventEndsAt"))
    return trainers.executionOpen() and not (e.visit==visit and e.done)
end
do
    local state=at(game:GetService("ReplicatedStorage"),"Remotes","KingExecutionRemotes","King_State")
    if state then connect(state.OnClientEvent,function(packet)
        if type(packet)=="table" then
            trainers.execution.packet=packet
            trainers.execution.packetVisit=game.JobId.."|"..tostring(world:GetAttribute("ActiveEventEndsAt"))
        end
    end) end
end
function trainers.executionStep()
    local e=trainers.execution
    if not opt.huntExecution then trainers.executionRelease();return false end
    if not active or paused or travelling or player:GetAttribute("InRaid") or trainers.hunt.session or trainers.raidDrop then return false end
    if inBattle() then
        if (e.ownsBattle or e.inputAt and os.clock()-e.inputAt<90) and player:GetAttribute("CurrentMap")=="Map4(MarineOutpost)" then
            e.ownsBattle=true
            trainers.eventFight=true
            trainers.eventUntil=os.clock()+15
            e.seenBattle=true
        end
        return false
    end
    if not trainers.executionOpen() then trainers.executionRelease();return false end
    if drops.watch() then trainers.executionRelease();return false end
    if opt.huntDabura and trainers.hunt.meteorPending and trainers.hunt.meteorPending() then trainers.executionRelease();return false end
    local visit=game.JobId.."|"..tostring(world:GetAttribute("ActiveEventEndsAt"))
    if e.visit~=visit then
        e.visit,e.attempts,e.seenBattle,e.done,e.inputAt=visit,0,false,false,nil
        e.nextAt,e.arrivedAt,e.sceneSent,e.lastTarget=0,nil,nil,nil
        if e.packetVisit~=visit then e.packet=nil end
    end
    if e.done then return false end
    if trainers.executionFinished(e.packet,player.UserId) then e.done=true;trainers.executionRelease();return false end
    if os.clock()<(e.nextAt or 0) then return true end
    local map=currentMap()
    local root,h=rig()
    if not map or not root or not h or root.Anchored or h.Health<=0 or player:GetAttribute("InCutscene") then return true end
    if map.Name~="Map4(MarineOutpost)" then
        e.arrivedAt=nil
        local route=mapPath("Map4(MarineOutpost)")
        if not route then say("Execution • no route to Marine Outpost");e.nextAt=os.clock()+8;return false end
        e.nextAt=os.clock()+5
        travelTask(function() followMaps(route,"Map4(MarineOutpost)","The Execution",false,function() return active and not paused and trainers.executionOpen() and not inBattle() end) end)
        return true
    end
    e.arrivedAt=e.arrivedAt or os.clock()
    if e.inputAt and os.clock()-e.inputAt<30 then
        local box=at(mainUI("ConfirmBox_Ui"),"Box")
        local question=at(box,"QuestionPanel","Question")
        if visible(question) and question.Text:upper():match("^%s*BATTLE%s*%?%s*$") then click(at(box,"YesButton"));return true end
        if trainers.advanceBattle() then return true end
    end
    local stage=map:FindFirstChild("KingExecutionStage",true) or world:FindFirstChild("KingExecutionStage")
    local clickBox=stage and stage:FindFirstChild("ClickBox",true)
    local detector=clickBox and clickBox:FindFirstChildWhichIsA("ClickDetector",true)
    local guardBox=stage and stage:FindFirstChild("GuardBox",true)
    local sceneBox=stage and stage:FindFirstChild("SceneBox",true)
    local target=detector and detector.MaxActivationDistance>0 and clickBox
        or not e.sceneSent and sceneBox or guardBox
    if not target or not target:IsA("BasePart") then
        if os.clock()-e.arrivedAt>30 then
            e.done=true;trainers.executionRelease()
            trainers.debug("Execution","stage","Execution stage unavailable or already claimed; released hunt",true)
            return false
        end
        say("Execution • waiting for native event stage")
        return true
    end
    if e.lastTarget~=target then e.lastTarget,e.attempts=target,0 end
    if e.attempts>=3 then
        e.done=true;trainers.executionRelease()
        trainers.debug("Execution","input","Native event did not advance after 3 attempts; check prerequisites",true)
        return false
    end
    e.attempts=e.attempts+1;e.inputAt=os.clock();e.nextAt=os.clock()+8
    if target==sceneBox then e.sceneSent=true end
    trainers.eventUntil=os.clock()+30
    trainers.eventLoot=trainers.eventLoot or {boss="The Execution"}
    root.CFrame=target.CFrame+Vector3.new(0,1,0)
    root.AssemblyLinearVelocity=Vector3.zero
    h:MoveTo(target.Position)
    if target==clickBox then
        local ok,err=pcall(fireclickdetector,detector)
        if not ok then trainers.debug("Execution","click",tostring(err),true) end
    end
    say(target==clickBox and "Execution • challenging King of the Pirates" or "Execution • entering guard encounter")
    return true
end

function trainers.clownPhase(packet,statueGone,clickDistance)
    if type(packet)~="table" or type(packet.active)~="boolean" then return "wait" end
    if not packet.active then return "inactive" end
    if packet.statueDone==true then return "done" end
    if packet.statueDone~=false then return "wait" end
    if statueGone or type(clickDistance)~="number" or clickDistance<=0 then return "blocked" end
    return "ready"
end
function trainers.clownPromptAllowed(line)
    return type(line)=="string" and line:upper():match("^%s*BATTLE%s*%?%s*$")~=nil
end
function trainers.clownOpen()
    local ending=tonumber(world:GetAttribute("ActiveEventEndsAt"))
    return opt.huntClown and world:GetAttribute("EventOpen_ClownPirates")==true
        and (not ending or world:GetServerTimeNow()<ending)
end
trainers.clown={serial=0}
function trainers.clownBusy()
    local visit=game.JobId.."|"..tostring(world:GetAttribute("ActiveEventEndsAt"))
    return trainers.clownOpen() and (not trainers.clown.done or trainers.clown.visit~=visit)
end
function trainers.clownStep()
    local c=trainers.clown
    if not opt.huntClown or not active or paused then return false end
    if player:GetAttribute("InRaid") or trainers.hunt.session or trainers.raidDrop then return false end
    if inBattle() then
        if player:GetAttribute("CurrentMap")=="Map3(BigTop)" then c.nextSync=0 end
        return false
    end
    if not trainers.clownOpen() then return false end
    local now=os.clock()
    local visit=game.JobId.."|"..tostring(world:GetAttribute("ActiveEventEndsAt"))
    if c.visit~=visit then
        c.serial=c.serial+1
        c.visit,c.done,c.packet,c.pending,c.attempts,c.blocked=visit,false,nil,nil,0,false
        c.inputAt,c.statue=nil,nil
        c.nextAt,c.nextSync=0,0
    end
    if c.done then return false end
    if travelling then return true end
    if opt.fly then say("Clown Pirate • turn off Fly"); return true end
    local root,h=rig()
    local map=currentMap()
    if not root or not h or not map or player:GetAttribute("InCutscene") then return true end
    if map.Name=="Map3(BigTop)" and trainers.advanceBattle and trainers.advanceBattle() then return true end
    if map.Name=="Map3(BigTop)" and c.inputAt and now-c.inputAt<30 and c.statue and c.statue.Parent
        and (root.Position-c.statue:GetPivot().Position).Magnitude<30 then
        local box=at(mainUI("ConfirmBox_Ui"),"Box")
        if visible(box) then
            local question=at(box,"QuestionPanel","Question") or at(box,"Question")
            if question and trainers.clownPromptAllowed(question.Text) then
                click(at(box,"YesButton"),function()
                    return active and not paused and trainers.clownOpen() and not inBattle()
                        and visible(question) and trainers.clownPromptAllowed(question.Text)
                end)
            else say("Clown Pirate • manual confirmation required") end
            return true
        end
        local bubble=at(pg,"World","DialogueBubble","Bubble")
        if visible(bubble) then trainers.continueText(bubble);return true end
    end
    if now<(c.nextAt or 0) then return true end
    if map.Name~="Map3(BigTop)" then
        local route=mapPath("Map3(BigTop)")
        if not route then say("Clown Pirate • no route to Big Top"); c.nextAt=now+5; return true end
        if trainers.npcSaveHome then trainers.npcSaveHome() end
        c.nextAt=now+6
        travelTask(function()
            followMaps(route,"Map3(BigTop)","Clown Pirate",false,function()
                return active and not paused and trainers.clownOpen() and not inBattle()
            end)
        end)
        return true
    end
    if c.pending and now-c.pending>12 then
        c.serial=c.serial+1;c.pending=nil;c.packet=nil;c.nextSync=now+5
    end
    if not c.pending and now>=(c.nextSync or 0) then
        c.serial=c.serial+1
        local serial=c.serial
        c.pending,c.nextSync=now,now+4
        task.spawn(function()
            local ok,packet=pcall(function()
                local rem=at(game:GetService("ReplicatedStorage"),"Remotes","ClownPiratesRemotes","ClownPirates_Sync")
                return rem and rem:InvokeServer()
            end)
            if not active or not opt.huntClown or c.serial~=serial or c.visit~=visit then return end
            c.pending=nil
            c.packet=ok and type(packet)=="table" and packet or nil
            c.fetchedAt=os.clock()
        end)
    end
    if not c.packet or now-(c.fetchedAt or 0)>12 then say("Clown Pirate • checking server statue state"); return true end
    local statue
    for _,x in ipairs(map:GetDescendants()) do
        if x:IsA("Model") and x:GetAttribute("ClownStatue")==true then statue=x;break end
    end
    local cd=statue and statue:FindFirstChildWhichIsA("ClickDetector",true)
    local phase=trainers.clownPhase(c.packet,statue and statue:GetAttribute("StatueGone"),cd and cd.MaxActivationDistance)
    if phase=="done" then c.done=true;say("Clown Pirate • statue encounter used this visit");return false end
    if phase=="inactive" then say("Clown Pirate • server reports event inactive");return true end
    if phase~="ready" then say("Clown Pirate • statue loading or locked; no crew sweep");return true end
    if c.blocked then say("Clown Pirate • statue did not respond; check prerequisites manually");return true end
    local part=statue.PrimaryPart or statue:FindFirstChild("HumanoidRootPart",true)
    if not part then say("Clown Pirate • waiting for statue root");return true end
    halt()
    if (root.Position-part.Position).Magnitude>math.min(10,cd.MaxActivationDistance) then
        local pos=(part.CFrame*CFrame.new(0,0,-5)).Position
        local params=RaycastParams.new()
        params.FilterDescendantsInstances={player.Character,statue};params.RespectCanCollide=true
        local ground=world:Raycast(pos+Vector3.new(0,4,0),Vector3.new(0,-18,0),params)
        if not ground or ground.Normal.Y<0.6 then say("Clown Pirate • no safe ground beside statue");c.nextAt=now+3;return true end
        local stand=ground.Position+Vector3.new(0,3,0)
        root.CFrame=CFrame.lookAt(stand,Vector3.new(part.Position.X,stand.Y,part.Position.Z))
        root.AssemblyLinearVelocity=Vector3.zero;c.nextAt=now+1
        say("Clown Pirate • beside statue")
        return true
    end
    if c.attempts>=3 then c.blocked=true;return true end
    c.attempts=c.attempts+1;c.nextAt=now+6;c.nextSync=0;c.inputAt=now;c.statue=statue
    pcall(fireclickdetector,cd)
    say("Clown Pirate • starting statue encounter")
    return true
end
function trainers.noteHopAction(options,state)
    if not options.huntNote or not options.huntHop
        or options.huntGiant or options.huntDabura or options.huntRaid or options.huntNicholas or options.huntKrampus then return "off" end
    if not state.active or state.paused or state.battle or state.raid or state.event
        or state.eventFight or state.eventGrace or state.travelling or state.busy or state.fly
        or state.cutscene or not state.mapReady or options.coopRole=="Member" then return "hold" end
    if state.now<state.deadline then return "wait" end
    return "hop"
end
function trainers.hunt.setup()
    local H=trainers.hunt
    local page=win:Tab({Title="Boss Hunt",Icon="swords"})
    local rs=game:GetService("ReplicatedStorage").Remotes
    local defs={
        Giant={map="Map3(DawnIsland)",spot="Ancient Giant",walk="AncientGiantRaidWalkTo",flag="huntGiant"},
        Dabura={map="Map1(SecretLair)",spot="Corrupted Tyrant RAID SPOT",walk="DaburaRaidWalkTo",flag="huntDabura"},
        Raid={flag="huntRaid",remote=true}
    }
    for boss,eventKey in pairs({Krampus="Krampus",Nicholas="StNicholas"}) do
        local ok,config=pcall(function() return require(game:GetService("ReplicatedStorage").Data.RaidConfig) end)
        defs[boss]=(ok and trainers.eventRaidDefinition(config,eventKey,"hunt"..boss)) or {flag="hunt"..boss}
    end
    function H.standingState(b)
        local definition=defs[b]
        if not definition then return "unknown" end
        if not definition.map and os.clock()>=(H[b.."DefinitionAt"] or 0) then
            H[b.."DefinitionAt"]=os.clock()+3
            local ok,config=pcall(function() return require(game:GetService("ReplicatedStorage").Data.RaidConfig) end)
            local nextDefinition=ok and trainers.eventRaidDefinition(config,b=="Nicholas" and "StNicholas" or b,"hunt"..b)
            if nextDefinition then for name,value in pairs(nextDefinition) do definition[name]=value end end
        end
        local prefix=definition.standing or (b=="Nicholas" and "StNicholas" or b)
        return trainers.krampusAvailability(definition,rs.RaidRemotes:GetAttribute(prefix.."_StartedAt"),rs.RaidRemotes:GetAttribute(prefix.."_RespawnAt"),workspace:GetServerTimeNow())
    end
    function H.krampusState() return H.standingState("Krampus") end
    for _,attribute in ipairs({"Krampus_StartedAt","Krampus_RespawnAt","StNicholas_StartedAt","StNicholas_RespawnAt"}) do
        connect(rs.RaidRemotes:GetAttributeChangedSignal(attribute),function()
            if opt.huntKrampus or opt.huntNicholas then H.next=0;H.wantHop=nil;H.idle=nil end
        end)
    end
    local function log(msg,bad)
        H.message=msg
        say(msg)
        trainers.debug("Hunt",msg,msg,bad)
    end
    local function waitUntil(test,seconds,valid)
        local deadline=os.clock()+seconds
        repeat
            if not active or (valid and not valid()) then return end
            local result=test()
            if result then return result end
            task.wait(.25)
        until os.clock()>deadline
    end
    local function call(remote,...)
        local args=table.pack(...)
        local result,done
        task.spawn(function()
            local ok,data=pcall(function() return remote:InvokeServer(table.unpack(args,1,args.n)) end)
            if ok then result=data end
            done=true
        end)
        if waitUntil(function() return done end,8) then return result end
    end
    local function ids()
        local data,snapshot
        local pc=rs.PCRemotes
        local conn=pc.PC_Data.OnClientEvent:Connect(function(d)
            if type(d)=="table" and type(d.party)=="table" then data,snapshot=d.party,d end
        end)
        local sent=pcall(function() pc.PC_Request:FireServer() end)
        if sent then waitUntil(function() return data end,6) end
        conn:Disconnect()
        if not data then return end
        local result={}
        for i=1,5 do
            if data[i] then
                if not data[i].pid or i~=#result+1 then return end
                result[i]=data[i].pid
            end
        end
        if #result>0 then return result,snapshot end
    end
    local function same(a,b)
        if not a or not b or #a~=#b then return false end
        for i,v in ipairs(a) do if tostring(v)~=tostring(b[i]) then return false end end
        return true
    end
    -- PC arrangements refer to positions in this snapshot, never persistent IDs.
    local function arrange(data,want)
        if not data or not data.token or type(data.boxes)~="table" then return nil,"PC snapshot unavailable" end
        local count,size=tonumber(data.maxBoxes),tonumber(data.maxPerBox) or 30
        if not count or count<1 or not want or #want<1 or #want>5 then return nil,"Invalid PC capacity or party" end
        local byId,partyRefs,boxes,used={},{},{},{}
        local function add(unit,ref)
            if type(unit)~="table" or not unit.pid or byId[tostring(unit.pid)] then return false end
            byId[tostring(unit.pid)]=ref
            return true
        end
        for i,u in pairs(data.party) do
            if u then
                local ref="P"..i
                if type(i)~="number" or i<1 or i>5 or not add(u,ref) then return nil,"Invalid party entry" end
                partyRefs[i]=ref
            end
        end
        for b,box in pairs(data.boxes) do
            if box then
                local n=tonumber(b)
                if not n or n<1 or n>count or type(box)~="table" then return nil,"Invalid PC box" end
                for k,u in pairs(box) do
                    if u then
                        local j=tonumber(k)
                        local ref="B"..b.."S"..k
                        if not j or j<1 or j>size or not add(u,ref) then return nil,"Invalid PC unit" end
                        boxes[tostring(b)]=boxes[tostring(b)] or {}
                        boxes[tostring(b)][tostring(k)]=ref
                    end
                end
            end
        end
        local target,spare={},{}
        for i,id in ipairs(want) do
            local ref=byId[tostring(id)]
            if not ref or used[ref] then return nil,"Missing or duplicate unit in slot "..i end
            used[ref]=true
            target[i]=ref
        end
        for _,ref in ipairs(partyRefs) do if not used[ref] then table.insert(spare,ref) end end
        local nextRef=1
        local function fill(b,k)
            local row=boxes[b] or {}
            row[k]=spare[nextRef]
            if row[k] then nextRef=nextRef+1 end
            if next(row) then boxes[b]=row else boxes[b]=nil end
        end
        for _,ref in ipairs(target) do
            local b,k=ref:match("^B(%d+)S(%d+)$")
            if b then fill(b,k) end
        end
        for i=1,count do
            if not spare[nextRef] then break end
            local b=tostring(i)
            for j=1,size do
                if not spare[nextRef] then break end
                local k=tostring(j)
                if not (boxes[b] and boxes[b][k]) then fill(b,k) end
            end
        end
        if spare[nextRef] then return nil,"No free PC space for outgoing units" end
        return {party=target,boxes=boxes}
    end
    local function party() return call(rs.AniCenterRemotes.AniCenter_GetParty) end
    local function matches(profile,units,full,verifiedIds)
        if not units or #units~=#profile.ids then return false end
        for i,u in ipairs(units) do
            local saved=profile.units[i]
            if not saved or (not verifiedIds and saved.name~=u.name) or not u.name or not u.moves then return false end
            if full and (not u.maxHp or u.hp~=u.maxHp) then return false end
            for j,m in ipairs(u.moves) do
                if saved.moves[j]~=m.id or (full and (not m.maxPp or m.pp~=m.maxPp)) then return false end
            end
            if #saved.moves~=#u.moves then return false end
        end
        return true
    end
    local function confirmParty(profile,valid)
        local reason="Party data unavailable; saved team kept"
        local result=waitUntil(function()
            local current=ids()
            local units=party()
            if not same(current,profile.ids) then
                reason="Party switch not acknowledged; saved team kept"
                return
            end
            if matches(profile,units,false,true) then return units end
            reason="Party snapshot incomplete; saved team kept"
            for i,saved in ipairs(profile.units) do
                local unit=units and units[i]
                if unit and type(unit.moves)=="table" then
                    for j,move in ipairs(saved.moves) do
                        local actual=unit.moves[j] and unit.moves[j].id
                        if actual and actual~=move then
                            reason=string.format("Slot %d %s • move %d: saved %s, current %s; restore move or resave this boss team",i,tostring(unit.name),j,tostring(move),tostring(actual))
                            return
                        end
                    end
                end
            end
        end,8,valid)
        return result,reason
    end
    local function key(b) return b.."/"..opt[b.."Loader"] end
    local function inspectButton(name)
        return at(pg,"World","RaidInspect_Ui",name or "Battle")
    end
    local function raidClientState(name,accept)
        local event=at(rs,"RaidRemotes",name)
        if not event or type(getconnections)~="function" or type(debug)~="table" or type(debug.getupvalue)~="function"
            or type(debug.getupvalues)~="function" or type(debug.getinfo)~="function" then return end
        H.stateReaders=H.stateReaders or {}
        local reader=H.stateReaders[name]
        if reader and reader.event==event then
            local ok,packet=pcall(debug.getupvalue,reader.fn,reader.index)
            if ok and accept(packet) then return packet end
        end
        -- Read the game's current state cell: a new listener misses the initial packet.
        local ok,list=pcall(getconnections,event.OnClientEvent)
        if not ok or type(list)~="table" then return end
        for n,connection in ipairs(list) do
            if n>32 then break end
            local fn=connection.Function
            if type(fn)=="function" then
                local good,info=pcall(debug.getinfo,fn)
                if good and type(info)=="table" and type(info.source)=="string" and info.source:match("%.Raids%.RaidClient$") then
                    local read,values=pcall(debug.getupvalues,fn)
                    if read and type(values)=="table" then
                        for index,packet in pairs(values) do
                            if type(index)=="number" and index>=1 and index<=64 and accept(packet) then
                                H.stateReaders[name]={event=event,fn=fn,index=index}
                                return packet
                            end
                        end
                    end
                end
            end
        end
    end
    local function normalRaidState(packet)
        return trainers.remoteRaidAvailability(packet)~="unknown"
    end
    local function arenaRaidState(arena)
        return type(arena)=="table" and type(arena.lastTick)=="table"
    end
    function H.coopSnapshot()
        local arena=raidClientState("Raid_LobbyTick",arenaRaidState)
        local packet=arena and arena.lastTick
        for _,member in ipairs(packet and type(packet.members)=="table" and packet.members or {}) do
            if type(member)=="table" and tonumber(member.userId)==player.UserId then return packet end
        end
    end
    local function remoteRaidState()
        return raidClientState("Raid_State",normalRaidState)
    end
    raidInCombat=function()
        -- Lobby ticks may stop at finished=true before fighting becomes true.
        -- RaidFx owns the actual battle lifetime for normal and event raids.
        if not H.combatFx then
            local module=at(game:GetService("ReplicatedStorage"),"Modules","BattleGuiModules","RaidFx")
            if module then
                local ok,fx=pcall(require,module)
                if ok and type(fx)=="table" and type(fx.active)=="function" and type(fx.spectating)=="function" then H.combatFx=fx end
            end
        end
        if H.combatFx then
            local ok,activeFx,spectating=pcall(function() return H.combatFx.active(),H.combatFx.spectating() end)
            if ok then return activeFx==true and spectating~=true end
        end
        local arena=raidClientState("Raid_LobbyTick",arenaRaidState)
        return arena~=nil and trainers.raidPacketFighting(arena.lastTick,player.UserId)
    end
    local function remoteBossKey()
        local arena=workspace:FindFirstChild("RaidArenaOverlay")
        local boss=arena and arena:FindFirstChild("RaidArenaBoss")
        if boss then return trainers.raidBossKey(boss:GetAttribute("RaidSpecies")) end
        local scene=workspace:FindFirstChild("RemoteRaidView")
        local mon=scene and scene:FindFirstChild("CatchMiniAnimon",true)
        return mon and trainers.raidBossKey(mon:GetAttribute("RaidSpecies"))
    end
    local function openRemote(valid)
        if not valid() then return nil,"Stopped" end
        local function probe()
            if trainers.remoteRaidAvailability(remoteRaidState())=="unavailable" then return {unavailable=true} end
            local key=visible(inspectButton()) and remoteBossKey()
            if key then return {key=key} end
        end
        local result=probe()
        if not result and not visible(inspectButton()) then
            local use=game:GetService("ReplicatedStorage"):FindFirstChild("UseRemoteRaid")
            if not use or not use:IsA("BindableEvent") then return nil,"Remote Raid Pass UI unavailable" end
            use:Fire()
        end
        result=result or waitUntil(probe,35,valid)
        if not valid() then return nil,"Stopped" end
        if result and result.unavailable then return nil,"No raid right now","unavailable" end
        if not result then return nil,"Current raid boss not revealed; retrying" end
        return result.key
    end
    local function closeRemote(valid)
        if not visible(inspectButton("Exit")) then return true end
        local retryAt=0
        return waitUntil(function()
            if not visible(inspectButton("Exit")) and not workspace:FindFirstChild("RemoteRaidView") then return true end
            if os.clock()>=retryAt and usable(inspectButton("Exit")) then
                retryAt=os.clock()+1
                click(inspectButton("Exit"),valid)
            end
        end,12,valid)
    end
    local function raidTarget(valid)
        if not valid() then return nil,"Stopped" end
        local result=waitUntil(function()
            local packet=remoteRaidState()
            local state=trainers.remoteRaidAvailability(packet)
            if state=="unavailable" then return {unavailable=true} end
            if state~="available" then return end
            if not H.raidData then
                local module=at(game:GetService("ReplicatedStorage"),"Data","AnimonData")
                if not module then return end
                local ok,data=pcall(require,module)
                if ok and type(data)=="table" then H.raidData=data end
            end
            local anidex=H.raidData and H.raidData.Anidex
            local id=tonumber(packet.speciesId)
            local mon=type(anidex)=="table" and id and anidex[id]
            local targetKey=type(mon)=="table" and trainers.raidBossKey(mon.name)
            if targetKey then return {key=targetKey} end
        end,8,valid)
        if not valid() then return nil,"Stopped" end
        if result and result.unavailable then return nil,"No raid right now","unavailable" end
        if not result then return nil,"Raid state or boss ID not ready; retrying" end
        return result.key
    end
    local timer=trainers.statusChannel("giant","Waiting for Dawn Island")
    local info=trainers.statusChannel("hunt","Idle")
    local function describe(ui,msg) pcall(function() ui:SetDesc(msg) end) end
    function H.recoveryStatus(message)
        H.message=message
        describe(info,message)
    end
    trainers.coop.roleUI=page:Dropdown({Title="Co-op Raid Role",Desc="Off = solo. Enter every other teammate on each account. Member puts Host first and follows Host via Link or friends. Enable the same bosses and save each account's own party.",Values={"Off","Host","Member"},Value=opt.coopRole,Multi=false,Callback=function(value)
        local role=type(value)=="table" and value[1] or value
        if role==opt.coopRole or not table.find({"Off","Host","Member"},role) then return end
        local c=trainers.coop
        if travelling or inBattle() or player:GetAttribute("InRaid") or c.following or c.awaitingGate or c.roundActive or c.resolving or c.applyRequest or trainers.hopPending or trainers.raidDrop then
            notify("Finish travel, raid, link-follow or name lookup before changing co-op role.")
            task.defer(function() if active then c.roleUI:Select(opt.coopRole) end end)
            return
        end
        local clean=trainers.coopSwitchRole(opt,role,player.UserId)
        opt.coopRole,opt.coopPeerId,opt.coopPeerName,opt.coopMembers=clean.coopRole,clean.coopPeerId,clean.coopPeerName,clean.coopMembers
        trainers.coopReset()
        local text=trainers.coopInputText(opt)
        c.candidate=text
        if c.inputUI then pcall(function() c.inputUI:Set(text) end) end
        saveConfig()
        trainers.coopNote(role=="Off" and "Co-op disabled" or (role=="Host" and "Host role selected • enter 1–7 Member usernames below" or "Member role selected • enter Host first, then every other Member below"))
    end})
    trainers.coop.inputUI=page:Input({Title="Co-op Raid Usernames",Desc="Host: all Member usernames. Member: Host first, then all other Members. Separate with commas; omit your own name. Ready waits for every listed teammate in the same lobby. Press Apply after editing.",Value=trainers.coopInputText(opt),Placeholder="Roblox username(s), not display name",Callback=function(value)
        trainers.coop.candidate=tostring(value)
    end})
    button(page,"Apply Raid Partners","All accounts must be Roblox friends with joins enabled. No cloud, cookies or external server required.",function()
        trainers.coopApplyPartner(trainers.coop.candidate or trainers.coopInputText(opt))
    end)
    trainers.coop.ui=trainers.statusChannel("coop",opt.coopRole=="Off" and "Co-op disabled" or (trainers.coopLabel(opt).." • "..(opt.coopRole=="Host" and "enter 1–7 Member usernames below" or "enter Host first, then every other Member below")))
    page:Paragraph({Title="Co-op lobby timing",Desc="Members absent from the Host server for over 10 minutes are removed. A Host without Members switches to Off. All named players must occupy distinct slots with lineups in the same lobby before any Member readies. Host waits for every configured Member to Ready. Outsiders cannot replace missing teammates. If the lobby timer gets too low, leave and retry. Only Host enables server hopping."})
    trainers.coopBind()
    for _,boss in ipairs({"Dabura","Nicholas","Krampus","Raid","Giant"}) do
        local b=boss
        local d=defs[b]
        local display=b=="Nicholas" and "St. Nicholas" or b
        toggle(page,"Auto Hunt "..display,d.flag,"Equip saved party, heal, verify lineup, then Ready. St. Nicholas is a seasonal Shibuya raid.")
        if b=="Nicholas" then
            H.nicholasUI=page:Paragraph({Title="St. Nicholas status",Desc="Checking native raid spawn timer"})
        end
        if b=="Raid" then
            page:Dropdown({Title="Raid Boss Targets",Desc="Only hunt selected normal raid bosses. Empty = skip all normal raids. Auto Hop checks other enabled bosses first. Use the same targets on Host and Member.",Values=trainers.raidBosses,Value=table.clone(opt.raidTargets),Multi=true,AllowNone=true,Callback=function(value)
                opt.raidTargets=trainers.normalizeRaidTargets(value)
                H.next=0
                H.wantHop=nil
                H.lastSig=nil
                saveConfig()
            end})
        end
        if b=="Dabura" then
            H.meteorRound=0
            local function eventText()
                if H.daburaDone then return "ACTIVE - Dabura done" end
                local map=workspace:GetAttribute("MeteorCrashMap")
                return map and map~="" and "ACTIVE" or "INACTIVE"
            end
            local eventInfo=trainers.statusChannel("meteor",eventText())
            H.refreshMeteor=function() describe(eventInfo,eventText()) end
            connect(workspace:GetAttributeChangedSignal("MeteorCrashMap"),function()
                H.meteorRound=H.meteorRound+1
                H.daburaDone=nil
                H.next=0
                H.wantHop=nil
                describe(eventInfo,eventText())
            end)
        end
        toggle(page,"Auto Catch After Fight - "..b,"catch"..b,"Catch normal drops when Auto Flee is off. Disable both to fight. Shiny catches respect the global shiny species filter.")
        toggle(page,"Auto Flee After Fight - "..b,"flee"..b,"Run from normal catch encounters after victory. Overrides Auto Catch for normal drops only. Shinies keep their catch settings.")
        choice(page,b.." Loader",b.."Loader",b=="Raid" and trainers.raidBosses or {"1","2","3"})
        local summary=page:Paragraph({Title=b.." party and moves",Desc="No party saved"})
        H[b.."Summary"]=summary
        if b=="Raid" then H.raidTeamsUI=page:Paragraph({Title="Saved raid teams",Desc="Loading saved boss parties"}) end
        local function render()
            local k=key(b)
            H[b.."ShownKey"]=k
            pcall(function() summary:SetTitle((b=="Raid" and opt.RaidLoader or b).." party and moves") end)
            describe(summary,trainers.raidProfileText(k,opt.raidProfiles[k]))
            if b=="Raid" then
                local lines={}
                for _,name in ipairs(trainers.raidBosses) do
                    local saved=opt.raidProfiles["Raid/"..name]
                    local count=type(saved)=="table" and type(saved.ids)=="table" and #saved.ids or 0
                    table.insert(lines,name.." • "..(count>0 and ("Saved ("..count.." slots)") or "Not saved"))
                end
                describe(H.raidTeamsUI,table.concat(lines,"\n"))
            end
        end
        H[b.."Render"]=render
        render()
        button(page,"Save "..b.." Party",b=="Raid" and "Choose a Raid Loader boss first. Save only that boss's team to config; other raid teams stay unchanged." or "Save party and moves to local config. No Teams slot required.",function()
            if travelling or H.busy or inBattle() or player:GetAttribute("InRaid") then notify("Finish the current action first."); return end
            local k=key(b)
            travelTask(function()
                local p=ids()
                local units=party()
                if not p or not units or #p~=#units then notify("Party unavailable. Open PC and retry."); return end
                local old=opt.raidProfiles[k]
                local profile,err=trainers.buildRaidProfile(p,units,old)
                if not profile then notify(k.." • "..tostring(err)); return end
                if not same(ids(),p) then notify("Party changed or PC unavailable. Retry."); return end
                local saved,reason=trainers.persistRaidProfile(k,profile)
                render()
                notify(saved and ("Saved "..k.." • config verified") or ("Could not save "..k.." to config"))
                if not saved then trainers.debug("Hunt","save"..k,tostring(reason),true) end
            end)
        end)
        page:Input({Title=b.." move sequence",Desc="Run once, then switch to the next living saved teammate. Example 1:11111 uses move 1 five times. Empty PP on the next configured move switches early. auto keeps automatic move choice.",Placeholder="Slot: moves, e.g. 1:11111",Callback=function(value)
            local k=key(b)
            local saved=opt.raidProfiles[k]
            local profile=type(saved)=="table" and trainers.buildRaidProfile(saved.ids,saved.units,saved)
            local slot,seq=tostring(value):match("^%s*([1-5])%s*:%s*(.-)%s*$")
            local unit=profile and profile.units[tonumber(slot)]
            if not unit then notify("Save "..k.." party first. Enter slot: moves."); return end
            seq=seq:gsub("[%s,%-]","")
            if seq=="auto" then unit.order=nil
            elseif #seq==0 or #seq>100 or seq:find("[^1-4]") then notify("Use 1-4 or auto"); return
            else
                for n in seq:gmatch(".") do if not unit.moves[tonumber(n)] then notify("Move unavailable"); return end end
                unit.order=seq
            end
            local stored,reason=trainers.persistRaidProfile(k,profile)
            render()
            if not stored then notify("Could not save "..k.." macro to config"); trainers.debug("Hunt","macro"..k,tostring(reason),true) end
        end})
    end
    choice(page,"Auto Hop Mode","hopMode",{"Classic","AniPortal Events"})
    page:Dropdown({Title="Boss Priority",Desc="Check this boss first on the current server and in AniPortal. Only enabled hunts are considered.",Values={"Dabura","St. Nicholas"},Value=opt.bossPriority,Multi=false,Callback=function(v)
        local boss=type(v)=="table" and v[1] or v
        if (boss~="Dabura" and boss~="St. Nicholas") or boss==opt.bossPriority then return end
        opt.bossPriority=boss
        H.next,H.wantHop,H.idle=0,nil,nil
        pcall(saveConfig)
    end})
    page:Paragraph({Title="AniPortal Events",Desc="Searches events and St. Nicholas raids. Falls back to Classic if Nicholas or other raid hunts are enabled and no server matches."})
    toggle(page,"Auto Hop Server","huntHop","Hop after enabled hunts have no pending target. Auto Death Note works alone; active event pickups and battles block hopping. Requires teleport queue.")
    page:Paragraph({Title="Stop Auto Hop • F6",Desc="F6 disables Auto Hop and cancels scheduled retries without stopping farming or raids. An already processing Roblox teleport may still finish."})
    do
        local names,seen={},{}
        local ok,data=pcall(function() return require(game:GetService("ReplicatedStorage").Data.AnimonData) end)
        if ok and type(data)=="table" and type(data.Anidex)=="table" then
            for _,v in pairs(data.Anidex) do
                local name=type(v)=="table" and v.name or nil
                if type(name)=="string" and name~="" and not seen[name] then
                    seen[name]=true
                    table.insert(names,name)
                end
            end
        end
        table.sort(names)
        local list={}
        for _,v in ipairs(type(opt.dropTargets)=="table" and opt.dropTargets or {}) do
            if seen[v] then table.insert(list,v) end
        end
        opt.dropTargets=list
        page:Dropdown({Title="Ping Drop Targets",Desc="Boss drop Animon that ping @everyone in the drop webhook.",Values=names,Value=list,Multi=true,AllowNone=true,Callback=function(v)
            local clean={}
            for _,name in ipairs(v or {}) do
                if seen[name] then table.insert(clean,name) end
            end
            opt.dropTargets=clean
            pcall(saveConfig)
        end})
        page:Input({Title="Discord Webhook • Rewards Only",Desc="Confirmed rewards and caught bosses only. Selected catches ping @everyone.",Value=opt.dropWebhook or "",Placeholder="https://discord.com/api/webhooks/...",Callback=function(value)
            local url=tostring(value or ""):match("^%s*(.-)%s*$")
            opt.dropWebhook=url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") or ""
            pcall(saveConfig)
        end})
        button(page,"Test Event Webhook","Send a test without mentions.",function() trainers.eventAlert("Webhook test",false,true) end)
    end
    local function clockText(m)
        local spot=m:FindFirstChild("AncientGiantRaidTimer",true)
        if not spot then return end
        local labels=spot:GetDescendants()
        table.insert(labels,spot)
        for _,label in ipairs(labels) do
            if label:IsA("TextLabel") and label.Visible and not (label:FindFirstAncestorWhichIsA("BillboardGui") and not label:FindFirstAncestorWhichIsA("BillboardGui").Enabled) then
                local mins,secs=label.Text:match("(%d+):(%d%d)")
                if mins and tonumber(secs)<60 and tonumber(mins)<=30 then return tonumber(mins)*60+tonumber(secs) end
            end
        end
    end
    local function scan(b)
        local d=defs[b]
        local m=currentMap()
        if not m or m.Name~=d.map then return end
        if d.standing then
            local state=H.standingState(b)
            if state=="unavailable" then return false end
            if state~="available" then return end
            local layout=m:FindFirstChild(d.layout)
            if not layout then return end
            local walk=layout:FindFirstChild(d.walk,true)
            local target=layout:FindFirstChild(d.spot)
            local detector=(walk and walk:FindFirstChild("RaidPadClick")) or (target and target:FindFirstChild("RaidBossClick"))
            if walk and walk:IsA("PVInstance") and detector and detector:IsA("ClickDetector") and detector.MaxActivationDistance>0 then
                return {walk=walk,detector=detector}
            end
            return
        end
        if b=="Giant" then
            local seconds=clockText(m)
            if seconds and seconds>0 then H.due=os.time()+seconds; return false end
        end
        local walk=m:FindFirstChild(d.walk,true)
        local target=m:FindFirstChild(d.spot,true)
        local trigger=b=="Dabura" and m:FindFirstChild("DaburaRaidTrigger",true)
        if b=="Dabura" and not trigger and not walk and m:FindFirstChild("AreaTrigger(Secret Lair)",true) then return false end
        if walk and walk:IsA("PVInstance") and (target or trigger) then
            local detector=(target and target:FindFirstChildWhichIsA("ClickDetector",true)) or (trigger and trigger:FindFirstChildWhichIsA("ClickDetector",true))
            if detector or trigger then
                if b=="Giant" then H.due=nil end
                return {walk=walk,detector=detector,trigger=trigger}
            end
        end
    end
    local function prepare(b,profile,valid,selectedKey)
        if not valid() or inBattle() or player:GetAttribute("InRaid")==true then return "Already in raid; team preparation deferred" end
        local profileKey=selectedKey or key(b)
        if opt.coopRole~="Off" then trainers.coop.boss=b end
        if defs[b].remote and not closeRemote(valid) then return "Remote preview did not close before team preparation" end
        log(b.." • checking team")
        local current,data=ids()
        if not current then return "PC unavailable" end
        if not same(current,profile.ids) then
            local layout,err=arrange(data,profile.ids)
            if not layout then return err end
            if not valid() or inBattle() then return "Party switch cancelled" end
            local ok=pcall(function() rs.PCRemotes.PC_Commit:FireServer(data.token,data.currentBox or 1,layout) end)
            if not ok then return "PC switch unavailable" end
            task.wait(1)
        end
        local units,problem=confirmParty(profile,valid)
        if not valid() then return "Party verification cancelled" end
        if not units then return problem end
        -- Same persistent IDs and identical move slots after evolution.
        for i,u in ipairs(units) do profile.units[i].name=u.name end
        if matches(profile,party(),true) then
            log(b.." - HP and PP full, skipping nurse")
        else
            log(b.." - healing party")
            local ok=recovery.run(valid,function() return matches(profile,party(),true) end)
            if not ok or not valid() or not same(ids(),profile.ids) then return "Heal or team not confirmed" end
        end
        if not valid() or inBattle() or player:GetAttribute("InRaid")==true then return "Raid entered during preparation" end
        if not matches(profile,party(),true) or not same(ids(),profile.ids) then return "Full HP/PP verification failed before raid entry" end
        local spot
        if defs[b].remote then
            log(b.." • opening Remote Raid Pass")
            local actualKey,err=openRemote(valid)
            if not actualKey then return err end
            if actualKey~=profileKey then return "Raid boss changed; retrying with "..actualKey end
        else
            spot=scan(b)
            if not spot or not valid() then return "Boss unavailable after heal" end
            log(b.." • entering raid")
            player.Character:PivotTo(spot.walk:GetPivot()+Vector3.new(0,3,0))
            task.wait(1)
        end
        if not valid() then return "Stopped" end
        local attempts,retryAt,saw=0,0,false
        if visible(inspectButton()) then saw=true
        elseif spot and spot.detector then fireclickdetector(spot.detector)
        elseif spot and spot.trigger and spot.trigger:IsA("BasePart") then player.Character:PivotTo(spot.trigger.CFrame+Vector3.new(0,2,0)) end
        local panel=waitUntil(function()
            local slots=pg:FindFirstChild("PartySlots",true)
            if slots and visible(slots) and at(slots.Parent,"Ready") then return slots.Parent end
            for _,x in ipairs(pg:GetChildren()) do
                if x.Name:lower():find("raid") then
                    local btn=x:FindFirstChild("Ready",true)
                    if visible(btn) and at(btn.Parent,"PartySlots") then return btn.Parent end
                end
            end
            local battle=inspectButton()
            if visible(battle) then
                saw=true
                if attempts<3 and os.clock()>=retryAt and usable(battle) then
                    local function canPress()
                        local map=currentMap()
                        return valid() and map and (defs[b].remote or map.Name==defs[b].map) and battle==inspectButton() and usable(battle)
                    end
                    if canPress() and click(battle,canPress) then
                        attempts=attempts+1
                        retryAt=os.clock()+2
                        log(b.." • Battle sent "..attempts.."/3")
                    else
                        retryAt=os.clock()+.6
                    end
                end
            end
        end,defs[b].remote and 35 or 20,valid)
        if not panel and saw then
            return attempts==0 and "Battle button blocked or inactive" or "Battle sent but lobby did not open"
        end
        if not panel then return "Raid lobby not detected" end
        local lobby=call(rs.RaidRemotes.Raid_Lobby)
        local refs,keys,seen={},{},{}
        for _,v in ipairs(lobby and lobby.roster or {}) do
            local i=tonumber(v.partyIndex)
            if i and v.ref then
                if refs[i] or seen[v.ref] or not profile.ids[i] then return "Ambiguous raid roster" end
                seen[v.ref]=true
                refs[i]=v.ref
                keys[i]=table.concat({tostring(v.ref),tostring(v.speciesId),tostring(v.shiny),tostring(v.skin)},"|")
            end
        end
        for i=1,#profile.ids do if not refs[i] then return "Raid party incomplete" end end
        local function open()
            return valid() and visible(panel) and opt.raidProfiles[profileKey]==profile
        end
        local function circle(i) return at(panel,"PartySlots","Slot"..i,"Circle") end
        local function check()
            local used,wrong={},{}
            for i=1,#refs do
                local c=circle(i)
                local k=c and c:GetAttribute("RaidMonKey")
                if k then used[k]=true end
                if k~=keys[i] or (keys[i] and not visible(c)) then wrong[i]=true end
            end
            if not next(wrong) then return true end
            for i=1,#refs do
                if wrong[i] then return false,i end
            end
            return false
        end
        local function pickRow(key)
            local view=at(panel.Parent,"PCView")
            if not view then return end
            for _,c in ipairs(view:GetDescendants()) do
                if c.Name=="Circle" and usable(c) and c:GetAttribute("RaidMonKey")==key then return c end
            end
        end
        local function slotWithKey(k)
            for i=1,5 do
                local c=circle(i)
                if c and c:GetAttribute("RaidMonKey")==k then return i end
            end
        end
        local function assign(step,key)
            local c=circle(step)
            if not usable(c) then return false end
            log(b.." • selecting saved slot "..step)
            if not waitUntil(function()
                if c:FindFirstChild("SelectGlow") then return true end
                click(c,open)
            end,3,open) then return false end
            if not waitUntil(function()
                local btn=pickRow(key)
                if btn and c:FindFirstChild("SelectGlow") then return click(btn,open) end
            end,3,open) then return false end
            return waitUntil(function() return c:GetAttribute("RaidMonKey")==key end,3,open)
        end
        local function swapSlots(src,dst)
            local a,z=circle(src),circle(dst)
            local from,to=clickable(a),clickable(z)
            if not from or not to or not ready() or not open() then return false end
            local previous=z:GetAttribute("RaidMonKey")
            local function touch(state,pos)
                game:GetService("VirtualInputManager"):SendTouchEvent(37,state,pos.X,pos.Y)
            end
            local ok,err=pcall(function()
                touch(0,from)
                task.wait(.08)
                for n=1,4 do
                    if not open() then error("Lobby closed") end
                    touch(1,from:Lerp(to,n/4))
                    task.wait(.05)
                end
            end)
            local released=pcall(touch,2,ok and to or from)
            if not ok then log(b.." - touch drag failed: "..tostring(err),true) end
            return released and waitUntil(function()
                return circle(dst):GetAttribute("RaidMonKey")==keys[dst] and circle(src):GetAttribute("RaidMonKey")==previous
            end,2,open)
        end
        task.wait(.6)
        local failures=0
        for step=1,15 do
            if not open() then return "Lobby closed" end
            local matched,i=check()
            if matched or not i then break end
            local holder=slotWithKey(keys[i])
            if holder and holder~=i then
                log(b.." - swapping slots "..holder.." and "..i)
                swapSlots(holder,i)
            elseif not holder then
                assign(i,keys[i])
            end
            local done,nextSlot=check()
            if done then break end
            failures=nextSlot==i and failures+1 or 0
            if failures>=3 then return "Slot "..i.." unchanged - Ready withheld" end
            task.wait(.25)
        end
        if not open() or not check() then return "Raid slots mismatch - Ready withheld" end
        -- Recommendations may contain five units even for a saved four-unit party.
        -- Submit the exact refs unready and verify the server, not those extra preview slots.
        rs.RaidRemotes.Raid_Lineup:FireServer(refs,false)
        local accepted=waitUntil(function()
            local snapshot=call(rs.RaidRemotes.Raid_Lobby)
            return trainers.raidLineupMatches(snapshot,refs) and snapshot.ready~=true
        end,6,open)
        if not accepted then return "Server lineup mismatch - Ready withheld" end
        if not open() or not check() then return "Lineup changed - Ready withheld" end
        if not trainers.coopAwaitReady(refs,open,check) then return "Co-op partner not ready - retrying lobby" end
        if not open() or not check() then return "Lineup changed after co-op wait - Ready withheld" end
        H.session={boss=b,round=H.meteorRound,profile=profile,profileKey=profileKey,steps={},activeSlot=1,start=os.clock()}
        rs.RaidRemotes.Raid_Lineup:FireServer(refs,true)
        trainers.coopMarkReady(refs,function() return open() and check() end)
        log(b.." • lineup submitted")
    end
    function H.pick(panel,list)
        local s=H.session
        local index,matching,count=nil,{},0
        if not s or not panel or s.macroFinished then return end
        for i,u in ipairs(s.profile.units) do
            local match=true
            for j=1,4 do
                local btn=at(panel,"Move"..j)
                local id=btn and btn:GetAttribute("MoveId")
                if id=="" then id=nil end
                if tostring(id or "")~=tostring(u.moves[j] or "") then match=false; break end
            end
            if match then
                matching[i]=true
                count+=1
                index=i
            end
        end
        if count==0 then
            s.moveWait="Raid • waiting for saved moveset"
            if s.recovered then return bestMove(list) end
            return
        end
        if count>1 then
            local slot=s.activeSlot
            if not matching[slot] and recovery.activeSlot then
                slot=recovery.activeSlot(at(battleUI(),"PlayerPanel"))
            end
            if not matching[slot] then
                s.moveWait="Raid • waiting for active party slot"
                return
            end
            index=slot
        end
        s.activeSlot=index
        s.moveWait=nil
        local u=s.profile.units[index]
        if not u.order then
            if recovery.empty(panel) then recovery.requestSwap(index); return end
            return bestMove(list)
        end
        local step=s.steps[index] or {pos=1}
        s.steps[index]=step
        local function nextUnit(reason)
            step.done=true
            step.last=nil
            log(u.name.." • "..reason.."; switching to next teammate")
            if index>=#s.profile.units then s.macroFinished=true
            else recovery.requestSwap(index) end
        end
        if step.done then nextUnit("macro completed"); return end
        if step.last then
            local pp=movePP(at(panel,"Move"..step.last))
            if not pp then return end
            if pp>=step.pp then
                if not step.sentAt then step.sentAt=os.clock() end
                if os.clock()-step.sentAt<3 then return end
                step.last=nil
            else
                step.pos=step.pos+1
                step.last=nil
            end
        end
        if step.pos>#u.order then nextUnit("macro completed"); return end
        local n=u.order:sub(step.pos,step.pos)
        local btn=at(panel,"Move"..n)
        local pp=btn and movePP(btn)
        if not pp then return end
        if pp<=0 then nextUnit("configured move out of PP"); return end
        if usable(btn) then
            local pos=step.pos
            return btn,function()
                if s~=H.session or step.done or step.pos~=pos or step.last then return end
                step.last=n; step.pp=pp; step.sentAt=os.clock()
            end
        end
    end
    local function signature()
        return (opt.huntDabura and key("Dabura") or "-").."|"..(opt.huntNicholas and key("Nicholas") or "-").."|"..(opt.huntKrampus and key("Krampus") or "-").."|"..(opt.huntRaid and key("Raid") or "-").."|"..(opt.huntGiant and key("Giant") or "-").."|"..table.concat(opt.raidTargets,",")
            ..(opt.huntKrampus and ("|KrampusSpawn="..tostring(rs.RaidRemotes:GetAttribute("Krampus_StartedAt"))) or "")
            ..(opt.huntNicholas and ("|NicholasSpawn="..tostring(rs.RaidRemotes:GetAttribute("StNicholas_StartedAt"))) or "")
            .."|Presents="..tostring(opt.huntPresents)
            .."|DeathNote="..tostring(opt.huntNote)
            .."|Clown="..tostring(opt.huntClown)
            .."|Execution="..tostring(opt.huntExecution)
            .."|Priority="..tostring(opt.bossPriority).."|HopMode="..tostring(opt.hopMode).."|Star="..tostring(opt.huntStar)
    end
    local function meteorActive()
        local map=workspace:GetAttribute("MeteorCrashMap")
        return not H.daburaDone and not not map and map~=""
    end
    H.meteorPending=meteorActive
    local function cycle(sig)
        H.idle=nil
        local checkedMeteor=opt.huntDabura and meteorActive()
        local entering=false
        local miss=H.miss
        if not miss then miss={}; H.miss=miss end
        local function valid()
            if not entering and (drops.watch() or trainers.executionPending() or (not checkedMeteor and opt.huntDabura and meteorActive())) then
                H.recheck=true
                return false
            end
            if opt.coopRole=="Host" or opt.coopRole=="Member" then
                if not trainers.coopGroupPresent(opt.coopRole,trainers.coopTargets(),Players) then return false end
            end
            return active and not paused and not opt.fly and not inBattle() and signature()==sig
        end
        local unknown=false
        local order=trainers.bossOrder(opt)
        for _,b in ipairs(order) do
            local d=defs[b]
            if b=="Dabura" and opt.huntDabura and not meteorActive() then
                if not unknown and not H.daburaDone then log("Dabura • no Meteor Crash, skipping cave") end
            elseif d.standing and opt[d.flag] and H.standingState(b)=="unavailable" then
                log(b.." • respawning, checking remaining bosses")
            elseif opt[d.flag] and not (b=="Giant" and H.due and H.due>os.time()) then
                if d.standing and H.standingState(b)~="available" then log(b.." • waiting for replicated raid state",true);return end
                if not valid() or player:GetAttribute("InRaid") then return end
                local profile=opt.raidProfiles[key(b)]
                if d.remote then
                    log("Raid • reading current server boss")
                    local targetKey,reason,state
                    if opt.raidTargets and #opt.raidTargets==0 then
                        state="unavailable"
                    else targetKey,reason,state=raidTarget(valid) end
                    if not targetKey then
                        if state~="unavailable" then log(reason,true); return end
                        if not closeRemote(valid) then log("Remote preview did not close; hop withheld",true); return end
                        log("Raid • absent or already completed, checking remaining bosses")
                    elseif not trainers.raidBossAllowed(opt.raidTargets,targetKey) then
                        if not closeRemote(valid) then log("Remote preview did not close; hop withheld",true); return end
                        log(targetKey.." • filtered out, checking remaining bosses")
                    else
                        local bossProfile=opt.raidProfiles[targetKey]
                        if not bossProfile then closeRemote(valid); log("Save "..targetKey.." party first"); return end
                        log(targetKey.." • saved team selected")
                        entering=true
                        local err=prepare(b,bossProfile,valid,targetKey)
                        if err then log(b.." • "..err,true) end
                        return
                    end
                end
                if not d.remote then
                    log("Checking "..b)
                    local path=mapPath(d.map)
                    local found
                    local function canTravel()
                        return valid() and (b~="Dabura" or meteorActive())
                    end
                    if path and (#path==0 or followMaps(path,d.map,b,false,canTravel)) then
                        task.wait(3)
                        local result=waitUntil(function()
                            local v=scan(b)
                            if v~=nil then return {v} end
                        end,15,valid)
                        if result then found=result[1] end
                    end
                    if not valid() then return end
                    if b=="Dabura" and not meteorActive() then found=false end
                    if found==nil then
                        local m=currentMap()
                        if m and m.Name==d.map then
                            task.wait(5)
                            if not valid() then return end
                            local again=scan(b)
                            if again~=nil then
                                found=again
                                miss[b]=nil
                            elseif d.standing then
                                log(b.." • raid click target still loading; hop withheld",true)
                                return
                            else
                                found=false
                                log(b.." • raid marker missing, treating as unavailable",true)
                            end
                        else
                            miss[b]=(miss[b] or 0)+1
                            if miss[b]<3 then
                                H.fast=true
                                if b=="Dabura" and meteorActive() then
                                    log("Retrying Dabura before Giant")
                                    return
                                end
                                log(b.." • "..d.map.." not loaded yet, retrying")
                            else
                                unknown=true
                                log(b.." • could not reach "..d.map..", allowing hop",true)
                            end
                        end
                    end
                    if b=="Dabura" and not meteorActive() then found=false end
                    if found then
                        miss[b]=nil
                        if not profile then log("Save "..key(b).." party first"); return end
                        entering=true
                        local err=prepare(b,profile,valid)
                        if err then log(b.." • "..err,true) end
                        return
                    end
                end
            end
        end
        if valid() and not unknown then
            if opt.huntGiant and H.due and H.due<=os.time()+10 then return end
            log("No enabled boss available")
            local function shopAllowed()
                    if not valid() or player:GetAttribute("InRaid") or (opt.huntGiant and H.due and H.due<=os.time()+10) then return false end
                    if (opt.huntKrampus and H.krampusState()~="unavailable") or (opt.huntNicholas and H.standingState("Nicholas")~="unavailable") then return false end
                    if opt.coopRole=="Host" or opt.coopRole=="Member" then
                        if not trainers.coopGroupSettled(opt.coopRole,trainers.coopTargets(),Players) then return false end
                    end
                    if opt.huntRaid and (not opt.raidTargets or #opt.raidTargets>0) then
                        local target,_,state=raidTarget(valid)
                        if target and trainers.raidBossAllowed(opt.raidTargets,target) then return false end
                        if not target and state~="unavailable" then return false end
                    end
                    return true
            end
            if opt.pawnAuto and trainers.pawnPurchase then
                local result=trainers.pawnPurchase(shopAllowed)
                if result=="interrupted" or not shopAllowed() then H.recheck=true;return end
                if trainers.pawnPending and trainers.pawnPending() then
                    log("Pawn Shop purchase pending - holding server hop")
                    return
                end
            end
            if not opt.huntHop and trainers.presents and trainers.presents.home and not trainers.presentRestore(shopAllowed) then
                H.fast=true;log("Presents • farm return pending");return
            end
            if opt.huntHop then H.wantHop=sig; H.hopMeteor=opt.huntDabura and meteorActive()
            else H.idle=true end
        end
    end
    function H.releaseDisabled()
        local session,drop=H.session,trainers.raidDrop
        local boss=(session or drop) and (session or drop).boss
        if not boss or not defs[boss] or opt[defs[boss].flag] then return end
        H.session=nil
        H.wantHop=nil
        trainers.raidDrop=nil
        trainers.raidCatchAt,trainers.raidCatchTries,trainers.raidPressAt=nil,nil,nil
        trainers.raidExitAt,trainers.raidWaitAt=nil,nil
        recovery.swap,recovery.pp,recovery.spent=false,nil,nil
        if drop and drop.conn then pcall(function() drop.conn:Disconnect() end) end
        log(boss.." hunt disabled - raid macro stopped")
    end
    function H.tick()
        local now=os.clock()
        local sig=signature()
        local meteor=opt.huntDabura and meteorActive()
        if H.meteor~=meteor then H.meteor=meteor; H.next=0; H.wantHop=nil; H.idle=nil end
        if not H.refresh or now>=H.refresh then
            H.refresh=now+1
            local m=currentMap()
            local seconds=m and m.Name==defs.Giant.map and clockText(m)
            if seconds==0 then H.due=nil end
            if seconds and seconds>0 then H.due=os.time()+seconds end
            local left=H.due and H.due-os.time()
            describe(timer,left and left>0 and string.format("%02d:%02d • %s",math.floor(left/60),left%60,seconds and "Dawn Island" or "Estimated") or "Check Dawn Island • 30 min cycle")
            describe(info,H.message or "Idle")
            local respawn=tonumber(rs.RaidRemotes:GetAttribute("StNicholas_RespawnAt"))
            local wait=respawn and math.max(0,math.ceil(respawn-workspace:GetServerTimeNow()))
            describe(H.nicholasUI,H.standingState("Nicholas")..(wait and wait>0 and (" • returns in "..math.floor(wait/60)..":"..string.format("%02d",wait%60)) or "").." • Power / Ice • Weapon x4")
            if H.keys~=key("Giant").."|"..key("Dabura").."|"..key("Krampus").."|"..key("Nicholas").."|"..key("Raid") then
                H.keys=key("Giant").."|"..key("Dabura").."|"..key("Krampus").."|"..key("Nicholas").."|"..key("Raid")
                H.GiantRender(); H.DaburaRender(); H.KrampusRender(); H.NicholasRender(); H.RaidRender()
            end
        end
        if H.lastSig~=sig then H.lastSig=sig; H.next=0; H.wantHop=nil; H.message=nil; H.idle=nil; H.noteSearchAt=nil end
        if not H.session and not paused and active and player:GetAttribute("InRaid") and inBattle() and not trainers.raidDrop then
            local map=player:GetAttribute("CurrentMap")
            for _,b in ipairs({"Dabura","Nicholas","Krampus","Giant","Raid"}) do
                local d=defs[b]
                local profileKey
                if d.remote then profileKey=remoteBossKey()
                elseif d.map and map==d.map and not workspace:FindFirstChild("RaidArenaOverlay") then profileKey=key(b) end
                local profile=profileKey and opt.raidProfiles[profileKey]
                if opt[d.flag] and profile and (not d.remote or trainers.raidBossAllowed(opt.raidTargets,profileKey)) then
                    H.session={boss=b,round=H.meteorRound,profile=profile,profileKey=profileKey,steps={},start=now,recovered=true}
                    log(b.." - resumed active raid")
                    break
                end
            end
        end
        if trainers.raidDrop then return not inBattle() end
        if H.session then
            H.idle=nil
            local s=H.session
            if inBattle() then
                if not s.combatLogged then s.combatLogged=true; log(s.boss.." • battle active") end
                s.seen=true; s.exit=nil; return false
            end
            if player:GetAttribute("InRaid") then return true end
            s.exit=s.exit or now
            if (s.seen and now-s.exit>4) or now-s.start>90 then
                if s.boss=="Dabura" and s.seen and s.round==H.meteorRound and meteorActive() then
                    H.daburaDone=true
                    H.wantHop=nil
                    H.refreshMeteor()
                    log("Dabura done - checking next priority")
                end
                if s.boss=="Dabura" and s.seen then
                    H.leaveLair=true
                    trainers.raidCatchAt=nil
                    trainers.raidCatchTries=nil
                    trainers.raidPressAt=nil
                    H.wantHop=nil
                end
                trainers.flushRewards(s)
                H.session=nil; H.next=now+1
            else return true end
        end
        if trainers.coopTick() then return true end
        if opt.hopMode=="AniPortal Events" and opt.huntHop and next(trainers.portalHopRanks(opt))
            and not (opt.huntGiant or opt.huntDabura or opt.huntRaid or opt.huntNicholas or opt.huntKrampus)
            and active and not paused and not inBattle() and not player:GetAttribute("InRaid") then
            if travelling or H.busy or opt.fly or player:GetAttribute("InCutscene") or not rig() or not currentMap()
                or drops.watch() or trainers.executionPending() or trainers.eventFight or (trainers.clownBusy and trainers.clownBusy())
                or trainers.eventUntil and now<trainers.eventUntil then return false end
            if now>=(H.next or 0) then H.next=now+20;trainers.hop(sig) end
            return false
        end
        if opt.huntNote and opt.huntHop and not (opt.huntGiant or opt.huntDabura or opt.huntRaid or opt.huntNicholas or opt.huntKrampus) then
            H.noteSearchAt=H.noteSearchAt or now+5
            local action=trainers.noteHopAction(opt,{
                active=active,paused=paused,battle=inBattle(),raid=player:GetAttribute("InRaid"),
                event=drops.watch() or (trainers.clownBusy and trainers.clownBusy()),eventFight=trainers.eventFight,
                eventGrace=trainers.eventUntil and now<trainers.eventUntil,
                travelling=travelling,busy=H.busy,fly=opt.fly,cutscene=player:GetAttribute("InCutscene"),
                mapReady=rig()~=nil and currentMap()~=nil and player:GetAttribute("WorldReady")~=false,
                now=now,deadline=H.noteSearchAt,
            })
            if action=="hop" then
                H.noteSearchAt=now+60
                log("Death Note • no pending target, searching another server")
                trainers.hop(sig)
            elseif action=="wait" then
                log("Death Note • checking server before hop")
            end
            return true
        end
        H.noteSearchAt=nil
        if not (opt.huntGiant or opt.huntDabura or opt.huntRaid or opt.huntNicholas or opt.huntKrampus) or paused or not active or inBattle() or player:GetAttribute("InRaid") then return false end
        if H.leaveLair and not travelling and not H.busy and not opt.fly then
            local m=currentMap()
            if not m or player:GetAttribute("InCutscene") then return true end
            H.leaveLair=nil
            if m.Name==defs.Dabura.map then
                local dest="Map1(TimberTown)"
                local path=mapPath(dest)
                if path then
                    log("Dabura finished - leaving Secret Lair")
                    travelTask(function()
                        local ok=followMaps(path,dest,"Route 1",false,function()
                            return active and not paused and not inBattle() and not player:GetAttribute("InRaid") and signature()==sig
                        end)
                        if not ok then log("Secret Lair exit failed - checking next priority",true) end
                        H.next=0
                    end)
                    return true
                end
            end
        end
        -- Without Auto Hop, an idle event watcher releases the movement loop.
        if opt.huntDabura and not meteor and not opt.huntHop and not opt.huntGiant and not opt.huntRaid and not opt.huntNicholas and not opt.huntKrampus and not H.busy then
            H.wantHop=nil
            H.next=0
            H.message=H.daburaDone and "Dabura done - waiting for next event" or "Waiting for Meteor Crash"
            return false
        end
        if travelling or H.busy or opt.fly or not rig() or not currentMap() or player:GetAttribute("InCutscene") then return true end
        if trainers.deliveryUntil and now<trainers.deliveryUntil then return true end
        if H.wantHop then
            local wanted=H.wantHop
            H.wantHop=nil
            if opt.huntHop and opt.coopRole~="Member" and wanted==sig and H.hopMeteor==meteor then H.next=now+60; log("Searching for another server"); trainers.hop(sig) end
        elseif now>=(H.next or 0) then
            H.idle=nil
            H.busy=true
            travelTask(function()
                local ok,err=pcall(cycle,sig)
                if active and not H.session and player:GetAttribute("InRaid") and not inBattle() and visible(at(pg,"World","RaidSelectionUI","Panel","Ready")) then
                    pcall(function() rs.RaidRemotes.Raid_Leave:FireServer() end)
                elseif H.recheck and active and not inBattle() and workspace:FindFirstChild("RemoteRaidView") then
                    pcall(closeRemote,function() return active and not paused and not inBattle() end)
                end
                H.busy=nil
                H.next=os.clock()+math.min(30,math.max(1,(H.due or os.time()+30)-os.time()))
                if H.fast then H.fast=nil; H.next=os.clock()+5 end
                if H.recheck then H.recheck=nil; H.next=0; H.wantHop=nil end
                if not ok then log(tostring(err),true) end
            end)
        end
        return H.idle~=true
    end
    H.signature=signature
end
trainers.hunt.setup()

local function travelHeal()
    local zone=opt.healZone
    local dest=healMaps[zone]
    local path=mapPath(dest)
    if not path then notify("No route to "..zone); return end
    local function allowed()
        local root,h=rig()
        return active and not paused and not inBattle() and not player:GetAttribute("InRaid") and root and h and h.Health>0
    end
    if not allowed() then notify("Finish battle or resume first."); return end
    if trainers.currentRoomName() then
        local nurse=at(world,"SharedRooms","Room(AniCenter)","Nurse","HumanoidRootPart")
        local root=rig()
        if #path==0 and nurse and (nurse.Position-root.Position).Magnitude<250 then
            player.Character:PivotTo(CFrame.lookAt(nurse.Position+nurse.CFrame.LookVector*5,nurse.Position))
        else notify("Leave the room before travelling.") end
        return
    end
    trainers.stop()
    opt.farm,opt.sideQuest,opt.fly,opt.collect=false,false,false,false
    halt()
    restoreMove()
    pcall(saveConfig)
    followMaps(path,dest,zone,true)
end
button(trainers.pawnPage,"Teleport to Pawn Shop","Shibuya only. Teleports into the shop next to the shopkeeper.",function()
    if player:GetAttribute("CurrentMap")~="Map2(Shibuya)" then notify("Go to Shibuya first."); return end
    if player:GetAttribute("InIndoorArea") and player:GetAttribute("CurrentRoom")~="Room(PawnShop)" then notify("Exit the building first."); return end
    travelTask(function()
        local function allowed()
            return active and not paused and not inBattle() and not player:GetAttribute("InRaid") and not player:GetAttribute("InCutscene")
        end
        local ok,message=trainers.pawnVisit(allowed)
        if trainers.pawn then trainers.pawn.opened=nil end
        if not ok then notify(message or "Pawn Shop teleport failed.") end
    end)
end)
function trainers.pawnNote(message)
    local p=trainers.pawn
    if p then p.message=message;if p.ui then pcall(function() p.ui:SetDesc(message) end) end end
    trainers.debug("PawnShop",message,message)
end
function trainers.pawnCall(remote,allowed,...)
    if not remote then return false,"Shop remote unavailable" end
    local args=table.pack(...)
    local done,ok,result=false,false,nil
    local thread=task.spawn(function() ok,result=pcall(remote.InvokeServer,remote,table.unpack(args,1,args.n));done=true end)
    trainers.pawn.request=thread
    local deadline=os.clock()+12
    while active and not done and os.clock()<deadline do
        if remote.Name~="PawnShop_Buy" and not allowed() then break end
        task.wait(.1)
    end
    trainers.pawn.request=nil
    if not done and type(task.cancel)=="function" then pcall(task.cancel,thread) end
    if not done then return false,"No reply; any pending purchase is blocked until reset" end
    return ok,result
end
function trainers.pawnWalk(position,arrived,allowed,seconds)
    local root,hum=rig()
    if not root or not hum then return false end
    local path=Paths:CreatePath({AgentRadius=2,AgentHeight=5,AgentCanJump=true,WaypointSpacing=4})
    local ok=pcall(function() path:ComputeAsync(root.Position,position) end)
    local points=ok and path.Status==Enum.PathStatus.Success and path:GetWaypoints() or {{Position=position}}
    path:Destroy()
    if #points>64 then return false end
    local deadline=os.clock()+seconds
    for index,point in ipairs(points) do
        local nextMove=0
        repeat
            if not allowed() then hum:MoveTo(root.Position);return false end
            if arrived() then hum:MoveTo(root.Position);return true end
            if index<#points and (root.Position-point.Position).Magnitude<3 then break end
            if hum.WalkSpeed>0 and not root.Anchored and os.clock()>=nextMove then
                nextMove=os.clock()+.5
                if point.Action==Enum.PathWaypointAction.Jump then hum.Jump=true end
                hum:MoveTo(point.Position)
            end
            task.wait(.1)
        until os.clock()>=deadline
        if os.clock()>=deadline then break end
    end
    hum:MoveTo(root.Position)
    return arrived()
end
function trainers.pawnRoomName()
    return trainers.currentRoomName()
end
function trainers.pawnInside()
    return player:GetAttribute("CurrentMap")=="Map2(Shibuya)" and player:GetAttribute("CurrentRoom")=="Room(PawnShop)" and player:GetAttribute("InIndoorArea")==true
end
function trainers.pawnPlace(position,lookAt)
    local root=rig()
    if not root or not player.Character then return false end
    local target=lookAt and Vector3.new(lookAt.X,position.Y,lookAt.Z) or (position+Vector3.new(0,0,1))
    player.Character:PivotTo(CFrame.lookAt(position,target))
    root.AssemblyLinearVelocity=Vector3.zero
    root.AssemblyAngularVelocity=Vector3.zero
    return true
end
function trainers.pawnLeave(allowed,seconds)
    if not allowed() or inBattle() or player:GetAttribute("InRaid") or player:GetAttribute("InCutscene") then return false end
    local name=trainers.pawnRoomName()
    -- Indoor lighting regions (including Christmas Cave) are not Rooms with door exits.
    if not name then return true end
    local m=currentMap()
    local room=at(m,"Rooms",name or "") or at(world,"SharedRooms",name or "")
    local exit=side.exit(room)
    local root=rig()
    if not exit or not root then return false end
    halt()
    local pos=Vector3.new(exit.Position.X,root.Position.Y,exit.Position.Z)
    if not trainers.pawnPlace(pos,root.Position+root.CFrame.LookVector*10) then return false end
    local deadline=os.clock()+(seconds or 15)
    repeat
        if not trainers.pawnRoomName() then return true end
        if not allowed() then return false end
        task.wait(.15)
    until os.clock()>=deadline
    return false
end
function trainers.pawnEnterGate(allowed)
    if not currentMap() or currentMap().Name~="Map2(Shibuya)" then return false,"Shibuya not loaded" end
    local trigger=side.door(currentMap(),"PawnShop")
    local root=rig()
    if not trigger then return false,"Pawn Shop entrance unavailable" end
    if not root then return false,"Character unavailable" end
    if trainers.pawnInside() then return true end
    trainers.pawnNote("Teleporting to the Pawn Shop entrance")
    halt()
    local pos=Vector3.new(trigger.Position.X,root.Position.Y,trigger.Position.Z)
    if not trainers.pawnPlace(pos,pos+trigger.CFrame.LookVector*10) then return false,"Teleport unavailable" end
    local deadline=os.clock()+20
    while os.clock()<deadline do
        if trainers.pawnInside() then return true end
        if not allowed() then return false,"Shop interrupted by a priority target" end
        task.wait(.15)
    end
    return false,"Pawn Shop indoor entry not confirmed"
end
function trainers.pawnApproach(allowed)
    local room=at(currentMap(),"Rooms","Room(PawnShop)")
    local npc
    for _,model in ipairs(room and room:GetDescendants() or {}) do
        if model:IsA("Model") and model:GetAttribute("PawnShopNPC") then npc=model;break end
    end
    local target=npc and npc:FindFirstChild("HumanoidRootPart")
    if not target then return false,"Pawn Shop NPC not loaded" end
    if not allowed() then return false,"Shop interrupted by a priority target" end
    trainers.pawnNote("Teleporting to the Pawn Shop NPC")
    if not trainers.pawnPlace(target.Position+target.CFrame.LookVector*2,target.Position) then return false,"Teleport unavailable" end
    task.wait(.3)
    return true
end
function trainers.pawnVisit(allowed)
    if trainers.pawnRoomName() and not trainers.pawnInside() then
        if not trainers.pawnLeave(allowed,15) then return false,"Exit the current room first" end
    end
    if not currentMap() or currentMap().Name~="Map2(Shibuya)" then
        trainers.pawnNote("Travelling to Shibuya before Pawn Shop")
        local route=mapPath("Map2(Shibuya)")
        if not route or not followMaps(route,"Map2(Shibuya)","Shibuya",false,allowed) then return false,"Shibuya travel not confirmed" end
    end
    if not trainers.pawnInside() then
        local ok,message=trainers.pawnEnterGate(allowed)
        if not ok then return false,message end
    end
    local ok,message=trainers.pawnApproach(allowed)
    if not ok then return false,message end
    if not allowed() then return false,"Shop interrupted by a priority target" end
    local open=at(game:GetService("ReplicatedStorage"),"PawnShop_Open")
    if open and open:IsA("BindableEvent") then open:Fire("open");trainers.pawn.opened=true end
    task.wait(.5)
    return true
end
function trainers.pawnFarmValid(home)
    return home and opt.farm and not trainers.on and opt.area==home.area
        and game.JobId==home.job and player.Character==home.character
end
function trainers.pawnSaveFarm()
    local p=trainers.pawn
    local m=currentMap()
    if p.farmReturn or not opt.farm or trainers.on or not m or not player.Character or trainers.pawnRoomName() then return end
    p.farmReturn={cf=player.Character:GetPivot(),map=m.Name,area=opt.area,job=game.JobId,character=player.Character}
end
function trainers.pawnRestoreFarm(priorityAllowed)
    local p=trainers.pawn
    local home=p and p.farmReturn
    if not home then return true end
    if not trainers.pawnFarmValid(home) then p.farmReturn=nil;return true end
    local function allowed()
        return active and not paused and trainers.pawnFarmValid(home) and not opt.fly
            and not inBattle() and not player:GetAttribute("InRaid") and not recovery.running and not trainers.raidDrop and priorityAllowed()
    end
    if not allowed() then return false end
    if trainers.pawnRoomName() and not trainers.pawnLeave(allowed,15) then return false end
    if not currentMap() or currentMap().Name~=home.map then
        trainers.pawnNote("Returning to farm map • "..home.map)
        local route=mapPath(home.map)
        if not route or not followMaps(route,home.map,"Saved farm position",false,allowed) then return false end
    end
    local deadline=os.clock()+15
    repeat
        if not allowed() then return false end
        local r,h=rig()
        if currentMap() and currentMap().Name==home.map and not trainers.pawnRoomName() and r and h and h.Health>0
            and h.WalkSpeed>0 and not r.Anchored and not player:GetAttribute("InCutscene") then
            halt()
            player.Character:PivotTo(home.cf)
            r.AssemblyLinearVelocity=Vector3.zero
            r.AssemblyAngularVelocity=Vector3.zero
            task.wait(.3)
            if allowed() and currentMap() and currentMap().Name==home.map and not trainers.pawnRoomName()
                and (player.Character:GetPivot().Position-home.cf.Position).Magnitude<6 then
                p.farmReturn=nil
                trainers.wild.session=nil
                trainers.weed,trainers.seaFarm=nil,nil
                anchor,bush,avoid,lockedArea=nil,nil,nil,nil
                trainers.pawnNote("Returned to saved farm position • resuming Wild Farm")
                return true
            end
        end
        task.wait(.15)
    until os.clock()>=deadline
    return false
end
function trainers.pawnResumeFarm()
    local p=trainers.pawn
    if not p or not p.farmReturn then return false end
    if not trainers.pawnFarmValid(p.farmReturn) then p.farmReturn=nil;return false end
    if p.busy or travelling or paused or inBattle() or player:GetAttribute("InRaid") or recovery.running or trainers.raidDrop or trainers.hopPending then return false end
    if (opt.coopRole=="Host" or opt.coopRole=="Member") and not trainers.coopGroupSettled(opt.coopRole,trainers.coopTargets(),Players) then return false end
    if (p.returnRetryAt or 0)>os.clock() then return true end
    travelTask(function()
        p.busy=true
        local ok,returned=pcall(trainers.pawnRestoreFarm,function()
            return not drops.watch() and not (opt.huntDabura and trainers.hunt.meteorPending())
                and not (opt.huntGiant and trainers.hunt.due and trainers.hunt.due<=os.time()+10)
        end)
        p.busy=false
        if not ok or not returned then
            p.returnRetryAt=os.clock()+5
            trainers.pawnNote("Farm return pending • retrying when priorities allow")
        else p.returnRetryAt=nil end
    end)
    return true
end
function trainers.pawnPurchase(priorityAllowed)
    local p=trainers.pawn
    if not p or p.busy or not opt.pawnAuto or #opt.pawnItems==0 or #opt.pawnRarities==0 then return end
    local now=world:GetServerTimeNow()
    if (tonumber(opt.pawnRetryAfter) or 0)>now or not trainers.pawnDue(opt.pawnDone,now) then return end
    local signature=table.concat(opt.pawnItems,",").."|"..table.concat(opt.pawnRarities,",").."|"..opt.pawnMode.."|"..opt.pawnQuantity.."|"..opt.pawnReserve
    local function allowed()
        return active and not paused and opt.pawnAuto and not inBattle() and not player:GetAttribute("InRaid") and not recovery.running and not trainers.raidDrop
            and ((opt.coopRole~="Host" and opt.coopRole~="Member") or trainers.coopGroupSettled(opt.coopRole,trainers.coopTargets(),Players))
            and signature==table.concat(opt.pawnItems,",").."|"..table.concat(opt.pawnRarities,",").."|"..opt.pawnMode.."|"..opt.pawnQuantity.."|"..opt.pawnReserve
            and priorityAllowed()
    end
    if not allowed() then return end
    p.busy=true
    local ok,reason=pcall(function()
        if not next(p.definitions) then error("Item catalog unavailable; no purchase sent") end
        if opt.pawnMode=="Visit Pawn Shop" then
            trainers.pawnSaveFarm()
            local arrived,message=trainers.pawnVisit(allowed)
            if not arrived then error(message) end
        end
        if not allowed() then return end
        local remotes=at(game:GetService("ReplicatedStorage"),"Remotes")
        local success,state=trainers.pawnCall(at(remotes,"PawnShopRemotes","PawnShop_Get"),allowed)
        if not success or type(state)~="table" or type(state.rare)~="table" or type(state.quick)~="table" then error(type(state)=="table" and tostring(state.message or "Pawn Shop stock unavailable") or "Pawn Shop stock unavailable") end
        if not allowed() then return end
        local gotInventory,inventory=trainers.pawnCall(at(remotes,"MenuRemotes","Menu_GetInventory"),allowed)
        if not gotInventory or type(inventory)~="table" then error("Inventory unavailable; no purchase sent") end
        local owned={}
        for _,item in ipairs(inventory) do if type(item)=="table" and type(item.id)=="string" then owned[item.id]=(owned[item.id] or 0)+(tonumber(item.quantity) or 0) end end
        now=tonumber(state.now) or world:GetServerTimeNow()
        for key,receipt in pairs(opt.pawnLedger) do if receipt.endsAt<now then opt.pawnLedger[key]=nil end end
        local plan=trainers.pawnPlan(state,opt,p.definitions,owned,player:GetAttribute("Money"),now)
        for _,item in ipairs(plan) do
            if not allowed() or world:GetServerTimeNow()>=item.endsAt then return end
            if (tonumber(player:GetAttribute("Money")) or 0)-item.price*item.quantity<opt.pawnReserve then error("Berry reserve reached") end
            local receipt=opt.pawnLedger[item.key] or {bought=0,endsAt=item.endsAt,pending=false}
            opt.pawnLedger[item.key]=receipt
            receipt.pending=true
            local saved=pcall(function()
                saveConfig()
                local stored=http:JSONDecode(readfile(file))
                assert(stored.pawnLedger and stored.pawnLedger[item.key] and stored.pawnLedger[item.key].pending==true,"Receipt read-back failed")
            end)
            if not saved then receipt.pending=false;error("Cannot verify saved purchase receipt; no purchase sent") end
            if not allowed() then receipt.pending=false;pcall(saveConfig);return end
            local answered,response=trainers.pawnCall(at(remotes,"PawnShopRemotes","PawnShop_Buy"),allowed,item.kind,item.id,item.quantity)
            if not active then return end
            if not answered or type(response)~="table" then error("Purchase reply unknown; item blocked until reset to prevent double buying") end
            receipt.pending=false
            if response.ok~=true then pcall(saveConfig);error(tostring(response.message or "Purchase rejected by server")) end
            receipt.bought=receipt.bought+item.quantity
            if not pcall(saveConfig) then receipt.pending=true;error("Bought item; receipt save failed, stopping purchases") end
            trainers.pawnNote("Bought "..p.definitions[item.id].name.." x"..item.quantity)
            task.wait(.5)
        end
        if not allowed() then return end
        for _,kind in ipairs({"rare","quick"}) do
            local section=state[kind]
            local endsAt=tonumber(section.endsAt)
            if not endsAt or endsAt<=now then error("Stock reset during check; retry later") end
            opt.pawnDone[kind]=endsAt
        end
        opt.pawnRetryAfter=0
        assert(pcall(saveConfig),"Could not persist shop rotation flags")
        trainers.pawnNote("Stock processed; waiting for next reset • no repeat buys after hopping")
    end)
    if not active then p.busy=false;return end
    if not ok then
        opt.pawnRetryAfter=world:GetServerTimeNow()+60
        pcall(saveConfig)
        trainers.pawnNote(tostring(reason):sub(1,220).." • retry later; bosses remain first")
    end
    if p.opened then
        local close=at(game:GetService("ReplicatedStorage"),"PawnShop_Open")
        if close then pcall(function() close:Fire("close") end) end
        p.opened=nil
    end
    pcall(function()
        if opt.pawnMode=="Visit Pawn Shop" and active and not paused and not inBattle() and not player:GetAttribute("InRaid") and player:GetAttribute("CurrentRoom")=="Room(PawnShop)" then
            trainers.pawnLeave(function() return active and not paused and not inBattle() and not player:GetAttribute("InRaid") end,15)
        end
    end)
    if p.farmReturn then
        local restored,result=pcall(trainers.pawnRestoreFarm,priorityAllowed)
        if not restored or not result then
            p.returnRetryAt=os.clock()+5
            trainers.pawnNote("Farm return pending • retrying when priorities allow")
        end
    end
    halt()
    p.busy=false
    if not allowed() then return "interrupted" end
end
function trainers.pawnPending(now)
    now=now or world:GetServerTimeNow()
    return opt.pawnAuto==true and type(opt.pawnItems)=="table" and #opt.pawnItems>0 and type(opt.pawnRarities)=="table" and #opt.pawnRarities>0 and trainers.pawnDue(opt.pawnDone or {},now)
end
function trainers.pawnIdle()
    if trainers.pawnResumeFarm() then return true end
    local p=trainers.pawn
    if not p or not opt.pawnAuto or p.busy or travelling or paused or recovery.running or trainers.hunt.busy or inBattle() or player:GetAttribute("InRaid") or trainers.raidDrop or trainers.hopPending then return false end
    if (opt.coopRole=="Host" or opt.coopRole=="Member") and not trainers.coopGroupSettled(opt.coopRole,trainers.coopTargets(),Players) then return false end
    if opt.huntGiant or opt.huntRaid or opt.huntNicholas or opt.huntKrampus or (opt.huntDabura and trainers.hunt.meteorPending()) or drops.watch() then return false end
    if not trainers.pawnDue(opt.pawnDone,world:GetServerTimeNow()) or (tonumber(opt.pawnRetryAfter) or 0)>world:GetServerTimeNow() or #opt.pawnItems==0 or #opt.pawnRarities==0 then return false end
    travelTask(function() trainers.pawnPurchase(function() return not drops.watch() and not opt.huntGiant and not opt.huntRaid and not opt.huntNicholas and not opt.huntKrampus and not (opt.huntDabura and trainers.hunt.meteorPending()) end) end)
    return true
end
function trainers.presentState()
    local state=trainers.presents
    if not state or state.job~=game.JobId then
        state={job=game.JobId,attempted=setmetatable({},{__mode="k"}),message="Ready • Death Note takes priority"}
        trainers.presents=state
    end
    return state
end
function trainers.presentNote(message)
    local state=trainers.presentState()
    state.message=message
    say("Presents • "..message)
end
function trainers.presentLanding(d,map,root,h)
    if not map or map.Name~="Map(Christmas)" then return end
    local pos=d.part.Position
    local params=RaycastParams.new()
    params.FilterDescendantsInstances={player.Character,d.obj}
    params.RespectCanCollide=true
    local function floor(result)
        return result and result.Normal.Y>=.8 and result.Instance.CanCollide
            and (result.Instance==world.Terrain or result.Instance:IsDescendantOf(map))
    end
    local lift=math.max(3,(tonumber(h.HipHeight) or 2)+root.Size.Y/2)+.5
    local half=math.max(1.25,root.Size.X/2,root.Size.Z/2)
    for _,offset in ipairs({Vector3.new(3,0,0),Vector3.new(-3,0,0),Vector3.new(0,0,3),Vector3.new(0,0,-3),Vector3.new(6,0,0),Vector3.new(-6,0,0),Vector3.new(0,0,6),Vector3.new(0,0,-6),Vector3.zero}) do
        local result=world:Raycast(pos+offset+Vector3.new(0,8,0),Vector3.new(0,-16,0),params)
        if floor(result) and math.abs(result.Position.Y-pos.Y)<=6 then
            local point=result.Position+Vector3.new(0,lift,0)
            if (point-pos).Magnitude<=d.input.MaxActivationDistance then
                local supported=true
                for _,corner in ipairs({Vector3.new(-half,0,-half),Vector3.new(-half,0,half),Vector3.new(half,0,-half),Vector3.new(half,0,half)}) do
                    local probe=world:Raycast(result.Position+corner+Vector3.new(0,2,0),Vector3.new(0,-4,0),params)
                    if not floor(probe) or math.abs(probe.Position.Y-result.Position.Y)>.75 then supported=false;break end
                end
                if supported and not world:Blockcast(CFrame.new(result.Position+Vector3.new(0,.5,0)),Vector3.new(half*2,.4,half*2),Vector3.new(0,math.max(6,lift*2),0),params) then
                    return point
                end
            end
        end
    end
end
function trainers.presentApproach(d,allowed)
    if not allowed() then return false end
    local root,h=rig()
    if not root or not h or h.Health<=0 or h.WalkSpeed<=0 or root.Anchored or trainers.currentRoomName() then return false end
    local pos=d.part.Position
    if (root.Position-pos).Magnitude>d.input.MaxActivationDistance or (root.Position-pos).Magnitude>6 then
        local map=currentMap()
        local point=trainers.presentLanding(d,map,root,h)
        if not point or not allowed() then return false end
        local previous=root.CFrame
        local movedRoot=root
        local face=Vector3.new(pos.X,point.Y,pos.Z)
        if (face-point).Magnitude<.1 then face=point+Vector3.new(0,0,-1) end
        halt()
        root.CFrame=CFrame.lookAt(point,face)
        root.AssemblyLinearVelocity=Vector3.zero
        task.wait(.4)
        root=rig()
        if root~=movedRoot or currentMap()~=map then return false end
        if root.Position.Y<point.Y-1 or (root.Position-point).Magnitude>3 then
            if not root.Anchored and not inBattle() and not player:GetAttribute("InCutscene") then
                root.CFrame=previous
                root.AssemblyLinearVelocity=Vector3.zero
            end
            trainers.presentNote("Gift landing moved or lost ground • retrying")
            return false
        end
    end
    root=rig()
    return allowed() and root and d.input.Parent~=nil and d.input.MaxActivationDistance>0
        and (root.Position-d.part.Position).Magnitude<=d.input.MaxActivationDistance
end
function trainers.presentRestore(priorityAllowed)
    local state=trainers.presentState()
    local home=state.home
    if not home then return true end
    if home.character~=player.Character or home.farm~=opt.farm or home.npc~=trainers.on or home.area~=opt.area then state.home=nil;return true end
    local function allowed()
        return active and not paused and not opt.fly and not inBattle() and not player:GetAttribute("InRaid")
            and not recovery.running and not trainers.raidDrop
            and ((opt.coopRole~="Host" and opt.coopRole~="Member") or trainers.coopGroupSettled(opt.coopRole,trainers.coopTargets(),Players))
            and priorityAllowed()
    end
    if not allowed() or trainers.currentRoomName() then return false end
    if not currentMap() or currentMap().Name~=home.map then
        trainers.presentNote("Returning to saved farming map")
        local route=mapPath(home.map)
        if not route or not followMaps(route,home.map,"Saved farm position",false,allowed) then return false end
    end
    local root,h=rig()
    if not allowed() or not root or not h or h.Health<=0 or h.WalkSpeed<=0 or root.Anchored or trainers.currentRoomName() then return false end
    player.Character:PivotTo(home.cf)
    root.AssemblyLinearVelocity=Vector3.zero
    task.wait(.3)
    if not allowed() or not currentMap() or currentMap().Name~=home.map or (player.Character:GetPivot().Position-home.cf.Position).Magnitude>=6 then return false end
    state.home=nil
    trainers.target=nil;trainers.nextAt=0;trainers.wild.session=nil
    trainers.weed,trainers.seaFarm=nil,nil
    anchor,bush,avoid,lockedArea=nil,nil,nil,nil
    trainers.presentNote("Pass finished • farming position restored")
    return true
end
function trainers.exitForGifts(allowed)
    local room=trainers.currentRoomName()
    if not room then return true end
    local name="Room("..side.room(room)..")"
    local door=side.exit(at(world,"SharedRooms",name) or at(currentMap(),"Rooms",name))
    if not door then return false end
    local untilAt=os.clock()+12
    while trainers.currentRoomName() or player:GetAttribute("InIndoorArea") do
        if not allowed() or os.clock()>untilAt or not door.Parent then return false end
        local root,h=rig()
        if root and h and h.Health>0 and h.WalkSpeed>0 and not root.Anchored and not player:GetAttribute("InCutscene") then
            side.approach(door,root,h,true)
        end
        task.wait(.5)
    end
    return true
end
function trainers.presentVisit(priorityAllowed)
    local state=trainers.presentState()
    if not opt.huntPresents or state.done then return "done" end
    if state.busy then return "interrupted" end
    local deadline=os.clock()+120
    local interrupted=false
    local collecting=false
    local function allowed()
        if not active or paused or not opt.huntPresents or opt.fly or inBattle() or player:GetAttribute("InRaid")
            or recovery.running or trainers.raidDrop or (collecting and (not ready() or player:GetAttribute("InCutscene") or player:GetAttribute("DialogueOpen")))
            or priorityAllowed()~=true then interrupted=true;return false end
        if opt.coopRole=="Host" or opt.coopRole=="Member" then
            if not trainers.coopGroupSettled(opt.coopRole,trainers.coopTargets(),Players) then interrupted=true;return false end
        end
        return os.clock()<deadline
    end
    if not allowed() then return "interrupted" end
    state.busy=true
    state.refresh=nil
    local scanned=false
    if not state.home and (opt.farm or trainers.on) and player.Character and currentMap() and not trainers.currentRoomName() then
        state.home={cf=player.Character:GetPivot(),map=currentMap().Name,character=player.Character,farm=opt.farm,npc=trainers.on,area=opt.area}
    end
    local ok,reason=pcall(function()
        if trainers.currentRoomName() and not trainers.exitForGifts(allowed) then trainers.presentNote("Leave room to collect gifts • hop on hold");return end
        trainers.presentNote("Travelling to Christmas Island • before bosses/raids")
        local route=mapPath("Map(Christmas)")
        if not route or not followMaps(route,"Map(Christmas)","Christmas Presents",false,allowed) then
            trainers.presentNote("Christmas route unavailable • retrying before hop");return
        end
        local folder,prepared
        local loadUntil=math.min(deadline,os.clock()+8)
        repeat
            if not allowed() then return end
            folder=at(currentMap(),"Present Spawn")
            local root,h=rig()
            if folder and #folder:GetChildren()>0 and root and h and h.Health>0 and h.WalkSpeed>0 and not root.Anchored
                and not player:GetAttribute("InCutscene") and not player:GetAttribute("DialogueOpen") and ready() then prepared=true;break end
            task.wait(.25)
        until os.clock()>=loadUntil
        if not prepared then trainers.presentNote("Present spots or movement not ready • retrying before hop");return end
        trainers.presentNote("Checking loaded gifts • settling availability")
        local settleUntil=math.min(deadline,os.clock()+2)
        repeat
            if not allowed() then return end
            task.wait(.25)
        until os.clock()>=settleUntil
        collecting=true
        local sent,confirmed=0,0
        local remaining=0
        for sweep=1,3 do
            remaining=0
            folder=at(currentMap(),"Present Spawn")
            if not folder or #folder:GetChildren()==0 then trainers.presentNote("Present spots unloaded • retrying before hop");return end
            for _,model in ipairs(folder:GetChildren()) do
                if not allowed() then return end
                if os.clock()<(drops.presentBlockedUntil or 0) then scanned=true;trainers.presentNote("Gift inventory full • pass ended");return end
                if model:IsA("Model") and model.Name=="Present" then
                    local input=model:FindFirstChildWhichIsA("ClickDetector")
                    local d=input and drops.inspect(input)
                    local tries=input and (state.attempted[input] or 0) or 0
                    if d and d.title=="Christmas Present" and tries<3 and sent<30 then
                        state.attempted[input]=tries+1
                        if trainers.presentApproach(d,allowed) then
                            if not allowed() then return end
                            trainers.presentNote("Collecting gift "..(sent+1))
                            local fired=pcall(fireclickdetector,input)
                            if fired then
                                sent+=1
                                local untilAt=math.min(deadline,os.clock()+2.5)
                                repeat
                                    if not allowed() then return end
                                    if not input.Parent or input.MaxActivationDistance<=0 or os.clock()<(drops.presentBlockedUntil or 0) then break end
                                    task.wait(.15)
                                until os.clock()>=untilAt
                                if input.Parent and input.MaxActivationDistance<=0 then confirmed+=1 end
                            end
                        end
                    end
                    if input and input.Parent and input.MaxActivationDistance>0 then remaining+=1 end
                end
            end
            if remaining==0 or sent>=30 then break end
            if sweep<3 then
                trainers.presentNote("Retrying "..remaining.." remaining gifts • "..sweep.."/3")
                task.wait(.5)
            end
        end
        scanned=remaining==0
        trainers.presentNote((scanned and "Pass finished" or "Retry before hop").." • "..sent.." attempts, "..confirmed.." confirmed • "..remaining.." still enabled • no spawn waiting")
    end)
    state.busy=nil
    if not ok then trainers.presentNote("Pass error • retrying: "..tostring(reason):sub(1,120)) end
    if interrupted then trainers.presentNote("Interrupted • higher priority or paused; remaining gifts saved");return "interrupted" end
    if not ok or not scanned or state.refresh then
        table.clear(state.attempted)
        state.retryAt=os.clock()+10
        return "retry"
    end
    state.done=true
    state.retryAt=nil
    return "done"
end
function trainers.presentIdle()
    local state=trainers.presentState()
    if (not opt.huntPresents and not state.home) or paused or not active or travelling or inBattle() or player:GetAttribute("InRaid")
        or player:GetAttribute("InCutscene") or player:GetAttribute("DialogueOpen")
        or trainers.hunt.busy or trainers.hunt.session or recovery.running or recovery.pending or trainers.raidDrop or trainers.hopPending then return false end
    if (opt.coopRole=="Host" or opt.coopRole=="Member") and not trainers.coopGroupSettled(opt.coopRole,trainers.coopTargets(),Players) then return false end
    local function allowed()
        if drops.watch()=="Note" then return false end
        local loot=trainers.eventLoot
        return not (loot and loot.boss=="Death Note" and (trainers.eventFight or os.clock()<(trainers.eventUntil or 0)))
    end
    if not allowed() then return false end
    local function canRestore()
        return not drops.watch() and not opt.huntGiant and not opt.huntRaid and not opt.huntNicholas and not opt.huntKrampus
            and not (opt.huntDabura and trainers.hunt.meteorPending())
    end
    if state.done and not state.home then return false end
    if (state.done or not opt.huntPresents) and not canRestore() then return false end
    if os.clock()<(state.retryAt or 0) then return state.home~=nil and state.done==true end
    travelTask(function()
        if trainers.presentVisit(allowed)~="done" and not state.done then return end
        if state.home and canRestore() then
            local ok,restored=pcall(trainers.presentRestore,canRestore)
            if not ok or not restored then state.retryAt=os.clock()+5;trainers.presentNote("Farm return pending • retrying after higher priorities") end
        end
    end)
    return true
end
function trainers.pawnBulkItems(current,rarities,definitions,selectAll)
    local selected={}
    for _,id in ipairs(current) do
        local item=definitions[id]
        if item and not table.find(rarities,item.rarity) then selected[id]=true end
    end
    if selectAll then
        for id,item in pairs(definitions) do
            if table.find(rarities,item.rarity) then selected[id]=true end
        end
    end
    local result={}
    for id in pairs(selected) do table.insert(result,id) end
    table.sort(result)
    return result
end
function trainers.pawnSetup()
    local p={definitions={},labels={},byLabel={}}
    trainers.pawn=p
    local ok,definitions=pcall(function() return require(game:GetService("ReplicatedStorage").Data.AnimonData).Items end)
    if ok and type(definitions)=="table" then
        for id,item in pairs(definitions) do
            if type(id)=="string" and type(item)=="table" and type(item.name)=="string" and table.find({"common","uncommon","rare","epic","legendary"},item.rarity) then
                local label="["..item.rarity.."] "..item.name.." ("..id..")"
                p.definitions[id]={name=item.name,rarity=item.rarity,label=label}
                p.byLabel[label]=id
                table.insert(p.labels,label)
            end
        end
    end
    table.sort(p.labels)
    p.ui=trainers.statusChannel("shop",opt.pawnAuto and "Enabled • waiting for bosses/events to finish; processed stock waits for reset" or "Disabled • selected purchases only; Deals are never sold")
    toggle(trainers.pawnPage,"Auto Buy Pawn Shop","pawnAuto","Only after enabled bosses/events are unavailable, before Auto Hop. Purchases cost Berry.")
    trainers.pawnPage:Dropdown({Title="Pawn Shop Buy Mode",Values={"Remote","Visit Pawn Shop"},Value=opt.pawnMode,Multi=false,Callback=function(value)
        local mode=type(value)=="table" and value[1] or value
        if (mode=="Remote" or mode=="Visit Pawn Shop") and mode~=opt.pawnMode then opt.pawnMode=mode;opt.pawnRetryAfter=0;pcall(saveConfig) end
    end})
    local picker
    local function refresh()
        if not picker then return end
        local values,selected={"Select All","Deselect All"},{}
        for _,label in ipairs(p.labels) do
            local id=p.byLabel[label]
            if table.find(opt.pawnRarities,p.definitions[id].rarity) then
                table.insert(values,label)
                if table.find(opt.pawnItems,id) then table.insert(selected,label) end
            end
        end
        p.refreshing=true;picker:Refresh(values);picker:Select(selected);p.refreshing=nil
    end
    trainers.pawnPage:Dropdown({Title="Pawn Item Rarities",Values={"common","uncommon","rare","epic","legendary"},Value=table.clone(opt.pawnRarities),Multi=true,AllowNone=true,Callback=function(value)
        local selected={}
        for _,rarity in ipairs({"common","uncommon","rare","epic","legendary"}) do if type(value)=="table" and (table.find(value,rarity) or value[rarity]==true) then table.insert(selected,rarity) end end
        opt.pawnRarities=selected;refresh();pcall(saveConfig)
    end})
    picker=trainers.pawnPage:Dropdown({Title="Pawn Items To Buy",Desc="Select All / Deselect All affects the selected rarities only. Hidden selections are kept. Empty = buy nothing.",Values={},Value={},Multi=true,AllowNone=true,Callback=function(value)
        if p.refreshing then return end
        local all=type(value)=="table" and (table.find(value,"Select All") or value["Select All"]==true)
        local none=type(value)=="table" and (table.find(value,"Deselect All") or value["Deselect All"]==true)
        if all or none then
            opt.pawnItems=trainers.pawnBulkItems(opt.pawnItems,opt.pawnRarities,p.definitions,not none)
            refresh();pcall(saveConfig)
            return
        end
        local selected={}
        for _,id in ipairs(opt.pawnItems) do local item=p.definitions[id];if item and not table.find(opt.pawnRarities,item.rarity) then table.insert(selected,id) end end
        for label,id in pairs(p.byLabel) do if type(value)=="table" and (table.find(value,label) or value[label]==true) and table.find(opt.pawnRarities,p.definitions[id].rarity) then table.insert(selected,id) end end
        table.sort(selected);opt.pawnItems=selected;pcall(saveConfig)
    end})
    refresh()
    slider(trainers.pawnPage,"Pawn Quantity Per Item / Reset","pawnQuantity",1,99)
    trainers.pawnPage:Input({Title="Pawn Keep Berry",Value=tostring(opt.pawnReserve),Placeholder="0",Callback=function(value)
        local reserve=tonumber(value)
        if reserve and reserve==reserve and reserve>=0 and reserve<1e12 then opt.pawnReserve=math.floor(reserve);pcall(saveConfig) else notify("Enter a nonnegative Berry reserve") end
    end})
end
trainers.pawnSetup()
button(travelPage,"Teleport to AniCenter","Route 1 leads to Timber Town. Stops farming, quests, flight and collection.",function()
    travelTask(travelHeal)
end)
local dance={on=false,played=false,nextStart=0,notes={},frame=0}
function dance.machine()
    local cabinet=at(currentMap(),"Ani-Dance On")
    return cabinet and cabinet:FindFirstChild("AniDanceStart",true)
end
function dance.travel()
    if inBattle() or player:GetAttribute("InRaid") then notify("Finish battle first."); return end
    local map=currentMap()
    if not map then return end
    local gate=at(map,"ToShibuyaMall")
    if not gate and not dance.machine() then notify("Go to Shibuya or Shibuya Mall first."); return end
    local root,h=rig()
    if not root or not h or h.Health<=0 or root.Anchored then return end
    halt()
    trainers.stop()
    opt.farm,opt.sideQuest,opt.fly,opt.collect=false,false,false,false
    restoreMove()
    if gate then player.Character:PivotTo(gate.CFrame*CFrame.new(0,2,0)) end
    local deadline=os.clock()+25
    repeat
        if not active or paused or inBattle() then return end
        root,h=rig()
        local detector=dance.machine()
        if detector and root and not root.Anchored and not player:GetAttribute("InCutscene") then
            local t=detector.Parent.Position
            local pos=Vector3.new(13,6.6,t.Z)
            player.Character:PivotTo(CFrame.lookAt(pos,Vector3.new(t.X,pos.Y,t.Z)))
            root.AssemblyLinearVelocity=Vector3.zero
            notify("Arrived at AniDance")
            return
        end
        task.wait(.3)
    until os.clock()>deadline
    notify("AniDance machine not loaded")
end
local function dancePress(btn)
    local pos=clickable(btn)
    if not pos or not virtual or not supported then return false end
    return trainers.press(pos,0,"AniDance",true)
end
function dance.tick()
    if not dance.on or not ready() or inBattle() then return end
    local screen=at(pg,"AniDance_Ui")
    local f=at(screen,"Field")
    local now=os.clock()
    if not visible(f) then
        if now<dance.nextStart then return end
        dance.nextStart=now+4
        local d=dance.machine()
        local root=rig()
        if root and d then
            local dist=(root.Position-d.Parent.Position).Magnitude
            if dist<=d.MaxActivationDistance then
                fireclickdetector(d)
            elseif dance.played and dist<45 and not root.Anchored then
                dance.played=false
                task.spawn(dance.travel)
            end
        end
        return
    end
    dance.played=true
    if usable(at(f,"Start")) then
        if now>=dance.nextStart then
            dance.nextStart=now+2
            table.clear(dance.notes)
            dancePress(f.Start)
        end
        return
    end
    local dt=math.clamp(now-(dance.frame or now-1/60),1/240,.05)
    dance.frame=now
    local pressed={}
    for i=1,24 do
        local note=at(f,"Note"..i)
        if not note or not note.Visible then dance.notes[i]=nil; continue end
        local center=note.AbsolutePosition+note.AbsoluteSize/2
        local last=dance.notes[i]
        local best,lane,dy=math.huge,nil,0
        for j=1,4 do
            local target=at(f,"Target"..j)
            if target then
                local delta=center-target.AbsolutePosition-target.AbsoluteSize/2
                if math.abs(delta.X)<best then best,lane,dy=math.abs(delta.X),j,delta.Y end
            end
        end
        if not lane then continue end
        local target=f["Target"..lane]
        local scale=math.max(1,target.AbsoluteSize.Y)
        if last and (last.lane~=lane or last.note~=note or dy<last.y-3 or now-last.time>.25) then last=nil end
        local hit=last and last.hit or false
        local speed=last and last.speed or 0
        if last and dy>last.y and now>last.time then
            local sample=(dy-last.y)/(now-last.time)
            speed=speed>0 and .6*speed+.4*sample or sample
        end
        local lead=math.clamp(speed*dt*.7,3,math.max(10,scale*.32))
        local crossed=last and last.y<0 and dy>=0
        local due=dy>=-lead and dy<=math.max(10,scale*.22)
        if best<math.max(15,target.AbsoluteSize.X*.5) and not hit and not pressed[lane]
            and (due or (crossed and dy<math.max(45,scale*.65))) then
            local tap=at(f,"Tap"..lane)
            if usable(tap) then
                hit=dancePress(tap)
            else
                local key=Enum.KeyCode[({ "A","S","W","D" })[lane]]
                if supported and virtual and not UIS:IsKeyDown(key) then
                    virtual:SendKey(true,key,false)
                    task.delay(.016,function() pcall(function() virtual:SendKey(false,key,false) end) end)
                    hit=true
                end
            end
        end
        if hit and not (last and last.hit) then pressed[lane]=true end
        dance.notes[i]={y=dy,hit=hit,lane=lane,note=note,time=now,speed=speed}
    end
end
button(arcade,"Teleport to AniDance","Available from Shibuya or Shibuya Mall.",dance.travel)
switches.dance={value=false}
switches.dance.ui=arcade:Toggle({Title="Auto AniDance",Desc="Start and play each round. May spend Berry.",Value=false,Callback=function(v)
    switches.dance.value=v
    dance.on=v
    dance.played=false
    if v then halt() end
end})
connect(Run.RenderStepped,function()
    if not active or not dance.on then return end
    local ok,err=pcall(dance.tick)
    if not ok then dance.on=false; warn(tostring(err)); notify("AniDance stopped after an error") end
end)
local karoo={on=false,nextStart=0,tracks={},jumpAt=0}
local function karooMachine()
    local root=rig()
    local games=at(currentMap(),"ArcadeGames")
    local best,nearest=nil,math.huge
    if root and games then
        for _,machine in ipairs(games:GetChildren()) do
            if machine.Name=="KarooRun" then
                local prompt=machine:FindFirstChildWhichIsA("ProximityPrompt",true)
                if prompt and prompt.Enabled and prompt.Parent:IsA("BasePart") then
                    local dist=(root.Position-prompt.Parent.Position).Magnitude
                    if dist<nearest then best,nearest=prompt,dist end
                end
            end
        end
    end
    return best,nearest
end
local function karooTravel()
    if inBattle() or player:GetAttribute("InRaid") then notify("Finish battle first."); return end
    local gate=at(currentMap(),"ToShibuyaMall")
    if not gate and not karooMachine() then notify("Go to Shibuya or Shibuya Mall first."); return end
    local root=rig()
    if not root or root.Anchored then return end
    trainers.stop()
    opt.farm,opt.fly,opt.sideQuest,opt.collect=false,false,false,false
    halt()
    restoreMove()
    if gate then player.Character:PivotTo(gate.CFrame*CFrame.new(0,2,0)) end
    local deadline=os.clock()+25
    repeat
        if not active or paused or inBattle() then return end
        local q=karooMachine()
        root=rig()
        if q and root and not root.Anchored and not player:GetAttribute("InCutscene") then
            local t=q.Parent.Position
            player.Character:PivotTo(CFrame.lookAt(t+Vector3.new(0,0,3),t))
            root.AssemblyLinearVelocity=Vector3.zero
            notify("Arrived at Karoo Run")
            return
        end
        task.wait(.3)
    until os.clock()>deadline
    notify("Karoo Run machine not found")
end
function karoo.tick()
    if not ready() or inBattle() or not supported or not virtual then return end
    local now=os.clock()
    local ui=at(pg,"MiniGames","KarooRun_Ui")
    if not visible(ui) then
        if now<karoo.nextStart or visible(at(pg,"AniDance_Ui")) then return end
        karoo.nextStart=now+3
        local q,dist=karooMachine()
        if q and dist<=q.MaxActivationDistance and not UIS:IsKeyDown(Enum.KeyCode.E) then
            virtual:SendKey(true,Enum.KeyCode.E,false)
            task.delay(math.max(.08,q.HoldDuration+.04),function() virtual:SendKey(false,Enum.KeyCode.E,false) end)
        end
        return
    end
    local start=at(ui,"Main","Side","Start")
    local sprites=at(ui,"Main","Board","Sprites")
    local bird=at(sprites,"Karoo")
    if not bird then return end
    if usable(start) then
        if now>=karoo.nextStart then
            karoo.nextStart=now+2
            table.clear(karoo.tracks)
            karoo.ground=bird.AbsolutePosition.Y
            dancePress(start)
        end
        return
    end
    local y=bird.AbsolutePosition.Y
    karoo.ground=math.max(karoo.ground or y,y)
    local center=bird.AbsolutePosition.X+bird.AbsoluteSize.X*.5
    for i=1,8 do
        local o=at(sprites,"Obstacle"..i)
        if not o or not o.Visible then karoo.tracks[i]=nil; continue end
        local x=o.AbsolutePosition.X+o.AbsoluteSize.X*.5
        local track=karoo.tracks[i]
        if not track or x>track.x+5 then
            karoo.tracks[i]={x=x,time=now,firstX=x,firstTime=now}
        elseif now-track.time>=.045 and x<track.x then
            local speed=(track.firstX-x)/(now-track.firstTime)
            if track.speed then speed=math.clamp(speed,track.speed*.85,track.speed*1.15) end
            track.speed=track.speed and track.speed*.75+speed*.25 or speed
            track.x,track.time=x,now
        end
        if track and track==karoo.tracks[i] and track.speed and not track.jumped and x>center
            and (x-center)/track.speed<=.285 and now-karoo.jumpAt>.39
            and y>=karoo.ground-6 and not UIS:IsKeyDown(Enum.KeyCode.Space) then
            virtual:SendKey(true,Enum.KeyCode.Space,false)
            task.delay(.20,function() virtual:SendKey(false,Enum.KeyCode.Space,false) end)
            karoo.jumpAt,track.jumped=now,true
        end
    end
end
button(arcade,"Teleport to Karoo Run","Available from Shibuya or Shibuya Mall.",karooTravel)
switches.karoo={value=false}
switches.karoo.ui=arcade:Toggle({Title="Auto Karoo Run",Desc="Stand near the machine to play repeatedly. May spend Berry.",Value=false,Callback=function(v)
    switches.karoo.value=v
    karoo.on=v
    karoo.ground=nil
    table.clear(karoo.tracks)
    if v then halt() end
end})
connect(Run.RenderStepped,function()
    if not active or not karoo.on then return end
    local ok,err=pcall(karoo.tick)
    if not ok then karoo.on=false; warn(tostring(err)); notify("Karoo Run stopped after an error") end
end)
function trainers.autoDiveTick()
    local s=trainers.submarine
    local now=os.clock()
    local lab="Map3(SubmarineLab)"
    if not opt.autoDiving or paused or not active then
        s.board,s.launch,s.arriving,s.jumpCount=nil,nil,nil,nil
        return false
    end
    if s.launch or s.board then
        local ui=pg:FindFirstChild("SubmarineDive_Ui",true)
        if ui and ui:IsA("ScreenGui") and ui.Enabled then
            s.board,s.launch,s.data=nil,nil,nil
            trainers.refreshDiving(true)
            trainers.submarineStatus("Dive active • play manually, F8 when finished")
            pause()
            return true
        end
    end
    if s.board then
        if player:GetAttribute("CurrentMap")~=lab or inBattle() then s.board,s.launch=nil,nil;return false end
        if now>s.board then
            s.board,s.launch=nil,nil
            trainers.refreshDiving(true)
            trainers.submarineStatus("Check the dive prompt in Submarine Lab")
            pause()
            return true
        end
        if now>=(s.inputAt or 0) and ready() then
            local box=at(mainUI("ConfirmBox_Ui"),"Box")
            local bubble=at(pg,"World","DialogueBubble","Bubble")
            if visible(box) then
                local q=box:FindFirstChild("Question",true)
                local function freePrompt()
                    if not visible(q) or not q:IsA("TextLabel") then return false end
                    local text=q.Text:lower()
                    return text=="want to take a trip in the submarine?" or text=="dive?" or text=="start diving?" or text=="start a free dive?"
                end
                if freePrompt() and not s.launch then click(at(box,"YesButton"),freePrompt) end
            elseif visible(bubble) then
                local line=bubble:FindFirstChild("DialogueText",true)
                local yes=bubble.Parent:FindFirstChild("YesButton",true)
                local function trip()
                    return opt.autoDiving and not paused and not s.launch and visible(line) and line.Text=="Want to take a trip in the submarine?"
                end
                if usable(yes) and trip() then click(yes,trip) else trainers.continueText(bubble) end
            end
            s.inputAt=now+.65
        end
        return true
    end
    if now<(s.retryAt or 0) then return s.arriving==true end
    s.arriving=nil
    if travelling or opt.fly or recovery.running or recovery.pending
        or trainers.hunt.busy or trainers.hunt.session or trainers.hopPending or trainers.raidDrop
        or (trainers.pawn and trainers.pawn.busy) or inBattle() or player:GetAttribute("InRaid")
        or player:GetAttribute("DialogueOpen") or player:GetAttribute("InCutscene") or not ready()
        or not player:GetAttribute("SubLabBeaten") then return false end
    if not s.data or trainers.divingRemaining(s.data,0)~=0 or now-s.fetchedAt>65 then return false end
    local root,h=rig()
    if not root or not h or h.Health<=0 or root.Anchored or not currentMap() then return false end
    if player:GetAttribute("CurrentMap")~=lab then
        s.retryAt=now+60
        trainers.submarineGo(true)
        return s.running==true
    end
    if s.request or now-s.fetchedAt>8 then
        if not s.request then trainers.refreshDiving(true);s.retryAt=now+2;s.arriving=true end
        return true
    end
    if player.Character:GetAttribute("Surfing") then
        if now<(s.jumpAt or 0) then return true end
        if (s.jumpCount or 0)>=3 or not supported or not virtual then
            trainers.submarineStatus("Jump ashore, then resume with F8")
            pause()
            return true
        end
        s.jumpCount=(s.jumpCount or 0)+1
        s.jumpAt=now+2
        trainers.submarineStatus("Jumping ashore")
        virtual:SendKey(true,Enum.KeyCode.Space,false)
        task.delay(.18,function() virtual:SendKey(false,Enum.KeyCode.Space,false) end)
        return true
    end
    s.jumpCount=nil
    local npc=at(currentMap(),"NPCs","Quests","SubLabLady")
    local part=at(npc,"HumanoidRootPart")
    local detector=npc and npc:FindFirstChildWhichIsA("ClickDetector",true)
    if not part or not detector or detector.MaxActivationDistance<=0 then
        trainers.submarineStatus("Waiting for the dive NPC")
        s.retryAt=now+3
        return true
    end
    halt()
    if (root.Position-part.Position).Magnitude>math.min(7,detector.MaxActivationDistance) then
        if now<(s.approachAt or 0) then return true end
        s.approachAt=now+2
        player.Character:PivotTo(part.CFrame*CFrame.new(0,0,-4)*CFrame.Angles(0,math.pi,0))
        return true
    end
    s.board,s.retryAt=now+35,now+90
    trainers.submarineStatus("Starting free dive")
    pcall(fireclickdetector,detector)
    return true
end
function trainers.submarineGo(auto)
    auto=auto==true
    local s=trainers.submarine
    if travelling or s.running or recovery.running or trainers.hunt.busy or trainers.hopPending then notify("Finish or cancel the current travel first.");return end
    if inBattle() or player:GetAttribute("InRaid") then notify("Finish battle before travelling.");return end
    local root,h=rig()
    if not root or not h or h.Health<=0 or root.Anchored or player:GetAttribute("InCutscene") then notify("Wait for the character to be ready.");return end
    local dest="Map3(SubmarineLab)"
    local path=mapPath(dest)
    if not path then notify("No route to Submarine Lab from here.");return end
    if player:GetAttribute("CurrentMap")==dest then trainers.submarineStatus("Already at Submarine Lab");trainers.refreshDiving(true);return end
    if paused then pause() end
    s.serial+=1
    local token=s.serial
    s.running=true
    local wasFlying=opt.fly
    opt.fly=false
    if trainers.cancelHop then trainers.cancelHop(true) end
    trainers.submarineStatus("Travelling to Dawn Island first")
    travelTask(function()
        local ok,result=pcall(followMaps,path,dest,"Submarine Lab",false,function() return s.serial==token and (not auto or opt.autoDiving and not paused) end)
        s.running,s.drive=nil,nil
        trainers.stopSurfDrive()
        opt.fly=wasFlying
        if active then
            if auto then
                s.arriving=ok and result==true
                s.data=nil
                s.retryAt=os.clock()+(ok and result==true and 3 or 60)
                trainers.refreshDiving(true)
                trainers.submarineStatus(ok and result==true and "Checking free dive in lab" or "Auto Diving travel interrupted")
                return
            end
            if not paused then pause() end
            if ok and result==true and player:GetAttribute("CurrentMap")==dest then
                trainers.submarineStatus("Arrived at Submarine Lab • F8 resumes automation")
                trainers.refreshDiving(true)
            elseif not ok then
                warn(tostring(result))
                trainers.submarineStatus("Travel interrupted • retry when ready")
            else
                trainers.submarineStatus("Travel stopped • retry when ready")
            end
        end
    end)
end
do
    local s=trainers.submarine
    button(s.page,"Teleport to Submarine","Dawn Island → hover in front of gate → Surf → Submarine Lab. F8 resumes automation.",trainers.submarineGo)
    button(s.page,"Cancel Submarine Travel","Stop the route and pause automation.",function()
        if not s.running and not s.leg then return end
        s.serial+=1
        s.drive=nil
        trainers.stopSurfDrive()
        if not paused then pause() end
        trainers.submarineStatus("Travel cancelled")
    end)
    s.travelUI=s.page:Paragraph({Title="Travel status",Desc=s.message})
    s.divingUI=s.page:Paragraph({Title="Diving cooldown",Desc="Checking free dive cooldown"})
    toggle(s.page,"Auto Diving","autoDiving","Travel and start the free dive when charged. Play the dive manually. F8 resumes automation.")
    local dialogueEvent=at(game:GetService("ReplicatedStorage"),"Remotes","QuestRemotes","Quest_Dialogue")
    if dialogueEvent then connect(dialogueEvent.OnClientEvent,function(action)
        if action=="sublab_dive" and s.board then
            s.launch,s.board,s.data=true,os.clock()+55,nil
            s.refreshAt=os.clock()+15
            trainers.submarineStatus("Waiting for dive screen")
        end
    end) end
    button(s.page,"Refresh Diving Cooldown","Refresh the server's remaining free dive time.",function() trainers.refreshDiving(true) end)
end
-- Travel is independent of the encounter models streamed into this client.
local destinations={
    ["Route 1"]="Map1(TimberTown)",
    ["Sukuna Cave"]="Map1(Route1Cave)",
    ["Tunnel"]="Map2(Tunnel)",
    ["Shibuya"]="Map2(Shibuya)",
    ["Shibuya Mall"]="Map2(ShibuyaMall)",
    ["Shibuya Station"]="Map2(ShibuyaStation)",
    ["Shibuya Sewers"]="Map2(DevilsSewer)",
    ["Dawn Island"]="Map3(DawnIsland)",
    ["Marine Ford"]="Map4(MarineOutpost)",
    ["Christmas Island"]="Map(Christmas)",
    ["Submarine Lab"]="Map3(SubmarineLab)",
}
for name,definition in pairs(trainers.marineLocations) do destinations[name]=definition.map end
function trainers.travelMarine(name)
    local definition=trainers.marineLocations[name]
    if not definition then return false end
    if travelling or inBattle() or player:GetAttribute("InRaid") then notify("Finish the current action first."); return true end
    local function allowed() return active and not paused and not inBattle() and not player:GetAttribute("InRaid") end
    trainers.stop()
    opt.farm,opt.sideQuest,opt.fly=false,false,false
    halt();restoreMove()
    travelTask(function()
        local cur=trainers.currentRoomName()
        if cur and side.room(cur)~=side.room(definition.room) then
            local exit=side.exit(at(world,"SharedRooms",cur) or at(currentMap(),"Rooms",cur))
            if not exit then say("Travel • leave "..cur.." first");return end
            player.Character:PivotTo(exit.CFrame+Vector3.new(0,2,0))
            local untilAt=os.clock()+25
            repeat task.wait(.25) until not allowed() or not trainers.currentRoomName() or os.clock()>untilAt
            if trainers.currentRoomName() or not allowed() then say("Travel • room exit not confirmed");return end
        end
        local route=mapPath(definition.map)
        if not route or not followMaps(route,definition.map,name,false,allowed) then say("Travel • cannot reach "..name);return end
        if not allowed() then return end
        local map=currentMap()
        local root,h=rig()
        if not map or map.Name~=definition.map or not root or not h then return end
        local target
        if definition.room then
            if side.room(trainers.currentRoomName())==side.room(definition.room) then say("At "..name);return end
            target=side.door(map,definition.room)
        elseif definition.gate then target=at(map,table.unpack(definition.gate)) end
        if not target and not definition.room and not definition.gate then
            for _,marker in ipairs(definition.markers or {}) do
                local v=map:FindFirstChild(marker,true)
                if v and not v:FindFirstAncestor("BattleScenes") then
                    target=v:IsA("BasePart") and v or v:FindFirstChildWhichIsA("BasePart",true)
                    if target then break end
                end
            end
        end
        if not target then
            if not definition.room and not definition.gate and not definition.markers then say("Arrived • "..name);return end
            trainers.debug("Travel",name,"Map loaded; entrance or ground marker not streamed for "..name,true)
            return
        end
        if definition.room or definition.gate then
            root.CFrame=target.CFrame+Vector3.new(0,2,0)
            h:MoveTo(target.Position)
            local untilAt=os.clock()+35
            repeat
                task.wait(.25)
                if not allowed() then return end
                root,h=rig()
                local arrival=definition.arrival and map:FindFirstChild(definition.arrival,true)
                if definition.room and side.room(trainers.currentRoomName())==side.room(definition.room)
                    or arrival and root and arrival:IsA("BasePart") and (root.Position-arrival.Position).Magnitude<22 then
                    say("Arrived • "..name);return
                end
            until os.clock()>untilAt
            trainers.debug("Travel",name,"Entrance did not confirm; check story unlock for "..name,true)
            return
        end
        local params=RaycastParams.new()
        params.FilterDescendantsInstances={player.Character}
        params.RespectCanCollide=true
        local hit=world:Raycast(target.Position+Vector3.new(0,6,0),Vector3.new(0,-30,0),params)
        if not hit or hit.Normal.Y<.6 then say("Travel • no walkable ground at "..name);return end
        player.Character:PivotTo(CFrame.new(hit.Position+Vector3.new(0,4,0)))
        root.AssemblyLinearVelocity=Vector3.zero
        root.AssemblyAngularVelocity=Vector3.zero
        say("Arrived • "..name)
    end)
    pcall(saveConfig)
    return true
end
function trainers.openNativePanel(name,label)
    if inBattle() or travelling or player:GetAttribute("InCutscene") then notify("Finish the current action first.");return end
    local event=game:GetService("ReplicatedStorage"):FindFirstChild(name)
    if event and event:IsA("BindableEvent") then event:Fire()
    else notify(label.." is not ready yet.") end
end
button(travelPage,"Open AniPortal","Open native global raid and world event tracking.",function() trainers.openNativePanel("AniPortal_Open","AniPortal") end)
button(travelPage,"Open Wonder Trading","Open native trading. Choose the mode and confirm trades yourself.",function() trainers.openNativePanel("WonderTrade_Open","Wonder Trading") end)
button(travelPage,"Open Shiny Hunter","Open native Shiny Hunter and gifting options.",function() trainers.openNativePanel("ToggleShinyHunterUI","Shiny Hunter") end)

local routeOptions={}
for name in pairs(destinations) do table.insert(routeOptions,name) end
table.sort(routeOptions)
local routeDestination=destinations[opt.zone] and opt.zone or "Route 1"
travelPage:Dropdown({Title="Destination",Values=routeOptions,Value=routeDestination,Multi=false,Callback=function(v)
    routeDestination=type(v)=="table" and v[1] or v
end})
button(travelPage,"Teleport to Area","Wait for each map to load before continuing.",function()
    if trainers.marineLocations[routeDestination] then trainers.travelMarine(routeDestination);return end
    if routeDestination=="Submarine Lab" then trainers.submarineGo();return end
    if travelling then notify("Travelling"); return end
    if inBattle() or player:GetAttribute("InRaid") then notify("Finish battle before travelling."); return end
    local root,h=rig()
    if not root or not h or h.Health<=0 or root.Anchored then notify("Character cannot move yet."); return end
    local map=currentMap()
    local marker
    if map and map.Name==destinations[routeDestination] then
        local triggers=map:FindFirstChild("Triggers")
        marker=triggers and triggers:FindFirstChild("AreaTrigger("..tostring(routeDestination)..")")
        if not marker then
            local wanted=tostring(routeDestination):lower():gsub("%W","")
            for _,section in ipairs(map:GetChildren()) do
                if section.Name:match("^Section%(") and section.Name:lower():gsub("%W",""):find(wanted,1,true) then
                    local wild=section:FindFirstChild("WildEncounters")
                    marker=wild and wild:FindFirstChildWhichIsA("BasePart",true)
                    if marker then break end
                end
            end
        end
        if not marker then
            if map.Name==destinations[routeDestination] then
                local wild=map:FindFirstChild("WildEncounters")
                local nearest=math.huge
                if wild then
                    for _,obj in ipairs(wild:GetChildren()) do
                        if obj:IsA("PVInstance") then
                            local distance=(obj:GetPivot().Position-root.Position).Magnitude
                            if distance<nearest then nearest,marker=distance,obj end
                        end
                    end
                end
            end
        end
    end
    if not marker or not marker:IsA("PVInstance") then
        local dest=destinations[routeDestination]
        if not dest then notify("No route to "..tostring(routeDestination)); return end
        local route=mapPath(dest)
        if not route then notify("No route from here to "..routeDestination); return end
        trainers.stop()
        opt.farm,opt.sideQuest,opt.fly=false,false,false
        halt()
        restoreMove()
        local zone=routeDestination
        travelTask(function() followMaps(route,dest,zone,false) end)
        pcall(saveConfig)
        return
    end
    local point=marker:GetPivot().Position
    local origin=point+Vector3.new(0,3,0)
    local params=RaycastParams.new()
    params.FilterType=Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances={player.Character,marker}
    local hit=world:Raycast(origin,Vector3.new(0,-12,0),params)
    if not hit then notify("No ground found at "..routeDestination); return end
    trainers.stop()
    opt.farm,opt.sideQuest,opt.fly=false,false,false
    halt()
    restoreMove()
    player.Character:PivotTo(CFrame.new(hit.Position+Vector3.new(0,4,0)))
    root.AssemblyLinearVelocity=Vector3.zero
    root.AssemblyAngularVelocity=Vector3.zero
    pcall(saveConfig)
    notify("Arrived at "..routeDestination)
end)
toggle(move,"Fly","fly","WASD to move, Space to rise, Left Ctrl to descend.")
slider(move,"Flight Speed","air",5,100)
toggle(move,"Custom Walk Speed","speed")
slider(move,"Walk Speed","walk",8,60)
toggle(move,"Noclip","noclip","Disable collisions. Use with Fly to avoid falling.")
toggle(esp,"Player ESP","esp")
toggle(esp,"Display Names","names")
toggle(esp,"Health","health")
toggle(esp,"Distance","dist")
slider(esp,"Max Distance (studs)","limit",25,2000)
choice(esp,"Color","color",{"Mint","Blue","Pink","Gold"})
esp:Input({Title="Custom HEX Color",Value=opt.custom and opt.custom:ToHex() or "",Placeholder="#56F1C6",Callback=function(s)
    local hex=tostring(s):match("^#?(%x%x%x%x%x%x)$")
    opt.custom=hex and Color3.fromHex(hex) or nil
end})
toggle(perf,"Anti-AFK","antiAFK","Send virtual Right Ctrl when idle. F8 pauses it.")
local lastIdle=-math.huge
connect(player.Idled,function()
    if not opt.antiAFK or not ready() or os.clock()-lastIdle<30 then return end
    if not supported or not virtual then
        notify("Anti-AFK • virtual input unavailable")
        return
    end
    local key=Enum.KeyCode.RightControl
    if UIS:IsKeyDown(key) then return end
    lastIdle=os.clock()
    local ok,err=pcall(function()
        virtual:SendKey(true,key,false)
        virtual:SendKey(false,key,false)
    end)
    if not ok then
        pcall(function() virtual:SendKey(false,key,false) end)
        warn("[Aqua] Anti-AFK: "..tostring(err))
    end
end)
toggle(perf,"Limit FPS","cap")
slider(perf,"Foreground FPS","fps",20,240)
toggle(perf,"Limit Background FPS","background")
slider(perf,"Background FPS","bgfps",5,60)
toggle(perf,"Disable Background Rendering","hide3d","Restore rendering when Roblox regains focus.")
button(perf,"Save Now","Settings auto-save every 5 seconds per account.",function() notify(pcall(saveConfig) and "Saved" or "Save failed") end)
do
    button(perf,"Export Config","Copy this account's settings, saved teams and macros as JSON. Discord webhook is excluded.",function()
        local copy=type(setclipboard)=="function" and setclipboard or toclipboard
        if type(copy)~="function" then notify("Executor clipboard API unavailable"); return end
        local ok=pcall(function()
            local document=trainers.exportConfigData(trainers.configSnapshot(),player.UserId,trainers.version)
            local text=http:JSONEncode(document)
            assert(#text<=524288,"Config exceeds clipboard import limit")
            copy(text)
        end)
        notify(ok and "Config copied to clipboard (webhook excluded)" or "Could not export config")
    end)
    perf:Input({Title="Import Config JSON",Desc="Paste Export Config JSON here, then click Import Config. Same Roblox account only.",Value="",Placeholder="Paste exported JSON",Callback=function(value)
        trainers.configImportText=tostring(value)
    end})
    button(perf,"Import Config","Validate and save pasted JSON, back up the old config, then reload paused. F8 resumes.",function()
        if trainers.importing then notify("Config import is already running"); return end
        if travelling or trainers.hopPending or recovery.running or trainers.hunt.busy or inBattle() or player:GetAttribute("InRaid")==true then
            notify("Finish travel, healing or raid before importing config"); return
        end
        local text=trainers.configImportText or ""
        if #text==0 or #text>524288 then notify("Paste config JSON first (maximum 512 KB)"); return end
        local decoded,document=pcall(http.JSONDecode,http,text)
        if not decoded then notify("Invalid JSON; config unchanged"); return end
        local current=trainers.configSnapshot()
        local imported,reason=trainers.prepareConfigImport(document,current,player.UserId)
        if not imported then notify("Import rejected: "..tostring(reason):sub(1,220)); return end
        local encoded,payload=pcall(http.JSONEncode,http,imported)
        if not encoded then notify("Could not encode imported config; unchanged"); return end
        local oldEncoded,oldPayload=pcall(http.JSONEncode,http,current)
        if not oldEncoded then notify("Could not back up current settings; unchanged"); return end
        local backup="AquaAnimon_before_import_"..player.UserId.."_"..http:GenerateGUID(false)..".json"
        local wasPaused=paused
        trainers.importing=true
        paused=true
        if trainers.cancelHop then trainers.cancelHop(true) end
        halt()
        local saved,errorMessage=trainers.writeConfigImport(payload,file,backup,{exists=isfile,read=readfile,write=writefile},oldPayload)
        if not saved then trainers.importing=nil;paused=wasPaused;notify(errorMessage);return end
        loaded=false
        trainers.configImportText=nil
        say("Config imported • reloading paused")
        notify("Config saved; reloading paused. F8 resumes. Backup: "..backup)
        task.defer(function()
            local ok=pcall(function()
                local path="AquaAnimon-hopfix-"..trainers.version..".luau"
                local source
                if type(isfile)=="function" and isfile(path) then source=readfile(path)
                else source=game:HttpGet("https://raw.githubusercontent.com/aquapy1075-blip/AquaAnimon/main/AquaAnimon.luau") end
                local run,err=loadstring(source)
                assert(run,err)
                unload()
                run()
            end)
            if not ok then notify("Config saved. Run your loader again to apply it; automation remains paused.") end
        end)
    end)
end
button(perf,"Unload Aqua • End","Stop automation and restore changed settings.",unload)
if win.SelectTab then win:SelectTab(1) end
local drawerAttempts={}
local function openStats()
    if not inBattle() then table.clear(drawerAttempts); return false end
    if not (opt.showDamage or (opt.weaken and (trainers.raidDrop or selected(opponent())))) or not ready() or not supported or not virtual then return false end
    local b=battleUI()
    if not visible(b) or visible(at(pg,"Battle","SwapBattle","Main","Overview")) or visible(mainUI("AniCellSelect_Ui")) then return false end
    for _,side in ipairs({"EnemyPanel","EnemyPanel2","PlayerPanel","PlayerPanel2"}) do
        local panel=at(b,side)
        local hit=at(panel,"DrawerHit")
        -- Doubles drawers on the same side close each other. Read live glyphs even when collapsed.
        local dual=player:GetAttribute("BattleKind")=="double"
        local index=side:find("Enemy",1,true) and 2 or 1
        if dual and visible(panel) and drawerStat(panel,index) and drawerStat(panel,index+2) then
            drawerAttempts[side]=nil
        elseif usable(hit) then
            if panel:GetAttribute("DrawerOpen") then
                drawerAttempts[side]=nil
            else
                local now=os.clock()
                local state=drawerAttempts[side]
                if not state or state.hit~=hit then
                    state={hit=hit,tries=0,nextTry=now+.35}
                    drawerAttempts[side]=state
                end
                if state.tries<3 then
                    if now<state.nextTry or now<busyUntil then return true end
                    state.tries+=1
                    state.nextTry=now+1.1
                    if click(hit,function()
                        return ready() and inBattle() and usable(hit) and not panel:GetAttribute("DrawerOpen")
                    end) then return true end
                end
            end
        end
    end
    return false
end
function switches.sync()
    for k,state in pairs(switches) do
        if type(state)=="table" and state.ui then
            local v=opt[k]
            if k=="npc" then v=trainers.on elseif k=="pause" then v=paused elseif k=="dance" then v=dance.on elseif k=="karoo" then v=karoo.on end
            if v~=state.value then
                state.value=v
                pcall(function() state.ui:Set(v) end)
            end
        end
    end
end
local learn={untilAt=0,recent=0,wait=0,expected="",mode="",picker=nil,started=0,index=nil,chars={}}
function learn.key(name)
    return name:upper():gsub("[^A-Z0-9]","")
end
function learn.glyph(icon)
    return icon.Image.."@"..tostring(icon.ImageRectOffset)
end
function learn.init()
    local rs=game:GetService("ReplicatedStorage")
    local font=require(at(rs,"UI","AnimonBitmapFont"))
    local defs=require(at(rs,"Data","AnimonData")).Moves
    local index={}
    for _,def in pairs(defs) do
        if type(def)=="table" and type(def.name)=="string" then
            local key=learn.key(def.name)
            if index[key]~=nil then index[key]=false else index[key]=def end
        end
    end
    for c in ("ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"):gmatch(".") do
        local frame=Instance.new("Frame")
        frame.Size=UDim2.fromOffset(200,60)
        font.renderStable(frame,c,.9,{align="left",wrap=1,zindex=2})
        local icon=frame:FindFirstChildWhichIsA("ImageLabel",true)
        if icon then learn.chars[learn.glyph(icon)]=c end
        frame:Destroy()
    end
    learn.index=index
end
function learn.read(card)
    if not learn.index then learn.init() end
    local holder=at(card,"MoveName")
    if not holder then return nil end
    local letters={}
    for _,v in ipairs(holder:GetDescendants()) do
        if v:IsA("TextLabel") and v.Visible and v.Text~="" then return learn.index[learn.key(v.Text)] end
        if v:IsA("ImageLabel") and v.Visible then
            local letter=learn.chars[learn.glyph(v)]
            if not letter then return nil end
            table.insert(letters,{x=v.AbsolutePosition.X,c=letter})
        end
    end
    table.sort(letters,function(a,b) return a.x<b.x end)
    local key=""
    for _,v in ipairs(letters) do key=key..v.c end
    return learn.index[key]
end
function learn.rank(new,old)
    if not new or not old or not new.type or new.type~=old.type or new.category~=old.category then return end
    if new.category~="Physical" and new.category~="Special" then return end
    if old.name=="Surf" or (old.priority or 0)~=0 or (new.priority or 0)<0 then return end
    local desc=(new.description or ""):lower()
    for _,word in ipairs({"recoil","next turn","recharge","faints","hurts itself","its partner","two turns","charges up"}) do
        if desc:find(word,1,true) then return end
    end
    if (new.pp or 0)<5 or (new.pp or 0)<(old.pp or 0)*.5 then return end
    local before,after=tonumber(old.power),tonumber(new.power)
    local acc,prev=tonumber(new.accuracy),tonumber(old.accuracy)
    if not before or before<=0 or not after or not acc or not prev or acc<prev or prev<=0 then return end
    if after>=before+5 and after>=before*1.1 then return after-before end
    return nil
end
function learn.pick(root)
    local new,old=nil,{}
    for _,card in ipairs(root:GetChildren()) do
        if card.Name=="MoveCard" and visible(card) and usable(at(card,"Button")) then
            local y=card.Position.Y.Scale
            if math.abs(y-.195)<.025 then new=card
            elseif math.abs(y-.44)<.025 or math.abs(y-.68)<.025 then table.insert(old,card) end
        end
    end
    if not new or #old~=4 then return end
    local def=learn.read(new)
    if not def then return end
    local best,gain
    for _,card in ipairs(old) do
        local prev=learn.read(card)
        if not prev then return end
        local score=learn.rank(def,prev)
        if score and (not gain or score>gain) then
            best,gain={button=card.Button,name=prev.name,new=def.name},score
        end
    end
    return best
end
function learn.step(raidLevel)
    local mode=raidLevel and "Skip" or opt.learnMode
    local now=os.clock()
    if inBattle() then learn.recent=now+20 end
    if mode~=learn.mode then
        learn.mode=mode
        learn.expected,learn.picker,learn.untilAt,learn.wait="",nil,0,0
    end
    local skipMode=mode=="Skip"
    if (mode~="Smart" and not skipMode) or paused or not ready() then return false end
    local root=at(pg,"MoveLearnPicker","Root")
    local bubble=at(pg,"World","DialogueBubble","Bubble")
    local text=at(bubble,"TextBox","TextClip","DialogueText")
    local msg=visible(bubble) and text and text.Text:lower() or ""
    local box=at(mainUI("ConfirmBox_Ui"),"Box")
    local question=at(box,"QuestionPanel","Question")
    local q=visible(question) and question.Text:upper():match("^%s*(.-)%s*$") or ""
    if now>learn.untilAt then learn.expected="" end
    if not raidLevel and now>learn.recent and now>learn.untilAt then return false end
    if q~="" then
        local ans,expected
        if raidLevel and (q=="EVOLUTION?" or q=="EVOLVE?" or q=="EVOLVE NOW?" or q=="CONFIRM EVOLUTION?" or q:match("^EVOLVE .+%?$") or q:match("^DO YOU WANT TO EVOLVE .+%?$") or q:match("^WOULD YOU LIKE TO EVOLVE .+%?$") or q:match("^SHOULD .+ EVOLVE%?$")) and not q:find("CANCEL") and not q:find("STOP") and not q:find("SKIP") then
            ans="YesButton"
        elseif q=="LEARN MOVE?" then
            ans=mode=="Smart" and "YesButton" or "NoButton"
            expected=ans=="NoButton" and "GIVE UP MOVE?" or ""
        elseif q=="GIVE UP MOVE?" and (learn.expected==q or mode=="Skip") then
            ans="YesButton"
        elseif q:match("^FORGET .+%?$") and visible(root) then
            if mode=="Smart" and learn.picker==root and learn.expected==q then ans="YesButton"
            elseif skipMode or learn.expected~="" then ans="NoButton"
            else return false end
        else return false end
        say((raidLevel and "Raid level up" or "Move learning • "..mode).." • "..q)
        if now>=learn.wait and click(at(box,ans),function() return visible(question) and question.Text:upper():match("^%s*(.-)%s*$")==q and not paused end) then
            learn.expected=expected or ""
            learn.untilAt,learn.wait=now+25,now+1.1
        end
        return true
    end
    if visible(box) then return false end
    if visible(bubble) and (msg:find("wants to learn",1,true) or msg:find("already knows four",1,true) or msg:find("should a move be deleted",1,true) or msg:find("which move should",1,true) or msg:find("give up on learning",1,true) or msg:find("in order to learn",1,true) or msg:find("did not learn",1,true) or msg:find(" learned ",1,true) or msg:find(" forgot ",1,true)) then
        learn.untilAt=now+25
        trainers.continueText(bubble)
        return true
    end
    if visible(root) then
        if learn.picker~=root then learn.picker,learn.started,learn.expected=root,now,"" end
        learn.untilAt=now+25
        if now<learn.wait or now-learn.started<1.25 or visible(bubble) then return true end
        local choice
        if mode=="Smart" then
            local ok,result=pcall(learn.pick,root)
            if ok then choice=result end
            if not choice and now-learn.started<2.5 then return true end
        end
        local button=choice and choice.button or at(root,"GiveUp")
        if not choice and not usable(button) then
            for _,card in ipairs(root:GetChildren()) do
                if card.Name=="MoveCard" and math.abs(card.Position.Y.Scale-.195)<.025 then button=at(card,"Button") end
            end
        end
        say(choice and ("Learn "..choice.new.." • replace "..choice.name) or "Skip new move")
        if usable(button) and click(button,function() return visible(root) and not visible(box) and not paused end) then
            learn.expected=choice and ("FORGET "..choice.name:upper().."?") or "GIVE UP MOVE?"
            learn.wait=now+1.2
        end
        return true
    end
    return false
end
side.targets={
    gramps_wife={{"Granny"}},parent_kid={{"Kid2","Room(Lab)"}},dash_mom={{"Mr.Dash"}},
    hunter_license={{"Hunter License","Room(AniCenter)"}},running_late={{"GateBoyfriend"}},
    not_speaking={{"Brian"}},the_line={{"LineFront"}},
    shelby_creep={{"Rob Banks|Chris P. Bacon","Room(ShibuyaPoliceStation)"}},
    case_delivery={{"Receoptionest|Receptionist|AniCorpReceptionist","Room(AniCorpLobby)"}},
    dealer_deals={{"Random Cop"}},mr_cool_tribute={{"MrCool|GraffitiArtist|Artist"}},
    dawn_quality_control={{"LeftoversChef"},{"Zalekoth"}},
    dawn_whats_chasing={{"SeaKnight|Sea Knight"}},dawn_route2_giant={{"GiantLongnose|LongnoseGiant"}},
    dawn_festival={[2]={"FestivalChampion"}},picnic_delivery={{"GrassWatcher"}},
    station_delivery={{"FountainLoner"}},
}
side.groups={
    street_pot={"streetbattlerdaichi","streetbattlerrei"},
    road_rage={"siteguard","constructiongrunt","constructionworker","constructionboy"},
    lab_pests={"lablawyer","labratio","labovertime","labpest"},
    dawn_bandit_waters={"booeybandit","buoybandit"},
    dawn_road_champion={"islanderpair","route2islander"},
    kid_pirates={"kidpirate","piratekid"},
    medic_rounds={"hurtmarine","injuredmarine","woundedmarine"}
}
function side.room(name)
    if not name or name=="" then return "" end
    return tostring(name):match("^Room%((.+)%)$") or name
end
function side.door(m,room)
    local key=side.room(room)
    for _,v in ipairs(m:GetDescendants()) do
        if v.Name=="EntranceTrigger" and v:IsA("BasePart") and not v:FindFirstAncestor("BattleScenes") then
            local a=v.Parent
            for _=1,3 do
                if not a or a==m then break end
                if side.room(a:GetAttribute("RoomName") or a.Name)==key then return v end
                a=a.Parent
            end
        end
    end
    return nil
end
function side.exit(room)
    if not room then return end
    for _,v in ipairs(room:GetDescendants()) do
        if v:IsA("BasePart") and (v.Name=="ExitTrigger" or v.Name=="DoorExit" or v.Name=="RoomExit" or (v.Name:match("Door$") and v.Size.Y<1)) then return v end
    end
    return nil
end
function side.denRun()
    local includeMarine=side.includeMarine==true
    local function running()
        return active and side.densOn and not paused and not opt.fly and not inBattle() and not player:GetAttribute("InRaid")
    end
    local function waitUntil(test,seconds)
        local deadline=os.clock()+seconds
        repeat
            if not running() then return false end
            if test() then return true end
            task.wait(.3)
        until os.clock()>=deadline
        return false
    end
    local function room()
        return side.room(player:GetAttribute("CurrentRoom") or "")
    end
    local function door(target)
        local entering=target~=nil
        local retry=0
        return waitUntil(function()
            local cur=room()
            if entering and cur==side.room(target) or not entering and cur=="" and not player:GetAttribute("InIndoorArea") then return true end
            local m=currentMap()
            local root,h=rig()
            if not m or not root or not h or root.Anchored or h.WalkSpeed<=0 or player:GetAttribute("InCutscene") or os.clock()<retry then return end
            retry=os.clock()+1
            local gate
            if entering and cur=="" then
                gate=side.door(m,target)
            elseif not entering and cur~="" and cur:match("Den$") then
                gate=side.exit(at(m,"Rooms","Room("..cur..")") or at(world,"SharedRooms","Room("..cur..")"))
            end
            if gate then
                retry=os.clock()+4
                player.Character:PivotTo(gate.CFrame+Vector3.new(0,2,0))
                h:MoveTo(gate.Position)
            end
        end,24)
    end
    local function visit(d,name)
        if room()==side.room(d.room) then return true end
        if room()~="" or player:GetAttribute("InIndoorArea") then
            if not door(nil) then return false,"Cannot exit room • "..room() end
        end
        if not running() then return false end
        local m=currentMap()
        if not m or m.Name~=d.map then
            local path=mapPath(d.map)
            if not path or not followMaps(path,d.map,name,false,running) then return false,"Travel failed" end
        end
        say("Entering "..name)
        return door(d.room),"Entrance not confirmed"
    end
    halt()
    local rev=side.revision
    side.refresh()
    if not waitUntil(function() return side.revision>rev and not side.loading end,15) then
        if running() then notify("Den • Quest journal unavailable") end
        return
    end
    local claimed,skipped,failed=0,0,0
    local route={"den_route1","den_shibuya","den_route2"}
    if includeMarine then table.insert(route,"den_marine_outpost") end
    for _,id in ipairs(route) do
        if not running() then return end
        local def=side.defs[id]
        local name=def and def.name or id
        local function received() return side.rows[id] and side.rows[id].claimed==true end
        local function check(test)
            if waitUntil(test,3) then return true end
            if running() then side.refresh() end
            return waitUntil(test,8)
        end
        local function collect()
            if not def or not def.den then return false,"Missing quest data" end
            if not side.done(id) then
                local ok,why=visit(def.den,name)
                if not ok then return false,why end
                if not check(function() return side.done(id) or received() end) then return false,"Discovery not confirmed" end
            end
            if received() then return true end
            if not running() or not side.done(id) then return false,"Not ready" end
            local event=at(game:GetService("ReplicatedStorage"),"Remotes","QuestRemotes","Quest_ClaimReward")
            if not event or not event:IsA("RemoteEvent") then return false,"Claim unavailable" end
            event:FireServer(id)
            return check(received),"Reward unconfirmed • check journal"
        end
        if received() then
            skipped=skipped+1
        else
            say("Den • "..name)
            local ok,why=collect()
            if not running() then return end
            if ok then claimed=claimed+1 else failed=failed+1 end
            trainers.debug("Den",id,name.." • "..(ok and "Claimed" or tostring(why)),not ok)
        end
    end
    notify(("Dens • %d claimed • %d already claimed • %d unconfirmed"):format(claimed,skipped,failed))
end
function side.setDens(v)
    if not v then side.densOn=false; return end
    if side.densOn then return end
    if travelling or inBattle() or paused or opt.fly or player:GetAttribute("InRaid") then
        notify("Finish travel or battle, resume and turn off Fly first.")
        if side.densToggle then side.densToggle:Set(false) end
        return
    end
    side.densOn=true
    travelTask(function()
        local ok,err=pcall(side.denRun)
        side.densOn=false
        if side.densToggle then side.densToggle:Set(false) end
        if not ok then warn("[Aqua][Den] "..tostring(err)); notify("Den run interrupted") end
    end)
end

function side.matches(v,id,group)
    if not v:IsA("Model") or not v:FindFirstChild("HumanoidRootPart") then return false end
    if id=="road_rage" and v:GetAttribute("StoryEvent") then return false end
    if v:GetAttribute("Defeated")==true or v:GetAttribute("Fainted")==true then return false end
    local name=(v.Name.." "..tostring(v:GetAttribute("TrainerClass")).." "..tostring(v:GetAttribute("TrainerName"))):lower():gsub("%W","")
    for _,word in ipairs(group) do if name:find(word,1,true) then return true end end
    return id=="lab_pests" and v:GetAttribute("ScoutSpecies")~=nil
end
function side.find(area,id,names,group,root)
    if not area then return end
    local best,distance
    for _,v in ipairs(area:GetDescendants()) do
        if not v:FindFirstAncestor("BattleScenes") and not v:FindFirstAncestor("BattleScene") and (area.Name:match("^Room%(") or not v:FindFirstAncestor("Rooms"))
            and (v:IsA("Model") or v:IsA("BasePart")) and not side.seen[v:GetFullName()] then
            local match=false
            if group then match=side.matches(v,id,group)
            elseif names then
                for name in names:gmatch("[^|]+") do if v.Name==name then match=true; break end end
            end
            if match then
                local dist=(v:GetPivot().Position-root.Position).Magnitude
                if not distance or dist<distance then best,distance=v,dist end
            end
        end
    end
    return best
end
function side.approach(x,root,h,trigger)
    local part=x:FindFirstChild("HumanoidRootPart") or x
    local pos=part:GetPivot().Position
    local d=(root.Position-pos).Magnitude
    local cd=x:FindFirstChildWhichIsA("ClickDetector",true)
    local prompt=x:FindFirstChildWhichIsA("ProximityPrompt",true)
    local reach=trigger and 3.5 or math.min(8,cd and cd.MaxActivationDistance>0 and cd.MaxActivationDistance or 5)
    say("Side quest • "..x.Name.." • "..math.floor(d).." studs")
    if d>reach then
        if not (trigger and d<9) then
            halt()
            local stand=(part:GetPivot()*CFrame.new(0,0,-4)).Position
            local params=RaycastParams.new()
            params.FilterDescendantsInstances={player.Character,x}
            params.RespectCanCollide=true
            local ground=world:Raycast(stand+Vector3.new(0,2,0),Vector3.new(0,-10,0),params)
            if not ground or ground.Normal.Y<0.6 then
                side.wait("No safe ground beside "..x.Name)
                side.nextAt=os.clock()+5
                return
            end
            stand=ground.Position+Vector3.new(0,3,0)
            root.CFrame=CFrame.lookAt(stand,Vector3.new(pos.X,stand.Y,pos.Z))
            root.AssemblyLinearVelocity=Vector3.zero
            side.nextAt=os.clock()+1
            return
        end
        halt(); h:MoveTo(pos)
        return
    end
    halt()
    if trigger then
        h:MoveTo(pos)
        side.nextAt=os.clock()+1.5
        return
    end
    side.focus=x
    side.focusAt=os.clock()
    side.attempts=side.attempts+1
    side.nextAt=os.clock()+4
    if cd and cd.MaxActivationDistance>0 then
        pcall(fireclickdetector,cd)
    elseif prompt and prompt.Enabled then
        pcall(function()
            prompt:InputHoldBegin()
            task.delay(prompt.HoldDuration+.1,function() if prompt.Parent then prompt:InputHoldEnd() end end)
        end)
    else
        h:MoveTo(pos)
    end
end
function side.wait(msg)
    halt()
    say("Side quest • "..msg)
    side.nextAt=os.clock()+1.5
end
function side.shadowMap(id)
    if id>=1 and id<=5 then return "Map1(TimberTown)" end
    if id>=6 and id<=8 then return "Map2(Shibuya)" end
    if id==9 then return "Map2(ShibuyaMall)" end
    if id==10 then return "Map2(ShibuyaStation)" end
end
function side.shadowCandidate(npc,mapName)
    local id=tonumber(npc.Name:match("^ShadowTrainer(%d+)$"))
    if not id or side.shadowMap(id)~=mapName or not npc:IsA("Model") then return false end
    if npc:GetAttribute("Defeated")==true or npc:GetAttribute("Fainted")==true then return false end
    local cd=npc:FindFirstChildWhichIsA("ClickDetector",true)
    return npc:FindFirstChild("HumanoidRootPart")~=nil and cd~=nil and cd.MaxActivationDistance>0
end
function side.shadowTravel(dest)
    local route=mapPath(dest)
    if not route then side.wait("Travel to "..dest.." for Shadow trainers"); return end
    halt()
    side.nextAt=os.clock()+6
    travelTask(function()
        followMaps(route,dest,"Shadow trainers",false,function()
            local q=side.rows.adaptation
            return active and opt.sideQuest and opt.sideId=="adaptation" and q and q.currentStep==2 and not q.done
        end)
    end)
end
function side.shadowStep(root,h,map,stage)
    if opt.sideId~="adaptation" then side.shadowRun=nil; return false end
    if stage~=2 then
        side.shadowRun=nil
        if stage>=3 then
            side.wait("Shadow trainer objective finished • next: "..tostring(side.rows.adaptation.text))
            return true
        end
        return false
    end
    if not opt.battle then side.wait("Enable Auto Battle for Shadow trainers"); return true end
    local now=os.clock()
    local progress=side.shadowProgress
    if not progress or now-(side.shadowProgressAt or 0)>30 then
        side.refreshAt=0
        side.wait("Loading Shadow trainer progress from server")
        return true
    end
    local room=player:GetAttribute("CurrentRoom")
    local name=map.Name
    if progress.count==10 then
        side.shadowRun=nil
        if type(room)=="string" and room~="" then return false end
        if name~="Map1(TimberTown)" then side.shadowTravel("Map1(TimberTown)"); return true end
        return false
    end
    if type(room)=="string" and room~="" then
        local area=at(map,"Rooms",room) or at(world,"SharedRooms",room)
        local exit=area and side.exit(area)
        if exit then side.approach(exit,root,h,true) else side.wait("Leave "..room.." to find remaining Shadow trainers") end
        return true
    end
    local dest=side.shadowMap(progress.remaining[1])
    for _,id in ipairs(progress.remaining) do
        if side.shadowMap(id)==name then dest=name; break end
    end
    if name~=dest then side.shadowTravel(dest); return true end
    local run=side.shadowRun
    if not run then run={map=name,loadedAt=now}; side.shadowRun=run end
    if run.map~=name then run.map=name; run.loadedAt=now; side.goal=nil; side.attempts=0 end
    local best,distance
    for _,npc in ipairs(map:GetDescendants()) do
        if side.shadowCandidate(npc,name) and progress.defeated[npc.Name]==false
            and not npc:FindFirstAncestor("BattleScenes") and not npc:FindFirstAncestor("Unspawned") then
            local d=(npc.HumanoidRootPart.Position-root.Position).Magnitude
            if not distance or d<distance then best,distance=npc,d end
        end
    end
    if best then
        run.loadedAt=now
        if side.goal~=best then side.goal=best; side.attempts=0 end
        if side.attempts>=3 then
            -- No win/vanish acknowledgement: do not silently mark this trainer beaten.
            side.attempts=0
            side.wait("Shadow trainer did not start • retrying "..best.Name)
            side.nextAt=now+10
            return true
        end
        side.approach(best,root,h,false)
        return true
    end
    local missing={}
    for _,id in ipairs(progress.remaining) do
        if side.shadowMap(id)==name then table.insert(missing,"#"..id) end
    end
    side.wait(("Shadow trainers %d/10 • waiting for %s in %s"):format(progress.count,table.concat(missing,", "),name))
    side.nextAt=now+3
    return true
end
function side.step(root,h)
    local now=os.clock()
    if now<side.nextAt then halt(); return end
    if now>=side.refreshAt then side.refresh() end
    if opt.sideId=="" then opt.sideQuest=false; halt(); notify("Choose a side quest first."); return end
    if not side.ready then side.wait("Loading quest progress"); return end
    local id=opt.sideId
    local q=side.rows[id]
    local info=side.givers[id]
    local def=side.defs[id]
    local stage=q and q.currentStep or 0
    local stamp=id.."|"..tostring(stage).."|"..tostring(q and q.done)
    if stamp~=side.stamp then
        side.stamp=stamp
        side.reset()
        halt()
        return
    end
    if side.done(id) then
        halt()
        if not q.claimed and def and def.rewards and side.claimAt==0 then
            side.claimAt=now
            local claim=at(game:GetService("ReplicatedStorage"),"Remotes","QuestRemotes","Quest_ClaimReward")
            if claim and claim:IsA("RemoteEvent") then claim:FireServer(id) end
            side.nextAt=now+2
            side.refreshAt=0
            return
        end
        opt.sideQuest=false
        notify("[Done] "..(q.name or id)..(def and def.rewards and not q.claimed and " • Check reward in journal" or ""))
        return
    end
    if not info then
        opt.sideQuest=false
        notify(q and q.text or "No NPC for this quest")
        side.wait(q and q.text or "Select a side quest")
        return
    end
    if opt.fly or h.WalkSpeed<=0 or root.Anchored or player:GetAttribute("InCutscene") or player:GetAttribute("InRaid") then
        side.wait("Waiting for movement")
        return
    end
    local m=currentMap()
    if not m then side.wait("Waiting for map"); return end
    if side.shadowStep(root,h,m,stage) then return end
    local room,who,dest=info.room,info.npc,info.map
    local group
    local wild=q and stage==1 and (id=="dawn_clear_shallows" or id=="dawn_buster_call")
    if wild then room=nil
    elseif q then
        local taskInfo=side.targets[id] and side.targets[id][stage]
        if taskInfo then who,room=taskInfo[1],taskInfo[2]
        elseif stage==1 and side.groups[id] then group=side.groups[id]
        end
    end
    local cur=player:GetAttribute("CurrentRoom")
    if type(cur)~="string" or cur=="" then cur=nil end
    if player:GetAttribute("InIndoorArea") and not cur then
        local door=at(world,"SharedRooms","Room(AniCenter)","AniDoor")
        if door and (root.Position-door.Position).Magnitude<160 then cur="Room(AniCenter)"
        else side.wait("Leave the current room"); return end
    end
    if cur and (side.room(cur)~=side.room(room) or dest~=m.Name) then
        local exit=side.exit(at(m,"Rooms","Room("..side.room(cur)..")") or at(world,"SharedRooms","Room("..side.room(cur)..")"))
        if exit then side.approach(exit,root,h,true) else side.wait("Exit "..cur.." to continue") end
        return
    end
    if dest~=m.Name then
        local route=mapPath(dest)
        if not route then side.wait("Travel to "..tostring(dest)); return end
        halt()
        side.nextAt=now+6
        travelTask(function() followMaps(route,dest,"Side Quest",false,function() return opt.sideQuest and opt.sideId==id end) end)
        return
    end
    if wild then
        if not opt.battle then side.wait("Enable Auto Battle for Route 2"); return end
        navigate(root,h,"Route 2")
        return
    end
    if room and not cur then
        local entry=side.door(m,room)
        if entry then side.approach(entry,root,h,true) else side.wait("Enter "..room) end
        return
    end
    local area=room and (at(m,"Rooms",room) or at(world,"SharedRooms",room)) or m
    if room and area==m then side.wait("Loading "..room); return end
    local x=side.goal
    if not x or not x:IsDescendantOf(area) or side.seen[x:GetFullName()] then
        x=side.find(area,id,who,group,root)
        if not x and group and next(side.seen) then x=side.find(area,id,info.npc,nil,root) end
        side.goal=x
        side.attempts=0
    end
    if not x then
        side.wait(q and q.text or "Looking for "..tostring(who))
        return
    end
    if side.attempts>=2 then
        if group and x.Name~=info.npc then
            side.seen[x:GetFullName()]=true
            side.goal=nil
        else
            opt.sideQuest=false
            side.attempts=0
            side.nextAt=now+20
            halt()
            local msg=q and q.text or "Check prerequisites for "..who
            say(msg)
            notify(msg)
        end
        return
    end
    side.approach(x,root,h,false)
end
function side.confirm(box)
    if not opt.sideQuest or not side.focus or os.clock()-side.focusAt>45 then return false end
    local q=at(box,"QuestionPanel","Question")
    if not visible(q) then return false end
    local line=q.Text:upper():match("^%s*(.-)%s*$")
    if line=="REMATCH?" then
        local x=side.focus
        if click(at(box,"NoButton")) then
            side.seen[x:GetFullName()]=true
            side.goal=nil
            side.focus=nil
            side.nextAt=os.clock()+2
        end
        return true
    end
    if line=="ACCEPT QUEST?" or line=="ACCEPT SIDE QUEST?" or line=="START QUEST?" or line=="BATTLE?" then
        click(at(box,"YesButton"))
        return true
    end
    return false
end
function trainers.wildModeActive(kind)
    return opt.farm and #opt.wildModes>0 and (kind=="wild" or kind=="horde")
        and not trainers.on and not opt.sideQuest and not trainers.eventFight
        and not trainers.raidDrop and not trainers.hunt.session and not player:GetAttribute("InRaid")
end
function trainers.wildSnapshot(kind)
    local state=trainers.wild
    local rs=game:GetService("ReplicatedStorage")
    state.data=state.data or require(rs.Data.AnimonData)
    local members,names={},{}
    local function add(mon)
        local ok,tags=pcall(state.data.TagsOf,mon)
        local facts=trainers.wildMonFacts(mon,ok and tags or nil,state.data)
        facts["Unit Mode"]=trainers.farmUnitFact(mon,opt.farmUnitArea,opt.farmUnitTargets)
        table.insert(members,facts)
        if facts["Legend Mode"] or facts["Shiny Mode"] or facts["Signature Mode"] then
            table.insert(names,(facts["Shiny Mode"] and "Shiny " or facts["Signature Mode"] and "Signature " or "Legend ")..tostring(mon.name))
        end
    end
    local enemy
    if kind=="horde" then
        state.fx=state.fx or require(rs.Modules.BattleGuiModules.HordeFx)
        if not state.fx.active() then return end
        for slot=1,12 do
            local mon=state.fx.member(slot)
            if not mon then break end
            add(mon)
        end
        if #members<2 then return end
    else
        local b=battleUI()
        if not visible(at(b,"Buttons")) and not visible(at(b,"MovePanel")) then return end
        enemy=opponent()
        if not enemy then return end
        state.action=state.action or require(rs.Modules.BattleGuiModules.ActionPanel)
        local mon=state.action._enemyMon
        if type(mon)~="table" or mon.speciesId~=enemy:GetAttribute("ScoutSpecies") then return end
        add(mon)
    end
    return {model=enemy,facts=trainers.wildGroupFacts(members,kind=="horde"),names=table.concat(names,", ")}
end
function trainers.runFromBattle(label,guard)
    if paused or not ready() or (guard and not guard()) then return true end
    if player:GetAttribute("BattleNoRun") then say(label.." • escape disabled by game"); return true end
    local b=battleUI()
    local box=at(mainUI("ConfirmBox_Ui"),"Box")
    local bubble=at(pg,"World","DialogueBubble","Bubble")
    local run=at(b,"Buttons","Run")
    say(label.." • running away")
    if visible(box) then
        local q=at(box,"QuestionPanel","Question") or at(box,"Question")
        if visible(q) and q.Text:upper():match("^%s*RUN AWAY%?%s*$") then
            click(at(box,"YesButton"),guard)
        else say("Manual confirmation required") end
    elseif visible(bubble) then
        local line=at(bubble,"TextBox","TextClip","DialogueText")
        if (run and run:GetAttribute("_asking")) or (line and line.Text:lower():find("are you sure you want to run",1,true)) then
            trainers.continueText(bubble)
        else
            trainers.advanceBattle()
        end
    elseif visible(at(pg,"Battle","SwapBattle","Main","Overview")) then
        autoSwap()
    elseif usable(at(b,"MovePanel","BackBtn")) then
        click(at(b,"MovePanel","BackBtn"),guard)
    elseif usable(run) and not run:GetAttribute("_asking") then
        click(run,guard)
    elseif not visible(b) then
        advance(at(pg,"BattleNotify"))
    end
    return true
end
function trainers.fleeBossDrop(drop,session)
    if not drop or not drop.seen or not session or not session.seen or session.boss~=drop.boss
        or not opt["flee"..drop.boss] or paused or not inBattle() then return false end
    local enemy=currentTarget()
    local panel=at(battleUI(),"EnemyPanel")
    if not enemy or enemy:GetAttribute("BattleCaught") or enemy:GetAttribute("BattleEnding") then return false end
    local function rarity()
        if drop.shiny or enemy:GetAttribute("Shiny") or enemy:GetAttribute("IsShiny")
            or (panel and panel:GetAttribute("IsShiny")==true) then return "shiny" end
        return identify(enemy,panel)
    end
    if rarity()=="shiny" then return false end
    if os.clock()-seenAt<.5 or rarity()~="normal" then say("Checking boss shiny status before Run");return true end
    local function valid()
        return trainers.raidDrop==drop and trainers.hunt.session==session and opt["flee"..drop.boss]
            and inBattle() and opponent()==enemy and not enemy:GetAttribute("BattleEnding")
            and not enemy:GetAttribute("BattleCaught") and rarity()=="normal"
    end
    return trainers.runFromBattle(drop.boss.." catch",valid)
end
function trainers.selectedWildFallback(kind,signature)
    if kind~="wild" then return false end
    local enemy=opponent()
    if not enemy or not selected(enemy) or enemy:GetAttribute("BattleEnding") or enemy:GetAttribute("BattleCaught") then return false end
    local b=battleUI()
    local panel=at(b,"EnemyPanel")
    if not visible(panel) then return false end
    local ballUI=visible(mainUI("AniCellSelect_Ui"))
    if not ballUI and not usable(at(b,"Buttons","Catch")) and not usable(at(b,"MovePanel","BackBtn")) then return false end
    local rarity=identify(enemy,panel)
    if opt.shinyFilter and rarity=="unknown" and not trainers.shinyCatchAllowed(enemy) then return false end
    -- A selected single encounter can use the normal catch path while ActionPanel is incomplete.
    trainers.wild.session={kind=kind,model=enemy,signature=signature,decision="keep",facts={},catchOnly=true}
    return true
end
function trainers.wildModeStep()
    local state=trainers.wild
    local kind=tostring(player:GetAttribute("BattleKind")):lower()
    if not inBattle() or not trainers.wildModeActive(kind) then state.session=nil; return false end
    halt()
    if paused or not ready() then return true end
    if visible(at(pg,"Battle","SwapBattle","Main","Overview")) then
        autoSwap()
        return true
    end
    if trainers.prompt(at(mainUI("ConfirmBox_Ui"),"Box")) then return true end
    local signature=trainers.wildModeSignature()
    if table.find(opt.wildModes,"Unit Mode") and #(opt.farmUnitTargets[opt.farmUnitArea] or {})==0 then
        say("Unit Mode • select Farm Units for this area");return true
    end
    local signatureMode=table.find(opt.wildModes,"Signature Mode")~=nil
    local session=state.session
    if not session or session.catchOnly or session.signature~=signature or session.kind~=kind or session.decision~="keep"
        or (signatureMode and session.facts["Signature Mode"]==nil) then
        local ok,snapshot=pcall(trainers.wildSnapshot,kind)
        if not ok or not snapshot then
            if trainers.selectedWildFallback(kind,signature) then return false end
            say("Wild modes • checking encounter")
            if not ok then trainers.debug("Wild","metadata",tostring(snapshot),true) end
            trainers.advanceBattle()
            return true
        end
        session=snapshot
        session.signature,session.kind=signature,kind
        state.session=session
    end
    session.decision=trainers.wildModeDecision(opt.wildModes,session.facts)
    if session.decision=="run" and trainers.wildTargeted and trainers.wildTargeted(kind,session) then session.decision="keep" end
    if session.decision=="wait" or (signatureMode and session.facts["Signature Mode"]==nil) then
        if trainers.selectedWildFallback(kind,signature) then return false end
        say("Wild modes • waiting for encounter data")
        trainers.advanceBattle()
        return true
    end
    if opt.shinyFilter and session.facts["Shiny Mode"]==true and (kind=="horde" or not trainers.shinyCatchAllowed(session.model)) then
        say("Shiny not selected • catch manually or change shiny filter")
        return true
    end
    if session.decision=="run" then
        return trainers.runFromBattle("Wild modes • no match",function()
            if not (state.session==session and inBattle() and trainers.wildModeActive(kind)
                and trainers.wildModeSignature()==session.signature
                and tostring(player:GetAttribute("BattleKind")):lower()==kind) then return false end
            local ok,current=pcall(trainers.wildSnapshot,kind)
            if ok and current and opt.shinyFilter and current.facts["Shiny Mode"]==true
                and (kind=="horde" or not trainers.shinyCatchAllowed(current.model)) then return false end
            return ok and current~=nil and current.model==session.model
                and trainers.wildModeDecision(opt.wildModes,current.facts)=="run"
                and not (trainers.wildTargeted and trainers.wildTargeted(kind,current))
        end)
    end
    if kind=="horde" and ((session.facts["Legend Mode"] and table.find(opt.wildModes,"Legend Mode"))
        or (session.facts["Signature Mode"] and table.find(opt.wildModes,"Signature Mode"))) then
        say("Horde • protected target, catch manually")
        trainers.hordeAlert(session.names)
        return true
    end
    return false
end
function trainers.wildCatch(enemy)
    local session=trainers.wild.session
    if not trainers.wildModeActive("wild") or not session or session.kind~="wild"
        or session.decision~="keep" or session.model~=enemy then return false end
    return (table.find(opt.wildModes,"Shiny Mode")~=nil and session.facts["Shiny Mode"]==true)
        or (table.find(opt.wildModes,"Legend Mode")~=nil and session.facts["Legend Mode"]==true)
        or (table.find(opt.wildModes,"Signature Mode")~=nil and session.facts["Signature Mode"]==true)
end
function trainers.wildSignatureCatch(enemy)
    local session=trainers.wild.session
    return trainers.wildCatch(enemy) and table.find(opt.wildModes,"Signature Mode")~=nil
        and session.facts["Signature Mode"]==true
end
function trainers.hordeCheck(fx)
    if not fx.active() then return "wait" end
    local count,unknown=0,false
    local names={}
    for slot=1,12 do
        local mon,model=fx.member(slot)
        if not mon then break end
        count=count+1
        local name=mon.name or (model and model.Name)
        if type(name)~="string" or name=="" then unknown=true; name="Unknown" end
        local base=name:gsub("%s*%(Shiny%)$","")
        local wanted=table.find(picks(),base) or (model and selected(model))
        local shiny=mon.shiny==true or mon.isShiny==true or name:lower():find("shiny",1,true)
        if model then
            shiny=shiny or model:GetAttribute("Shiny")==true or model:GetAttribute("IsShiny")==true
        end
        if shiny or wanted then
            table.insert(names,(shiny and "Shiny " or "Target ")..base)
        elseif mon.shiny~=false and mon.isShiny~=false then
            local rarity=model and identify(model,nil) or "unknown"
            if rarity=="shiny" then table.insert(names,"Shiny "..base)
            elseif rarity~="normal" then unknown=true end
        end
    end
    if #names>0 then return "hold",table.concat(names,", ") end
    if count<2 or unknown then return "wait" end
    return "run",tostring(count)
end
function trainers.hordeAlert(msg)
    if not trainers.alerted then
        trainers.alerted=true
        notify("Horde paused • "..msg)
    end
end
function trainers.shinySeen(enemy,panel)
    if not active or not inBattle() or not enemy or enemy:GetAttribute("BattleFainted") or enemy:GetAttribute("BattleCaught") then return false end
    if enemy:GetAttribute("BattleOwner")~=player.UserId then return false end
    if enemy:GetAttribute("Shiny")~=true and enemy:GetAttribute("IsShiny")~=true
        and not (panel and (panel:GetAttribute("Shiny")==true or panel:GetAttribute("IsShiny")==true))
        and not enemy.Name:match("%s*%(Shiny%)$") and identify(enemy,panel)~="shiny" then return false end
    local url=tostring(trainers.webhook or "")
    if not url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") then return false end
    trainers.shinyReceipts=trainers.shinyReceipts or setmetatable({},{__mode="k"})
    if trainers.shinyReceipts[enemy] then return false end
    trainers.shinyReceipts[enemy]=true
    local name=trainers.shinySpeciesName(enemy)
    trainers.eventAlert("Shiny appeared • "..name.." • "..tostring(player:GetAttribute("CurrentMap")),false,false,nil,url)
    return true
end
function trainers.eventAlert(message,ping,test,ctx,destination)
    local url=tostring(destination or opt.dropWebhook or "")
    if not url:match("^https://discord%.com/api/webhooks/%d+/[%w_%-]+$") then
        warn("[Aqua][Webhook] Missing or invalid rewards URL")
        if test then notify("Enter a valid Discord webhook URL first.") end
        return
    end
    local content=(ping and "@everyone " or "")..message
    local body=http:JSONEncode({content=content,allowed_mentions={parse=ping and {"everyone"} or {}}})
    if ctx then ctx.sending=true end
    trainers.deliveryUntil=os.clock()+15
    task.spawn(function()
        for n=1,3 do
            local ok,r=pcall(request or http_request,{Url=url,Method="POST",Headers={["Content-Type"]="application/json"},Body=body})
            local code=ok and type(r)=="table" and tonumber(r.StatusCode or r.Status)
            if code and code>=200 and code<300 then
                if ctx then ctx.sentRewards=true; ctx.sending=nil end
                trainers.deliveryUntil=nil
                if test then notify("Discord test delivered") end
                print("[Aqua][Webhook] Delivered",code)
                return
            end
            if n<3 and (code==429 or (code and code>=500)) then
                local parsed,data=pcall(function() return http:JSONDecode(r.Body) end)
                local delay=math.clamp(tonumber(parsed and type(data)=="table" and data.retry_after or 3) or 3,1,30)
                trainers.deliveryUntil=os.clock()+delay+12
                task.wait(delay)
            else
                if ctx then ctx.sending=nil end
                trainers.deliveryUntil=nil
                local reason=code and ("HTTP "..code) or (not (request or http_request) and "Request API unavailable" or "Request failed")
                warn("[Aqua][Webhook] "..reason)
                if active then notify("Discord: "..reason) end
                return
            end
        end
    end)
end
function trainers.receivedReward(raw,username)
    if type(raw)~="string" or #raw>2048 or type(username)~="string" or username=="" then return end
    local line=raw:gsub("<.->",""):gsub("%s+"," "):match("^%s*(.-)%s*$")
    local recipient,item=line:match("^([%w_]+) [Rr]eceived (.+)[!%.]$")
    if not recipient or recipient:lower()~=username:lower() or not item:find("%a") or #item>140 then return end
    return username.." received "..item.."!"
end
function trainers.recordReward(ctx,line)
    if not ctx or ctx.sentRewards or type(line)~="string" or line=="" then return end
    ctx.rewards=ctx.rewards or {}
    for i,old in ipairs(ctx.rewards) do
        if old==line or old:sub(1,#line)==line then return end
        if line:sub(1,#old)==old then ctx.rewards[i]=line; return end
    end
    if #ctx.rewards<8 then table.insert(ctx.rewards,line); return true end
end
function trainers.captureRewardActions(actions)
    local ctx=trainers.hunt.session or trainers.eventLoot
    if not active or not ctx or type(actions)~="table" then return end
    for i,action in ipairs(actions) do
        if i>256 then break end
        local message=type(action)=="table" and action.message
        if type(message)=="string" and #message<=2048 then
            local count=0
            for line in message:gmatch("[^\r\n]+") do
                count=count+1
                if count>32 then break end
                local reward=trainers.receivedReward(line,player.Name)
                if reward and trainers.recordReward(ctx,reward) then trainers.debug("Webhook","reward-received","Captured "..reward) end
            end
        end
    end
end
function trainers.captureRewardEnd(outcome,actions)
    -- Battle_End carries final item/EXP action messages in its SECOND argument.
    trainers.captureRewardActions(actions)
end
do
    local remotes=at(game:GetService("ReplicatedStorage"),"Remotes","BattleRemotes")
    local event=at(remotes,"Battle_TurnResult")
    if event then connect(event.OnClientEvent,trainers.captureRewardActions) end
    local ending=at(remotes,"Battle_End")
    if ending then connect(ending.OnClientEvent,trainers.captureRewardEnd) end
end
function trainers.readRewards(ctx,root)
    if not root or not visible(root) or not ctx or ctx.sentRewards or ctx.sending then return end
    for _,v in ipairs(root:GetDescendants()) do
        if (v:IsA("TextLabel") or v:IsA("TextButton") or v:GetAttribute("BitmapText")) and visible(v) then
            local raw=v:GetAttribute("BitmapText") or v.Text
            local line=tostring(raw):gsub("<.->",""):gsub("%s+"," "):match("^%s*(.-)%s*$")
            local t=line:lower()
            local explicit=t:match("^you received ") or t:match("^you obtained ") or t:match("^you earned ") or t:match("^you got ") or t:match("^rewards?:%s*%S")
            local received=trainers.receivedReward(line,player.Name)
            if received then line=received; t=line:lower(); explicit=true end
            local count=t:match("^x%d+%s+%a") or t:match("%a%s+x%d+$") or t:match("^%+?%d[%d,]*%s+jewels?") or t:match("^%+?%d[%d,]*%s+berries")
            local rewardPanel=false
            local parent=v.Parent
            while parent and parent~=pg do
                local name=parent.Name:lower()
                if name:find("reward") or name:find("loot") or name=="drops" then rewardPanel=true; break end
                if parent==root then break end
                parent=parent.Parent
            end
            local amount=t:match("^x%s*%d[%d,]*$") or t:match("^%+?%d[%d,]*$")
            if rewardPanel and amount then
                local label=v.Parent:FindFirstChild("ItemName") or v.Parent:FindFirstChild("RewardName") or v.Parent:FindFirstChild("Name")
                if label and label~=v and visible(label) then
                    local item=label:GetAttribute("BitmapText") or (label:IsA("TextLabel") and label.Text)
                    if type(item)=="string" and item:find("%a") then
                        line=item:gsub("<.->","").." x"..amount:gsub("[^%d,]","")
                        t=line:lower()
                        count=true
                    end
                end
            end
            explicit=explicit or t:match("^received:?%s+%S") or t:match("^obtained:?%s+%S") or t:match("^you have received %S")
            count=count or t:match("^%+%s*%d[%d,]*%s+berries") or t:match("^%+%s*%d[%d,]*%s+jewels?") or (rewardPanel and (t:match("^%d+%s*x%s*%a") or t:match("%a%s*[x×]%s*%d+$")))
            if (explicit or count) and not t:find(" exp") and not t:match("^exp") and #line<=180 and not t:find("knocked out") and not t:find("experience") and not t:find("damage") then
                trainers.recordReward(ctx,line)
            end
        end
    end
end
function trainers.flushRewards(ctx)
    if ctx and not ctx.sentRewards and ctx.rewards and #ctx.rewards>0 then
        if ctx.sending or os.clock()<(ctx.retryAt or 0) then return end
        ctx.retryAt=os.clock()+15
        trainers.eventAlert((ctx.profileKey or ctx.boss).." • "..table.concat(ctx.rewards," | "),false,false,ctx)
    elseif ctx and not ctx.sentRewards and not ctx.emptyLogged then
        ctx.emptyLogged=true
        warn("[Aqua][Webhook] "..tostring(ctx.boss).." - no reward text detected")
    end
end
function trainers.dropAlert(drop)
    local name=tostring(drop.name or "Unknown")
    local ping=table.find(opt.dropTargets or {},name)~=nil
    trainers.eventAlert("Boss drop caught • "..(drop.shiny and "Shiny " or "")..name,ping)
end
function trainers.skipHorde()
    if not inBattle() or player:GetAttribute("InRaid") or tostring(player:GetAttribute("BattleKind")):lower()~="horde" then
        trainers.alerted,trainers.sent,trainers.held,trainers.stable,trainers.seenCount=false,false,nil,0,""
        return false
    end
    if paused or not (opt.farm or opt.battle) then return false end
    halt()
    local ok,result,msg=pcall(function()
        local fx=require(at(game:GetService("ReplicatedStorage"),"Modules","BattleGuiModules","HordeFx"))
        return trainers.hordeCheck(fx)
    end)
    if ok and result=="hold" then trainers.held=msg end
    if trainers.held then
        say("Horde paused • "..trainers.held)
        trainers.hordeAlert(trainers.held)
        return true
    end
    if not ok or result~="run" then
        trainers.seenCount=""
        say("Horde • waiting for verified members")
        return true
    end
    if not opt.skipHorde or (trainers.wildModeActive("horde") and trainers.wild.session
        and trainers.wild.session.decision=="keep") then return false end
    if trainers.seenCount~=msg then trainers.seenCount=msg; trainers.stable=os.clock() end
    if os.clock()-trainers.stable<1 then return true end
    return trainers.runFromBattle("Horde")
end
-- Raid ceremony: after the arena battle the game offers Catch/Exit on RaidInspect_Ui.
local function raidCeremony()
    local ui=pg:FindFirstChild("RaidInspect_Ui",true)
    if not ui or not ui:IsA("ScreenGui") or not ui.Enabled then
        trainers.raidCatchAt=nil
        trainers.raidCatchTries=nil
        trainers.raidWaitAt=nil
        return false
    end
    local leave=ui:FindFirstChild("Exit")
    local battle=ui:FindFirstChild("Battle")
    if not (leave and leave:IsA("GuiButton") and battle) then return false end
    local session=trainers.hunt.session
    if not session or not session.seen or inBattle() then return false end
    local boss=session.boss
    if paused then return true end
    local now=os.clock()
    local canLeave=usable(leave)
    if session.catchFinished and not player:GetAttribute("InRaid") then return false end
    if trainers.raidDrop and trainers.raidDrop.seen and not session.catchFinished then return true end
    local canCatch=not session.catchFinished and usable(battle)
    if not canLeave and not canCatch then
        trainers.raidWaitAt=trainers.raidWaitAt or now
        if now-trainers.raidWaitAt>30 then return false end
        return true
    end
    trainers.raidWaitAt=nil
    local started=trainers.raidCatchAt
    if not started then started=now; trainers.raidCatchAt=now end
    local tries=trainers.raidCatchTries or 0
    if canCatch and tries>=3 then
        say(boss.." - Catch not confirmed, waiting for manual input")
        return true
    end
    if canCatch and tries<3 and now-(trainers.raidPressAt or 0)>2.5 then
        trainers.raidPressAt=now
        local sent=click(battle,function() return trainers.hunt.session==session and usable(battle) end)
        trainers.debug("Raid","catch",sent and "Catch pressed" or "Catch blocked",not sent)
        if sent then trainers.raidCatchTries=tries+1; trainers.raidDrop={boss=boss,at=now,seen=false} end
        return true
    end
    if canCatch or (trainers.raidDrop and not trainers.raidDrop.seen) then return true end
    if not session.catchFinished and now-started<10 then return true end
    if not canLeave then return true end
    trainers.flushRewards(session)
    if now<(trainers.raidExitAt or 0) then return true end
    trainers.raidExitAt=now+2
    local sent=click(leave,function() return trainers.hunt.session==session and usable(leave) end)
    trainers.debug("Raid","exit",sent and "Leaving raid arena" or "Exit blocked",not sent)
    return true
end
local function playRetry(btn,tag,okText,badText)
    local sent=click(btn,function() return usable(btn) end)
    trainers.debug("Travel",tag,sent and okText or badText,not sent)
    if sent then trainers.playMiss=0; return end
    trainers.playMiss=(trainers.playMiss or 0)+1
    if trainers.playMiss>=4 and game:IsLoaded() and player:GetAttribute("PlayClicked")~=true then
        trainers.playMiss=0
        pcall(function() player:SetAttribute("PlayClicked",true) end)
        trainers.debug("Travel",tag,"Title screen skipped",true)
    end
end
local function update()
    trainers.skipTrainerIntroStep()
    trainers.watchShinyEncounters()
    local loadScreen=at(pg,"LoadScreenUi")
    local titleHit=loadScreen and loadScreen:FindFirstChild("PlayHit",true)
    if usable(titleHit) and not paused then
        if os.clock()>=(trainers.playAt or 0) then
            trainers.playAt=os.clock()+1.5
            playRetry(titleHit,"title","Title Play sent","Title Play blocked")
        end
        return
    end
    local play=at(pg,"LoadScreenUi","PlayButton")
    if usable(play) and not paused then
        if os.clock()>=(trainers.playAt or 0) then
            trainers.playAt=os.clock()+1.5
            playRetry(play,"start","Start Game sent","Start Game blocked")
        end
        return
    end
    trainers.playMiss=0
    if recovery.manual or trainers.submarine.running or trainers.submarine.leg then return end
    trainers.coopPrune(os.clock())
    if trainers.autoDiveTick() then return end
    if trainers.hopTick() then return end
    if recovery.running then return end
    if trainers.pawn and trainers.pawn.busy then return end
    local healRetry=recovery.retry
    if healRetry and not inBattle() and not player:GetAttribute("InRaid") then
        if paused then say("Paused • F8"); return end
        local valid=true
        if healRetry.valid then local ok,value=pcall(healRetry.valid); valid=ok and value==true
        else valid=recovery.enabled() end
        if not valid then recovery.retry,recovery.visit=nil,nil
        else
            say((healRetry.owner=="raid" and "Raid Heal" or "Auto Heal").." • retrying current visit")
            if not travelling and os.clock()>=healRetry.at then
                travelTask(function()
                    if recovery.run(healRetry.valid,healRetry.check) and healRetry.owner=="raid" then trainers.hunt.next=0 end
                end)
            end
            return
        end
    end
    trainers.hunt.releaseDisabled()
    local levelRaid=trainers.hunt.session
    local capture=levelRaid or trainers.eventLoot
    if capture and (not levelRaid or levelRaid.seen) and not capture.sentRewards and os.clock()>=(capture.scanDropsAt or 0) then
        capture.scanDropsAt=os.clock()+.25
        for _,screen in ipairs(pg:GetChildren()) do
            local name=screen.Name:lower()
            if name:find("reward") or name:find("loot") or name:find("result") or name=="battlenotify" then
                trainers.readRewards(capture,screen)
            end
        end
        if levelRaid and not inBattle() then trainers.readRewards(capture,pg:FindFirstChild("RaidInspect_Ui",true)) end
    end
    if trainers.raidDrop or (levelRaid and (levelRaid.seen or inBattle())) then
        if levelRaid and inBattle() then levelRaid.seen=true end
        if trainers.raidDrop and inBattle() then trainers.raidDrop.seen=true end
        local showcase=at(pg,"Cutscenes","Shared","EvolutionShowcase")
        if learn.step(true) or (showcase and showcase:IsA("ScreenGui") and showcase.Enabled and usable(showcase:FindFirstChild("Cancel",true))) then
            if levelRaid then levelRaid.exit=nil; levelRaid.outAt=nil end
            if trainers.raidDrop then trainers.raidDrop.exit=nil end
            halt()
            return
        end
    end
    local drop=trainers.raidDrop
    if drop then
        if inBattle() then
            drop.seen=true
            drop.exit=nil
        else
            local now=os.clock()
            drop.exit=drop.exit or now
            local session=trainers.hunt.session
            local pending=visible(at(pg,"World","DialogueBubble","Bubble")) or visible(at(pg,"BattleNotify"))
            if drop.seen and now-drop.exit>=4 and session then session.catchFinished=true end
            if (drop.seen and now-drop.exit>=(pending and 12 or 4)) or (not drop.seen and now-drop.at>60) then
                if drop.conn then pcall(function() drop.conn:Disconnect() end) end
                trainers.raidDrop=nil
                trainers.debug("Raid","cleanup",drop.boss.." - "..(drop.seen and "catch battle finished" or "catch did not start"))
            end
        end
    end
    switches.sync()
    local raid=trainers.hunt.session
    local loot=trainers.eventLoot
    if loot then
        if not trainers.eventFight and os.clock()>(trainers.eventUntil or 0) then
            trainers.flushRewards(loot)
            trainers.eventLoot=nil
        elseif not raid then
            trainers.readRewards(loot,at(pg,"World","DialogueBubble","Bubble"))
            trainers.readRewards(loot,at(pg,"BattleNotify"))
        end
    end
    if raid and raid.seen and not raid.sentRewards then
        trainers.readRewards(raid,at(pg,"World","DialogueBubble","Bubble"))
        trainers.readRewards(raid,at(pg,"BattleNotify"))
    end
    if raid and raid.seen and not inBattle() and not player:GetAttribute("InRaid") and not trainers.raidDrop then
        raid.outAt=raid.outAt or os.clock()
    elseif raid then raid.outAt=nil end
    if not paused and (trainers.raidDrop or (raid and raid.seen and (not raid.outAt or os.clock()-raid.outAt<12))) then
        if not inBattle() and visible(at(pg,"World","DialogueBubble","Bubble")) and not visible(at(mainUI("ConfirmBox_Ui"),"Box")) then
            if ready() and os.clock()>=busyUntil then trainers.continueText(at(pg,"World","DialogueBubble","Bubble")) end
            halt()
            return
        end
        if not inBattle() and ready() and os.clock()>=busyUntil and os.clock()>=(trainers.rewardScanAt or 0) then
            trainers.rewardScanAt=os.clock()+.35
            for _,screen in ipairs(pg:GetDescendants()) do
                if screen:IsA("ScreenGui") and screen.Enabled then
                    local name=screen.Name:lower()
                    if name:find("raid") or name:find("battlereward") or name:find("battleresult") then
                        if raid and (name:find("reward") or name:find("result") or name=="raidinspect_ui") then trainers.readRewards(raid,screen) end
                        if advance(screen) then return end
                        if name:find("reward") or name:find("result") then
                            for _,key in ipairs({"Claim","ClaimButton","Collect","CollectButton","OK","OkButton"}) do
                                local btn=screen:FindFirstChild(key,true)
                                if usable(btn) and click(btn) then return end
                            end
                        end
                    end
                end
            end
        end
        if not inBattle() and trainers.advanceBattle() then return end
    end
    if trainers.fleeBossDrop(trainers.raidDrop,trainers.hunt.session) then halt();return end
    if raidCeremony() then halt(); return end
    if not paused and visible(at(pg,"Battle","SwapBattle","Main","Overview")) and
        (trainers.hunt.session or (player:GetAttribute("InRaid") and (opt.swap or opt.battle))) then
        autoSwap()
        return
    end
    if trainers.rollStep() then halt(); return end
    if trainers.presentIdle() then return end
    if trainers.executionStep() then halt();return end
    if drops.runPriority() then halt(); return end
    if trainers.clownStep() then halt(); return end
    if trainers.coopTick() then halt(); return end
    if trainers.hunt.tick() then halt(); return end
    if trainers.pawnIdle() then return end
    if trainers.npcResume() then return end
    drops.scan(rig())
    if not opt.eventAuto or paused or inBattle() or travelling then drops.pending=nil end
    if travelling then halt(); return end
    if (dance.on or karoo.on) and not inBattle() then halt(); return end
    if not active then return end
    local root,h=rig()
    performance(false)
    showPlayers(root)
    if not inBattle() or not opt.weaken then soften.state=nil end
    if not inBattle() or not (opt.battle or trainers.eventFight or trainers.hunt.session) then recovery.pp=nil; recovery.spent=nil end
    if not inBattle() and (target or lastBattle) then resetBattle() end
    if trainers.wildModeStep() then return end
    if trainers.prompt(at(mainUI("ConfirmBox_Ui"),"Box")) then return end
    if trainers.advanceBattle() then return end
    if trainers.skipHorde() then return end
    if not paused then recovery.watch() end
    if opt.sideQuest and inBattle() then
        if side.focus and side.focus.Parent and side.groups[opt.sideId] then
            side.seen[side.focus:GetFullName()]=true
            side.goal=nil
        end
        side.focus=nil
        side.refreshAt=0
        side.nextAt=os.clock()+2
    end
    if not opt.farm or (not travelling and not inBattle() and player:GetAttribute("CurrentMap")~="Map3(DawnIsland)") then trainers.seaFarm=nil; trainers.weed=nil end
    if inBattle() and trainers.weed then trainers.weed.aim=nil end
    if trainers.on and inBattle() then
        local ownTrainerBattle=not trainers.eventFight and not trainers.eventLoot and not trainers.raidDrop
            and not trainers.hunt.session and not player:GetAttribute("InRaid")
        if ownTrainerBattle then trainers.noteResponse("battle started") end
        if ownTrainerBattle and trainers.sailing then
            local npc=trainers.sailing.npc
            if npc and npc.Parent and npc:FindFirstChild("HumanoidRootPart") and root and flat(root.Position,npc.HumanoidRootPart.Position)<25 then
                trainers.seen[npc:GetFullName()]=true
            end
            trainers.sailing=nil
        end
        trainers.target=nil; trainers.nextAt=os.clock()+trainers.trainerDelay(3,.3)
    end
    if opt.sideQuest and trainers.on then trainers.stop() end
    if not opt.sideQuest and side.stamp~="" then side.stamp=""; side.reset(); halt() end
    if not inBattle() and trainers.refresh then trainers.refresh(false) end
    if not levelRaid and not trainers.raidDrop and learn.step() then halt(); return end
    if not paused and openStats() then return end
    if not (trainers.eventFight or trainers.raidDrop or trainers.hunt.session or opt.eventAuto or opt.huntClown or trainers.on or opt.farm or opt.battle or opt.sideQuest or opt.catch or opt.talk or opt.swap or opt.ending or opt.collect or #picks()>0) and not paused then
        halt()
        say("Ready")
        return
    end
    if paused then halt(); say("Paused • F8"); return end
    if autoSwap() then halt(); return end
    if not ready() and not inBattle() then
        halt()
        return
    end
    if not root or not h or h.Health<=0 then halt(); say("Waiting for respawn"); return end
    local healing=recovery.pending and not inBattle()
    if not healing and recovery.preflight() then
        halt()
        if recovery.pending then
            trainers.debug("Heal","pending","Target slot exhausted attack PP • returning to heal")
        else
            say(recovery.checking and "Auto Heal • checking party" or "Auto Heal • party unavailable, retrying")
            return
        end
    end
    local confirm=at(mainUI("ConfirmBox_Ui"),"Box")
    if recovery.pending and not inBattle() and visible(confirm) then
        local q=confirm:FindFirstChild("Question",true)
        if visible(q) and q.Text:upper():match("^%s*REMATCH%s*%?%s*$") then
            click(at(confirm,"NoButton"))
            trainers.target=nil
            return
        end
    end
    if visible(confirm) then halt(); if not side.confirm(confirm) then trainers.rematch(confirm) end; return end
    if trainers.on and dialogue() then trainers.noteResponse("dialogue opened"); halt(); trainers.nextAt=os.clock()+trainers.trainerDelay(2,.2); return end
    if inBattle() then halt(); battleStep(); return end
    if dialogue() then halt(); if opt.sideQuest then side.nextAt=os.clock()+1; side.refreshAt=0 end; return end
    if (opt.ending or opt.sideQuest or trainers.on) and visible(at(pg,"Battle","LevelUp_Ui")) then halt(); advance(at(pg,"Battle","LevelUp_Ui")); return end
    if recovery.enabled() then
        if recovery.pending then
            halt()
            if recovery.failed then say("Auto Heal • nurse failed, farming paused"); return end
            if recovery.locked then say("Auto Heal stopped • check nurse, PP and return route"); return end
            if os.clock()<recovery.waitUntil or root.Anchored or h.WalkSpeed<=0 or player:GetAttribute("InCutscene") then return end
            if recovery.last and os.clock()-recovery.last<30 then say("Auto Heal • cooldown"); return end
            local m=currentMap()
            if not m then return end
            if trainers.currentRoomName() then
                local nurse=at(world,"SharedRooms","Room(AniCenter)","Nurse","HumanoidRootPart")
                if not nurse then
                    trainers.debug("Heal","indoor-wait","Waiting for AniCenter nurse",true)
                    return
                end
            end
            if not trainers.currentRoomName() and (not recovery.home or (not recovery.home.inTransit and recovery.home.zone~=m.Name)) then
                recovery.home={cf=player.Character:GetPivot(),zone=m.Name}
            end
            if recovery.home then
                if player.Character:GetAttribute("Surfing") then recovery.home.sea=true end
                recovery.home.inTransit=true
            end
            recovery.locked=true
            trainers.target=nil
            travelTask(function()
                local ok,err=pcall(recovery.run)
                recovery.locked=false
                if recovery.pending and not recovery.failed then recovery.waitUntil=os.clock()+12; say("Auto Heal • retry in 12s") end
                if not ok then warn(tostring(err)) end
            end)
            return
        end
        local m=currentMap()
        if m and not root.Anchored and not trainers.currentRoomName() and not player:GetAttribute("InCutscene") then
            recovery.home={cf=player.Character:GetPivot(),zone=m.Name,sea=player.Character:GetAttribute("Surfing")==true}
        end
    end
    if opt.sideQuest then side.step(root,h); return end
    if opt.eventAuto and drops.step(root,h) then return end
    if trainers.on then trainers.step(root,h); return end
    if opt.fly or (not opt.farm and not opt.sideQuest and not opt.collect) then halt(); say("Ready"); return end
    if (h.WalkSpeed<=0 and not trainers.wildSea()) or root.Anchored then
        halt()
        say("Waiting for movement")
        return
    end
    if opt.farm and trainers.wildTravel(root) then return end
    navigate(root,h)
end
connect(UIS.InputBegan,function(input,processed)
    if input.KeyCode==Enum.KeyCode.F6 then trainers.stopAutoHop();return end
    if UIS:GetFocusedTextBox() then return end
    if input.KeyCode==Enum.KeyCode.End then unload()
    elseif input.KeyCode==Enum.KeyCode.F8 then pause()
    elseif input.KeyCode==Enum.KeyCode.F7 and not processed and inBattle() and ready() then
        local enemy=currentTarget()
        if enemy and os.clock()-seenAt>1.4 and identify(enemy,at(battleUI(),"EnemyPanel"))=="unknown" then
            verified=enemy
            notify("Confirmed normal • "..enemy.Name)
        end
    end
end)
connect(player:GetAttributeChangedSignal("InBattle"),function()
    resetBattle()
    trainers.wild.session=nil
end)
do
    local event=at(game:GetService("ReplicatedStorage"),"Remotes","BattleRemotes","Battle_Start")
    if event then connect(event.OnClientEvent,function()
        trainers.wild.session=nil
        trainers.held,trainers.alerted,trainers.sent,trainers.seenCount=nil,false,false,""
    end) end
end
connect(UIS.WindowFocused,function() if active then performance(false) end end)
connect(Run.PreSimulation,movement)
connect(Run.Heartbeat,function()
    local now=os.clock()
    if active and now>=(trainers.statusBoard.nextAt or 0) then
        trainers.statusBoard.nextAt=now+.5
        if trainers.coop.busyNote and opt.coopRole=="Host" then
            trainers.coopBusyNote(trainers.coopTargets())
        end
        local ok,err=pcall(trainers.statusRefresh)
        if not ok then trainers.debug("Status","refresh",tostring(err)) end
        local divingOK,divingErr=pcall(trainers.refreshDiving,false)
        if not divingOK then trainers.debug("Submarine","status",tostring(divingErr)) end
    end
    if active and loaded and now-(trainers.savedAt or 0)>=5 then
        trainers.savedAt=now
        local ok=pcall(saveConfig)
        if not ok and not trainers.saveFailed then notify("Settings save failed") end
        trainers.saveFailed=not ok
    end
end)
local running=false
connect(Run.Heartbeat,function()
    local now=os.clock()
    if active and (trainers.on or trainers.fastNPCSession) and now>=(trainers.fastNPCPollAt or 0) then
        trainers.fastNPCPollAt=now+.1
        local ok,err=pcall(trainers.fastNPCStep)
        if not ok then trainers.debug("NPC","fast-dialogue",tostring(err),true) end
    end
    if active and player:GetAttribute("BattleKind")~="horde" and now-(trainers.damageUpdatedAt or 0)>=.4 then
        trainers.damageUpdatedAt=now
        local ok,err=pcall(updateDamageLabels)
        if not ok and not env.AquaDamageWarning then env.AquaDamageWarning=true; warn(tostring(err)) end
    end
end)
connect(Run.Heartbeat,function()
    if not active or running then return end
    running=true
    local ok,err=pcall(update)
    if not ok then
        paused=true
        halt()
        say("Stopped • check console")
        warn("[Aqua] "..tostring(err))
    end
    if status~=prevStatus then
        prevStatus=status
        pcall(function()
            win:SetAuthor(status.."    •    F8")
            if status:find("Tip") or status:find("Shiny") or status:find("F7") or not ok then notify(status) end
        end)
    end
    task.wait(moving and 0.1 or 0.32)
    running=false
end)
env.AquaAnimonBoot=nil
print("[Aqua] "..trainers.version.." • 16 tabs ready • Overview",opt.zone,table.concat(species(opt.zone),", "),table.concat(picks(),", "))

