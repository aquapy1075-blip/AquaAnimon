return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local code={'local trainers={raidBosses={"Ant King","Blood Commander"},wild={labels={"Shiny Mode","Item Mode"}}}'}
    for _,name in ipairs({'normalizeHealSlots','buildRaidProfile','normalizeWildModes','normalizeRaidTargets','coopUsernameValid','normalizeCoopMembers','exportConfigData','prepareConfigImport','writeConfigImport'}) do table.insert(code,extract(name)) end
    table.insert(code,'return trainers')
    local helpers=assert(loadstring(table.concat(code,'\n')))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function config()
        return {battle=true,healSlot=1,healSlots={1},coopRole='Member',coopPeerId=555,coopPeerName='Partner',coopMembers={},paused=false,
            dropWebhook='private-channel-secret',rollAbilities={},wildModes={'Shiny Mode'},raidTargets={'Ant King'},dropTargets={'Ant King'},
            npcChoices={Town={'Trainer'}},targets={Town={'Unit'}},huntVisited={server=123},healLocations={Town={1,2,3}},
            raidProfiles={['Raid/Ant King']={ids={987},units={{name='Unit',moves={'Move1'},order='11111'}}}},custom='ABCDEF',
            pawnAuto=false,pawnMode='Remote',pawnItems={'Potion'},pawnRarities={'common'},pawnQuantity=1,pawnReserve=100,
            pawnDone={quick=7200},pawnLedger={receipt={endsAt=7200,bought=1,pending=false}},pawnRetryAfter=0}
    end
    local current=config()
    local document=helpers.exportConfigData(current,123,'v2.2.31')
    check(document.format=='AquaAnimonConfig' and document.schema==1 and document.userId==123,'export records format/schema and the owning account')
    check(not document.settings.dropWebhook and current.dropWebhook=='private-channel-secret','clipboard export excludes webhook without mutating current config')
    check(document.settings.raidProfiles['Raid/Ant King'].units[1].order=='11111','same-account export contains saved teams and macros')
    local imported=assert(helpers.prepareConfigImport(document,current,123))
    check(imported.paused==true and imported.battle==true,'import keeps settings but starts paused')
    check(imported.dropWebhook=='private-channel-secret','import preserves the destination webhook privately')
    check(imported.raidProfiles['Raid/Ant King'].ids[1]==987 and imported.raidProfiles['Raid/Ant King'].units[1].order=='11111','same-account import preserves Animon IDs and macro sequence')
    check(imported.pawnDone.quick==7200 and imported.pawnLedger.receipt.bought==1,'config transfer preserves processed shop rotations and receipts to prevent duplicate purchases')
    imported.raidProfiles['Raid/Ant King'].units[1].order='2'
    check(current.raidProfiles['Raid/Ant King'].units[1].order=='11111','imported nested data cannot mutate original settings')
    check(not helpers.prepareConfigImport(document,current,999),'another Roblox account cannot import account-bound team IDs')
    check(not helpers.prepareConfigImport({format='other',schema=1,userId=123,settings={}},current,123),'foreign format is rejected')
    local function documentWith(key,value)
        local d=helpers.exportConfigData(config(),123,'v2.2.31');d.settings[key]=value;return d
    end
    check(not helpers.prepareConfigImport(documentWith('battle','true'),current,123),'scalar type mismatch is rejected')
    check(not helpers.prepareConfigImport(documentWith('raidTargets',{true}),current,123),'malformed target lists are rejected')
    check(not helpers.prepareConfigImport(documentWith('targets',{Town=true}),current,123),'invalid nested selections are rejected')
    check(not helpers.prepareConfigImport(documentWith('healLocations',{Town={1,2}}),current,123),'invalid saved coordinates are rejected')
    check(not helpers.prepareConfigImport(documentWith('huntVisited',{server='time'}),current,123),'invalid server history cannot break hop scheduling')
    check(not helpers.prepareConfigImport(documentWith('custom','not-a-color'),current,123),'custom color is checked before Color3 conversion')
    check(not helpers.prepareConfigImport(documentWith('healSlot',0),current,123),'invalid party slot is rejected')
    local multi=assert(helpers.prepareConfigImport(documentWith('healSlots',{2,4}),current,123))
    check(multi.healSlots[1]==2 and multi.healSlots[2]==4 and multi.healSlot==2,'multiple selected heal slots import and mirror the first slot')
    local legacy=assert(helpers.prepareConfigImport(documentWith('healSlots',nil),current,123))
    check(legacy.healSlots[1]==1 and #legacy.healSlots==1,'older exports without a slot list fall back to the single slot')
    for _,bad in ipairs({{},{1,1},{0},{6},{1.5},{'1'},{1,2,3,4,5,6}}) do
        check(not helpers.prepareConfigImport(documentWith('healSlots',bad),current,123),'invalid heal slot list is rejected')
    end
    check(not helpers.prepareConfigImport(documentWith('healSlots',true),current,123),'non-table heal slot list is rejected')
    check(not helpers.prepareConfigImport(documentWith('coopRole','Unknown'),current,123),'invalid co-op role is rejected')
    check(not helpers.prepareConfigImport(documentWith('coopPeerId',-1),current,123),'invalid partner ID is rejected')
    local function coopDoc(role,peerId,peerName,members)
        local d=helpers.exportConfigData(config(),123,'v2.2.31')
        d.settings.coopRole=role;d.settings.coopPeerId=peerId;d.settings.coopPeerName=peerName;d.settings.coopMembers=members
        return d
    end
    local members={{id=2,name='Alpha'},{id=3,name='Beta'},{id=4,name='Gamma'}}
    local hostImport=assert(helpers.prepareConfigImport(coopDoc('Host',2,'Alpha',members),current,123))
    check(#hostImport.coopMembers==3 and hostImport.coopMembers[3].id==4 and hostImport.coopMembers[3].name=='Gamma','Host import keeps all configured Members')
    check(hostImport.coopPeerId==2 and hostImport.coopPeerName=='Alpha','Host legacy peer fields mirror the first Member')
    local legacyHost=assert(helpers.prepareConfigImport(coopDoc('Host',555,'Partner',nil),current,123))
    check(#legacyHost.coopMembers==1 and legacyHost.coopMembers[1].id==555 and legacyHost.coopPeerId==555,'legacy single-partner Host export migrates to a one-Member roster')
    local hostNoMembers=assert(helpers.prepareConfigImport(coopDoc('Host',0,'',nil),current,123))
    check(#hostNoMembers.coopMembers==0 and hostNoMembers.coopPeerId==0 and hostNoMembers.coopPeerName=='','unconfigured Host export imports with an empty roster')
    local memberImport=assert(helpers.prepareConfigImport(coopDoc('Member',555,'Partner',{}),current,123))
    check(#memberImport.coopMembers==0 and memberImport.coopPeerId==555 and memberImport.coopPeerName=='Partner','Member import stores only its Host target')
    local noCoop=helpers.exportConfigData(config(),123,'v2.2.31')
    noCoop.settings.coopRole=nil;noCoop.settings.coopPeerId=nil;noCoop.settings.coopPeerName=nil;noCoop.settings.coopMembers=nil
    local kept=assert(helpers.prepareConfigImport(noCoop,current,123))
    check(kept.coopRole=='Member' and kept.coopPeerId==555 and kept.coopPeerName=='Partner','export without co-op fields preserves destination co-op settings')
    local offImport=assert(helpers.prepareConfigImport(coopDoc('Off',0,'',{}),current,123))
    check(offImport.coopRole=='Off' and #offImport.coopMembers==0 and offImport.coopPeerId==0,'Off export clears co-op targets instead of keeping stale destination settings')
    for _,bad in ipairs({
        {{id=123,name='Alpha'}},
        {{id=2,name='Alpha'},{id=2,name='Beta'}},
        {{id=2,name='Alpha'},{id=3,name='alpha'}},
        {{id=2,name='A'}},
        {{id=2,name='Bad Name'}},
        {{id=2.5,name='Alpha'}},
        {{id=0,name='Alpha'}},
        {{id=5,name='Alpha'},{id=6,name='Beta'},{id=7,name='Gamma'},{id=8,name='Delta'},{id=9,name='Echo'},{id=10,name='Foxtrot'},{id=11,name='Golf'},{id=12,name='Hotel'}},
        {['1']={id=2,name='Alpha'}},
        {'Alpha'},
    }) do
        check(not helpers.prepareConfigImport(coopDoc('Host',2,'Alpha',bad),current,123),'invalid Host Member roster is rejected')
    end
    check(not helpers.prepareConfigImport(coopDoc('Host',555,'Partner','bad'),current,123),'non-table Member roster is rejected')
    check(not helpers.prepareConfigImport(coopDoc('Host',555,'A',nil),current,123),'undersized legacy partner name is rejected')
    local memberTeam=assert(helpers.prepareConfigImport(coopDoc('Member',555,'Partner',members),current,123))
    check(#memberTeam.coopMembers==3 and memberTeam.coopPeerId==555,'Member import preserves Host plus other Members')
    check(not helpers.prepareConfigImport(coopDoc('Member',2,'Alpha',members),current,123),'Member import rejects Host repeated as another Member')
    check(not helpers.prepareConfigImport(coopDoc('Member',555,'A',{}),current,123),'Member import rejects an invalid Host username')
    check(not helpers.prepareConfigImport(documentWith('pawnQuantity',0),current,123),'invalid shop quantity is rejected')
    check(not helpers.prepareConfigImport(documentWith('pawnMode','unknown'),current,123),'invalid purchase mode is rejected')
    check(not helpers.prepareConfigImport(documentWith('pawnLedger',{bad={endsAt=7200,bought=1,pending='yes'}}),current,123),'malformed pending purchase records are rejected')
    local bad=config().raidProfiles
    bad['Raid/Ant King'].units[1].order='15'
    check(not helpers.prepareConfigImport(documentWith('raidProfiles',bad),current,123),'invalid macro digit is rejected without changing teams')
    bad=config().raidProfiles;bad['Raid/Ant King'].ids={}
    check(not helpers.prepareConfigImport(documentWith('raidProfiles',bad),current,123),'incomplete saved teams are rejected')
    imported=assert(helpers.prepareConfigImport(documentWith('dropWebhook','incoming-secret'),current,123))
    check(imported.dropWebhook=='private-channel-secret','pasted JSON cannot replace the private webhook')
    local deep={};local cursor=deep
    for _=1,15 do cursor.child={};cursor=cursor.child end
    check(not helpers.prepareConfigImport(documentWith('extra',deep),current,123),'excessively nested JSON is rejected')
    check(not helpers.prepareConfigImport(documentWith('extra',string.rep('x',8193)),current,123),'oversized strings are rejected')

    local function storage(options)
        local files=options.empty and {} or {config='OLD'}
        local once=false
        local io={exists=function(path) return files[path]~=nil end,read=function(path) return files[path] end,
            write=function(path,text)
                if options.backupFail and path=='backup' then error('backup failed') end
                if options.partial and path=='config' and not once then once=true;files[path]='PARTIAL';error('disk write failed') end
                files[path]=text
            end}
        return files,io
    end
    local files,io=storage({})
    check(helpers.writeConfigImport('NEW','config','backup',io),'valid import writes config successfully')
    check(files.config=='NEW' and files.backup=='OLD','old config is backed up before it is replaced')
    files,io=storage({backupFail=true})
    check(not helpers.writeConfigImport('NEW','config','backup',io) and files.config=='OLD','backup failure leaves current config untouched')
    files,io=storage({partial=true})
    check(not helpers.writeConfigImport('NEW','config','backup',io) and files.config=='OLD' and files.backup=='OLD','partial write is rolled back from the original bytes')
    files,io=storage({empty=true,partial=true})
    check(not helpers.writeConfigImport('NEW','config','backup',io,'CURRENT') and files.config=='CURRENT','missing config file still recovers the in-memory snapshot on write failure')
    check(source:find('button(perf,"Export Config"',1,true)~=nil and source:find('Title="Import Config JSON"',1,true)~=nil,'Settings exposes clipboard export and paste input')
    check(source:find('trainers.configImportText=tostring(value)',1,true)~=nil,'pasting JSON stages it without changing saved config')
    check(source:find('if trainers.importing then return end',1,true)~=nil,'autosave cannot overwrite an import while reloading')
    check(source:find('loaded=false\n        trainers.configImportText=nil',1,true)~=nil,'unloading the old controller cannot write stale settings after import')
    local uiStart=assert(source:find('do\n    button(perf,"Export Config"',1,true))
    local uiEnd=assert(source:find('button(perf,"Unload Aqua',uiStart,true))
    local uiFactory=assert(loadstring([[return function(ctx,helpers)
        local trainers=table.clone(helpers)
        trainers.version='v2.2.31';trainers.hunt={}
        trainers.configSnapshot=function() return ctx.current end
        local paused,loaded=false,true
        local travelling=false
        local recovery={}
        local player={UserId=123,GetAttribute=function() return false end}
        local function inBattle() return false end
        local function halt() ctx.halted=true end
        local function notify(message) ctx.notice=message end
        local function say(message) ctx.status=message end
        local function setclipboard(text) ctx.clipboard=text end
        local file='config'
        local function isfile(path) return ctx.files[path]~=nil end
        local function readfile(path) return ctx.files[path] end
        local function writefile(path,text) ctx.files[path]=text end
        local http={JSONEncode=function(_,data) ctx.encoded=data;return 'ENCODED' end,
            JSONDecode=function() return ctx.document end,GenerateGUID=function() return 'GUID' end}
        local task={defer=function(fn) ctx.deferred=fn end}
        local function button(_,title,_,callback) ctx.buttons[title]=callback end
        local perf={Input=function(_,options) ctx.input=options.Callback end}
        ]]..source:sub(uiStart,uiEnd-1)..[[
        ctx.state=function() return paused,loaded,trainers.importing end
    end]]))()
    local ui={current=config(),files={config='OLD'},buttons={}}
    ui.document=helpers.exportConfigData(config(),123,'v2.2.31')
    uiFactory(ui,helpers)
    ui.buttons['Export Config']()
    check(ui.clipboard=='ENCODED' and ui.encoded.settings.dropWebhook==nil,'actual Export button encodes the sanitized envelope into clipboard')
    ui.input('PASTED')
    check(ui.files.config=='OLD' and not ui.deferred,'actual paste callback only stages text until Import button is clicked')
    ui.buttons['Import Config']()
    local isPaused,isLoaded,importing=ui.state()
    check(ui.files.config=='ENCODED' and ui.files['AquaAnimon_before_import_123_GUID.json']=='OLD','actual Import button backs up and saves the pasted settings')
    check(isPaused and not isLoaded and importing and ui.halted and type(ui.deferred)=='function','actual Import button pauses automation and prevents stale writes before deferred reload')
    return {passed=checks}
end
