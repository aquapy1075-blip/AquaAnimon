return function(source)
    local function section(a,b)
        local first=assert(source:find(a,1,true))
        return source:sub(first,assert(source:find(b,first,true))-1)
    end
    local run=assert(loadstring([[return function(ctx)
        local UIS={TouchEnabled=ctx.touch}
        local os={clock=function()return ctx.now or 1 end}
        local function say()end
        local task={wait=function()end}
        local game={GetService=function()
            assert(ctx.useTouch)
            return {SendTouchEvent=function(_,_,phase)table.insert(ctx.events,phase) end}
        end}
        local busyUntil,supported,virtual,opt=0,true,true,{}
        local function ready()return true end
        local function usable()return true end
        local function clickable()return {X=12,Y=34} end
        local function getconnections(signal)return {{Function=signal}} end
        local trainers={debug=function()end,press=function()ctx.mouse=true;return true end}
    ]]..section('function trainers.signalClick','trainers.blockedPoints={}')..section('local clickPoints=', 'local templates=')..[[
        local btn={Name="Move1",Activated=function()
            if ctx.fail then error("unsupported") end
            if not ctx.cosmetic then ctx.sent+=1 end
        end,MouseButton1Click=function()ctx.sent+=1 end}
        if ctx.cosmetic then
            btn.GetAttribute=function()return 42 end
            assert(click(btn,nil,true,10) and ctx.sent==0)
            ctx.now=1.95
            assert(not click(btn,nil,true,10))
            ctx.now=2.2
            return click(btn,nil,true,10)
        end
        return click(btn,function()return not ctx.blocked end,true)
    end]]))()
    local c={touch=true,sent=0}
    assert(run(c) and c.sent==1 and not c.mouse)
    c={touch=true,sent=0,blocked=true}
    assert(not run(c) and c.sent==0 and not c.mouse)
    c={touch=true,sent=0,fail=true}
    assert(run(c) and c.sent==1 and not c.mouse)
    c={touch=false,sent=0}
    assert(run(c) and c.mouse and c.sent==0)
    c={touch=true,sent=0,cosmetic=true}
    assert(run(c) and c.sent==1 and not c.mouse)
    c={touch=true,sent=0,cosmetic=true,useTouch=true,events={}}
    assert(run(c) and c.events[1]==0 and c.events[2]==2 and not c.mouse)
    return {passed=6}
end
