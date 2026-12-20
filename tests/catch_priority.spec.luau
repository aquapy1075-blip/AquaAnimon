return function(source)
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local code={'local trainers={}'}
    for _,name in ipairs({'normalizeCatchCells','selectCatchCell','cellInventoryCounts','mergeCatchCells'}) do
        table.insert(code,extract(name))
    end
    local helpers=assert(loadstring(table.concat(code,'\n')..'\nreturn trainers'))()
    local labels={AniCell='AniCell',GreatCell='Great',MasterCell='Master'}
    local priority={'GreatCell','AniCell','MasterCell'}
    local function joined(value) return table.concat(value,',') end
    check(joined(helpers.normalizeCatchCells({},'GreatCell',labels))=='GreatCell','old single-ball setting migrates without adding other types')
    check(joined(helpers.normalizeCatchCells({'MasterCell','Unknown','AniCell','MasterCell'},'GreatCell',labels))=='MasterCell,AniCell','saved order survives while invalid and duplicate types are removed')
    check(#helpers.normalizeCatchCells({},'Unknown',labels)==0,'invalid config cannot silently select a rare ball')
    check(helpers.selectCatchCell(priority,{GreatCell=1,AniCell=99,MasterCell=99})=='GreatCell','first stocked type wins regardless of quantity')
    check(helpers.selectCatchCell(priority,{GreatCell=0,AniCell=2,MasterCell=99})=='AniCell','only exhausted priority one advances to two')
    check(helpers.selectCatchCell(priority,{GreatCell=0,AniCell=0,MasterCell=1})=='MasterCell','priority three is used only after first two are empty')
    check(helpers.selectCatchCell({'AniCell'},{AniCell=0,MasterCell=99})==nil,'unselected rare types never substitute')
    check(helpers.selectCatchCell(priority,{GreatCell=0,AniCell=0,MasterCell=0})==nil,'all exhausted pauses')
    check(helpers.selectCatchCell(priority,nil)==nil,'missing inventory pauses')
    check(helpers.selectCatchCell(priority,{AniCell=3,MasterCell=1})==nil,'unknown higher priority cannot authorize fallback')
    check(helpers.selectCatchCell(priority,{GreatCell=-1,AniCell=3,MasterCell=1})==nil,'invalid higher priority cannot authorize fallback')
    local counts=helpers.cellInventoryCounts({{id='GreatCell',quantity='2'},{id='GreatCell',quantity=3},{id='Berry',quantity=100}},labels)
    check(counts.GreatCell==5 and counts.AniCell==0 and counts.MasterCell==0,'native complete inventory sums stacks and confirms omitted cells empty')
    for _,quantity in ipairs({'?',-1,math.huge,0/0,1.5}) do
        check(helpers.cellInventoryCounts({{id='GreatCell',quantity=quantity}},labels)==nil,'malformed quantity does not become zero')
    end
    check(helpers.cellInventoryCounts({{id='GreatCell'}},labels)==nil,'missing quantity is unknown')
    check(helpers.cellInventoryCounts({false},labels)==nil,'malformed inventory is unknown')
    check(joined(helpers.mergeCatchCells({'MasterCell','AniCell'},{MasterCell=true,AniCell=true,GreatCell=true},{'AniCell','GreatCell','MasterCell'}))=='MasterCell,AniCell,GreatCell','dropdown selection order cannot reshuffle existing priorities')
    check(joined(helpers.mergeCatchCells(priority,{AniCell=true,MasterCell=true},{'AniCell','GreatCell','MasterCell'}))=='AniCell,MasterCell','deselection removes only that type')
    local factory=assert(loadstring([[return function(ctx,helpers)
        local trainers={cellLabels=ctx.labels,selectCatchCell=helpers.selectCatchCell,cellInventoryCounts=helpers.cellInventoryCounts}
        local active=true
        local opt={catchCells={'GreatCell','AniCell'},shinyCells={'MasterCell','AniCell'}}
        local os={clock=function() return ctx.now end}
        local task={spawn=function(fn) table.insert(ctx.jobs,fn) end}
        local remote={IsA=function() return true end,InvokeServer=function() ctx.calls+=1;if ctx.fail then error('offline') end;return ctx.items end}
        local game={GetService=function() return {Remotes={MenuRemotes={Menu_GetInventory=remote}}} end}
        local function at(x,...) for i=1,select('#',...) do if not x then return end;x=x[select(i,...)] end;return x end
        ]]..extract('catchBall')..'\nreturn trainers end'))()
    local ctx={now=100,jobs={},calls=0,labels=labels,items={{id='GreatCell',quantity=0},{id='AniCell',quantity=5},{id='MasterCell',quantity=2}}}
    local t=factory(ctx,helpers)
    check(t.catchBall(false)==nil and #ctx.jobs==1,'inventory request starts asynchronously')
    t.catchBall(false)
    check(#ctx.jobs==1,'pending inventory fetch is single-flight')
    table.remove(ctx.jobs,1)()
    check(t.catchBall(false)=='AniCell' and ctx.calls==1,'normal catches use verified inventory fallback')
    check(t.catchBall(true)=='MasterCell' and ctx.calls==1,'shiny priority is independent and reuses fresh inventory')
    ctx.now=103
    check(t.catchBall(false)==nil and #ctx.jobs==1,'stale stock cannot authorize a throw')
    ctx.now=114
    local ball,reason=t.catchBall(false)
    check(ball==nil and reason:find('timeout',1,true)~=nil and #ctx.jobs==1,'hung fetch reports timeout without stacking requests')
    ctx.fail=true;table.remove(ctx.jobs,1)()
    check(t.catchBall(false)==nil and #ctx.jobs==0,'failed fetch pauses with retry backoff')
    ctx.now=117;ctx.fail=false;t.catchBall(false);table.remove(ctx.jobs,1)()
    check(t.catchBall(false)=='AniCell','inventory recovers after a failed fetch')
    local throw=assert(source:find('remote:FireServer(ball)',1,true))
    check(source:find('trainers.ballInventory=nil',throw,true)~=nil,'throw invalidates stock before another attempt')
    check(source:find('if previous then',1,true)<source:find('local ball,reason=trainers.catchBall',1,true),'pending and shiny one-attempt guards precede inventory selection')
    check(source:find('priorityUI("Shiny Catch Ball","shinyCells","shinyCell")',1,true)~=nil,'shiny priority UI preserves legacy selection')
    check(source:find('priorityUI("Catch Ball","catchCells","catchCell")',1,true)~=nil,'normal priority UI preserves legacy selection')
    local uiFirst=assert(source:find('    local function priorityUI(',1,true))
    local uiLast=assert(source:find('    priorityUI("Shiny Catch Ball"',uiFirst,true))
    local uiFactory=assert(loadstring([[return function(helpers)
        local trainers=helpers
        local opt={catchCell='GreatCell',catchCells={},shinyCell='MasterCell',shinyCells={}}
        local labels={AniCell='Ani',GreatCell='Great',MasterCell='Master'}
        local ids={Ani='AniCell',Great='GreatCell',Master='MasterCell'}
        local names={'Ani','Great','Master'}
        local order={'AniCell','GreatCell','MasterCell'}
        local controls,paragraphs={},{}
        local saves=0
        local function saveConfig() saves+=1 end
        local shiny={Paragraph=function(_,spec)
            local info={desc=spec.Desc,SetDesc=function(self,value) self.desc=value end}
            paragraphs[spec.Title]=info;return info
        end,Dropdown=function(_,spec)
            local control={spec=spec,value=spec.Value}
            function control:Select(value) self.value=value;self.spec.Callback(value) end
            function control:Refresh(value) self.values=value end
            controls[spec.Title]=control;return control
        end}
        ]]..source:sub(uiFirst,uiLast-1)..[[
        priorityUI('Catch Ball','catchCells','catchCell')
        priorityUI('Shiny Catch Ball','shinyCells','shinyCell')
        return {opt=opt,controls=controls,paragraphs=paragraphs}
    end]]))()
    local ui=uiFactory(helpers)
    local choose=ui.controls['Catch Ball'].spec.Callback
    local promote=ui.controls['Catch Ball • move to first'].spec.Callback
    check(joined(ui.opt.catchCells)=='GreatCell' and joined(ui.opt.shinyCells)=='MasterCell','UI migrates separate legacy defaults')
    choose({'Master','Ani','Great'})
    check(joined(ui.opt.catchCells)=='GreatCell,AniCell,MasterCell','UI appends new types in deterministic order, preserving old priority')
    promote('Master')
    check(joined(ui.opt.catchCells)=='MasterCell,GreatCell,AniCell' and ui.opt.catchCell=='MasterCell','promotion updates actual priority and legacy first ball')
    check(ui.paragraphs['Catch Ball order'].desc=='1. Master → 2. Great → 3. Ani','display shows actual consumption order')
    choose({'Ani','Great'})
    check(joined(ui.opt.catchCells)=='GreatCell,AniCell' and ui.opt.catchCell=='GreatCell','removing first ball promotes the next selected type')
    choose({})
    check(joined(ui.opt.catchCells)=='GreatCell,AniCell' and joined(ui.controls['Catch Ball'].value)=='Great,Ani','clearing the last selection restores the visible selection rather than keeping hidden priorities')
    check(joined(ui.opt.shinyCells)=='MasterCell','normal UI edits never change shiny priorities')
    promote('Master')
    check(joined(ui.opt.catchCells)=='GreatCell,AniCell','unselected type cannot be promoted or consumed')
    return {passed=checks}
end
