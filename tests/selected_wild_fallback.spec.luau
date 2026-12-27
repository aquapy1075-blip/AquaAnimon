return function(source)
    local start=assert(source:find("function trainers.selectedWildFallback(",1,true))
    local finish=assert(source:find("function trainers.wildModeStep(",start,true))
    local run=assert(loadstring([[return function(ctx)
        local trainers={wild={},shinyCatchAllowed=function() return false end}
        local opt={shinyFilter=ctx.filter}
        local function opponent() return ctx.enemy end
        local function selected(e) return e.Name=="Ice Queen" end
        local function battleUI() return {EnemyPanel=true,Buttons={Catch=ctx.catch}} end
        local function at(a,b,c) if c then return a[b] and a[b][c] end return a[b] end
        local function visible(x) return x end
        local usable=visible
        local function mainUI() return ctx.picker end
        local function identify() return "unknown" end
    ]]..source:sub(start,finish-1)..[[
        return trainers.selectedWildFallback(ctx.kind,"test"),trainers.wild.session
    end]]))()
    local ctx={kind="wild",enemy={Name="Ice Queen",GetAttribute=function(self,k) return self[k] end}}
    assert(not run(ctx))
    ctx.catch=true
    local ok,s=run(ctx)
    assert(ok and s.catchOnly and s.model==ctx.enemy and s.decision=="keep")
    ctx.catch=false;ctx.picker=true
    assert(run(ctx))
    ctx.filter=true
    assert(not run(ctx))
    ctx.filter=false;ctx.kind="horde"
    assert(not run(ctx))
    ctx.kind="wild";ctx.enemy.BattleEnding=true
    assert(not run(ctx))
    ctx.enemy.BattleEnding=false;ctx.enemy.Name="Ice Mage"
    assert(not run(ctx))
    return {passed=7}
end
