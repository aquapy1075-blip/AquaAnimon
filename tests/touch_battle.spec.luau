return function(source)
    local function section(a,b)
        local first=assert(source:find(a,1,true))
        return source:sub(first,assert(source:find(b,first,true))-1)
    end
    local run=assert(loadstring([[return function(ctx)
        local UIS={TouchEnabled=ctx.touch}
        local busyUntil,supported,virtual,opt=0,true,true,{}
        local function ready()return true end
        local function usable()return true end
        local function clickable()return 1 end
        local function getconnections(signal)return {{Function=signal}} end
        local trainers={debug=function()end,press=function()ctx.mouse=true;return true end}
    ]]..section('function trainers.signalClick','trainers.blockedPoints={}')..section('local clickPoints=', 'local templates=')..[[
        local btn={Name="Move1",Activated=function()
            if ctx.fail then error("unsupported") end
            ctx.sent+=1
        end,MouseButton1Click=function()ctx.sent+=1 end}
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
    return {passed=4}
end
