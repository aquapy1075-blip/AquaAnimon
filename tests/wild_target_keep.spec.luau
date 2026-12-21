return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local function extractLocal(name)
        local first=assert(source:find('local function '..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    -- Production trainer helper: target species keeps an encounter alive.
    local helperCode=table.concat({
        extractLocal('picks'),extractLocal('selected'),extractLocal('hordeModels'),
        extractLocal('selectedInGroup'),extract('wildTargeted'),
    },'\n')
    local function helperFactory(ctx)
        local code=[[
            return function(ctx)
            local opt=ctx.opt
            local function at(x,...)
                for i=1,select('#',...) do
                    if type(x)~='table' then return nil end
                    x=x[select(i,...)]
                end
                return x
            end
            local game={GetService=function() return {Modules={BattleGuiModules={HordeFx=ctx.fxModule}}} end}
            local function require(module)
                if ctx.failRequire or module==nil then error('module unavailable') end
                return ctx.fx
            end
            local world={GetChildren=function() return ctx.worldChildren or {} end}
            local player={UserId=1}
            local trainers={}
        ]]..helperCode..[[
            return trainers.wildTargeted
            end
        ]]
        return assert(loadstring(code))()(ctx)
    end
    local function model(name,attrs)
        local m={Name=name,attrs=attrs or {}}
        function m:GetAttribute(key) return self.attrs[key] end
        return m
    end
    local function fx(members)
        return {member=function(slot)
            local entry=members[slot]
            if not entry then return nil end
            return {name=entry.Name},entry
        end}
    end
    local own=model('King of Curses',{BattleOwner=1})
    local c={opt={zone='Route 2',targets={['Route 2']={'Hawk Eyes'}}},fx={},fxModule={},worldChildren={own}}
    local targeted=helperFactory(c)
    check(targeted('wild',{model=model('Hawk Eyes')})==true,'selected Hawk Eyes is a protected target before combat')
    check(targeted('wild',{model=model('Pirate Hunter')})==false,'unselected wild encounter is not protected')
    check(targeted('wild',nil)==false,'missing snapshot is not protected')
    c.fx=fx({model('Pirate Hunter'),model('Hawk Eyes')})
    c.worldChildren={own,model('Pirate Hunter'),model('Hawk Eyes')}
    check(targeted('horde',{})==true,'horde containing a selected target is protected')
    c.fx=fx({model('Pirate Hunter'),model('Demon Pirate Hunter')})
    c.worldChildren={own,model('Pirate Hunter'),model('Demon Pirate Hunter')}
    check(targeted('horde',{})==false,'horde without a selected target is not protected')
    c.opt.targets['Route 2']={'King of Curses'}
    c.fx=fx({model('Pirate Hunter'),model('Demon Pirate Hunter')})
    check(targeted('horde',{})==false,'own lead named in Target Species never protects a horde')
    check(targeted('trainer',{model=model('Hawk Eyes')})==false,'non-wild battles never use wild target protection')

    -- Production wildModeStep must not run from a Target Species encounter.
    local runtimePieces={
        extract('normalizeWildModes'),extract('wildModeDecision'),
        extract('wildModeActive'),extract('wildModeStep'),
    }
    local factory=assert(loadstring([[return function(ctx)
        local trainers,opt,player=ctx.trainers,ctx.opt,ctx.player
        local paused=false
        local function inBattle() return ctx.inBattle end
        local function ready() return ctx.ready end
        local function halt() end
        local function say(s) ctx.status=s end
        local function at(x,...) for i=1,select('#',...) do if not x then return end; x=x[select(i,...)] end; return x end
        local function require() return {} end
        local game={GetService=function() return {} end}
        ]]..table.concat(runtimePieces,'\n')..'\nreturn trainers end'))()
    local sctx={inBattle=true,ready=true,runs=0,advances=0,targeted=false,attrs={BattleKind='wild'},
        opt={farm=true,wildModes={'Legend Mode'}}}
    sctx.player={GetAttribute=function(_,name) return sctx.attrs[name] end}
    sctx.facts={['Legend Mode']=false,['Shiny Mode']=false}
    sctx.model=model('Hawk Eyes')
    sctx.trainers={
        wild={labels={'Shiny Mode','Legend Mode','Signature Mode','Item Mode','Horde Mode'}},
        hunt={},
        wildTargeted=function(kind,snapshot) return sctx.targeted==true and kind=='wild' and snapshot~=nil and snapshot.model~=nil end,
    }
    sctx.trainers.wildModeDecision=assert(loadstring('local trainers={wild={labels={}}}\n'
        ..extract('normalizeWildModes')..'\n'..extract('wildModeDecision')..'\nreturn trainers.wildModeDecision'))()
    sctx.trainers.wildSnapshot=function() return {model=sctx.model,facts=sctx.facts,names='Hawk Eyes'} end
    sctx.trainers.advanceBattle=function() sctx.advances+=1 end
    sctx.trainers.hordeAlert=function() end
    sctx.trainers.debug=function() end
    sctx.trainers.shinyCatchAllowed=function() return true end
    sctx.trainers.runFromBattle=function(_,guard)
        sctx.runs+=1
        if sctx.beforeEscape then
            sctx.beforeEscape=false
            sctx.targeted=true
            sctx.guardPassed=guard()
            return true
        end
        sctx.guardPassed=guard==nil or guard()
        return true
    end
    local step=factory(sctx)
    sctx.targeted=false
    check(step.wildModeStep() and sctx.runs==1,'unmatched non-target still runs using wild modes')
    sctx.targeted=true
    check(not step.wildModeStep() and sctx.runs==1,'Target Species match turns would-be run into keep')
    check(step.wild.session and step.wild.session.decision=='keep','kept target session stays in combat')
    sctx.targeted=false
    check(step.wildModeStep() and sctx.runs==2,'removing Target Species restores normal wild mode filtering')
    sctx.targeted=true
    check(not step.wildModeStep(),'modern branch is not needed: keep is computed each step')
    sctx.targeted=false;sctx.beforeEscape=true
    check(step.wildModeStep() and sctx.runs==3 and sctx.guardPassed==false,'a late Target Species match blocks the pending Run guard')
    sctx.attrs.BattleKind='horde'
    sctx.targeted=false
    sctx.trainers.wildTargeted=function(kind) return kind=='horde' end
    step.wild.session=nil;sctx.facts={['Legend Mode']=false,['Shiny Mode']=false}
    check(not step.wildModeStep() and sctx.runs==3,'horde Target Species protection also prevents fleeing')
    check(source:find('session.decision=trainers.wildModeDecision(opt.wildModes,session.facts)',1,true)~=nil,
        'wild mode decision refreshes against the live Target Species list')
    check(source:find('if session.decision=="run" and trainers.wildTargeted and trainers.wildTargeted(kind,session) then session.decision="keep" end',1,true)~=nil,
        'wildModeStep applies Target Species keep')
    return {passed=checks}
end
