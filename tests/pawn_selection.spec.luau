return function(source)
    source=source:gsub('\r\n','\n')
    local function extract(name)
        local first=assert(source:find('function trainers.'..name..'(',1,true))
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local helpers=assert(loadstring('local trainers={}\n'..extract('pawnBulkItems')..'\nreturn trainers'))()
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local definitions={
        A={name='Rare A',rarity='rare'},B={name='Common B',rarity='common'},
        C={name='Epic C',rarity='epic'},D={name='Legend D',rarity='legendary'},E={name='Rare E',rarity='rare'},
    }
    local current={'C','A','A'}
    local all=helpers.pawnBulkItems(current,{'rare','legendary'},definitions,true)
    check(table.concat(all,',')=='A,C,D,E','Select All selects rare and legendary while preserving a hidden epic choice')
    check(table.concat(current,',')=='C,A,A','bulk selection never mutates the old settings list')
    check(table.concat(helpers.pawnBulkItems(all,{'rare','legendary'},definitions,false),',')=='C','Deselect All clears only currently filtered rarities')
    check(table.concat(helpers.pawnBulkItems(all,{},definitions,false),',')=='A,C,D,E','empty rarity filter cannot clear hidden choices')
    check(table.concat(helpers.pawnBulkItems(all,{},definitions,true),',')=='A,C,D,E','empty rarity filter cannot select extra items')
    check(#helpers.pawnBulkItems(all,{'rare','legendary','epic'},definitions,false)==0,'deselecting all displayed rarities can empty the selection')
    check(table.concat(helpers.pawnBulkItems(all,{'rare','legendary'},definitions,true),',')=='A,C,D,E','Select All is sorted, deduplicated and idempotent')
    local factory=assert(loadstring([[return function(ctx,bulk)
        local opt=ctx.opt
        local trainers={pawnBulkItems=bulk,statusChannel=function() return {} end}
        local page={}
        trainers.pawnPage=page
        page.Paragraph=function() return {} end
        page.Input=function() end
        page.Dropdown=function(_,config)
            local control={values=config.Values,selected=config.Value,config=config}
            control.Refresh=function(self,values) self.values=values end
            control.Select=function(self,values)
                self.selected=values
                ctx.callbacks=(ctx.callbacks or 0)+1
                assert(ctx.callbacks<30,'programmatic selection must not recurse')
                config.Callback(values)
            end
            ctx.controls[config.Title]=control
            return control
        end
        local game={GetService=function() return {Data={AnimonData={}}} end}
        local function require() return {Items=ctx.definitions} end
        local function toggle() end
        local function slider() end
        local function notify() end
        local function saveConfig() ctx.saves=(ctx.saves or 0)+1 end
        ]]..extract('pawnSetup')..[[
        trainers.pawnSetup()
        return trainers.pawn
    end]]))()
    local done,ledger={rare=123},{receipt={bought=1}}
    local ctx={definitions=definitions,controls={},opt={pawnItems={'C'},pawnRarities={'rare','legendary'},pawnReserve=0,pawnDone=done,pawnLedger=ledger}}
    factory(ctx,helpers.pawnBulkItems)
    local picker=ctx.controls['Pawn Items To Buy']
    check(picker.values[1]=='Select All' and picker.values[2]=='Deselect All','both actions appear inside the item dropdown')
    check(#picker.values==5,'item list contains the two actions plus only selected rarity items')
    picker.config.Callback({'Select All'})
    check(table.concat(ctx.opt.pawnItems,',')=='A,C,D,E','real dropdown callback applies Select All to both active rarities')
    check(ctx.saves==1 and #picker.selected==3,'bulk change saves once and refreshes the visible selections without callback recursion')
    check(not table.find(picker.selected,'Select All') and not table.find(ctx.opt.pawnItems,'Select All'),'action labels never become selected items or saved purchase IDs')
    picker.config.Callback({['Deselect All']=true})
    check(table.concat(ctx.opt.pawnItems,',')=='C' and #picker.selected==0,'keyed Deselect All clears displayed items and preserves hidden choices')
    ctx.controls['Pawn Item Rarities'].config.Callback({'epic'})
    check(#picker.selected==1 and picker.selected[1]=='[epic] Epic C (C)','changing rarity reveals the preserved hidden choice')
    picker.config.Callback({['Select All']=true})
    check(table.concat(ctx.opt.pawnItems,',')=='C','keyed Select All also works')
    check(ctx.opt.pawnDone==done and ctx.opt.pawnLedger==ledger and done.rare==123 and ledger.receipt.bought==1,'bulk actions do not reset processed stock or purchase receipts')
    return {passed=checks}
end
