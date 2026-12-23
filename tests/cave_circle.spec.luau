return function(source)
    local start=assert(source:find('function trainers.caveStep(',1,true))
    local body=source:sub(start,assert(source:find('\nend',start,true))+3)
    -- Standalone Luau vectors expose magnitude as a function.
    body=body:gsub('%(where%(obj%)%-pos%)%.Magnitude','vector.magnitude(where(obj)-pos)')
    local factory=assert(loadstring([[return function(ctx)
        local map={Name='Map1(Route1Cave)'}
        local Vector3={new=vector.create,zero=vector.create(0,0,0)}
        local cf={PointToWorldSpace=function(_,p)return p end,PointToObjectSpace=function(_,p)return p end}
        local patch={CFrame=cf,Size=vector.create(60,1,40),IsA=function()return true end,IsDescendantOf=function()return true end}
        local bushes={[patch]='Depths'}
        local trainers={}
        local opt={area='Depths',range=250}
        local player={Character={GetPivot=function()end}}
        local os={clock=function()return ctx.time end}
        local Enum={RaycastFilterType={}}
        local RaycastParams={new=function()return {} end}
        local CFrame={new=function(p)return p end}
        local world={Raycast=function(_,p)return {Position=vector.create(p.x,0,p.z),Normal=vector.create(0,1,0)} end,
            Blockcast=function()ctx.calls+=1;return ctx.blocked or ctx.calls==ctx.wall end}
        local function where()return Vector3.zero end
        local function flat(a,b)return vector.magnitude((a-b)*vector.create(1,0,1)) end
        local goal,serial,route,planning,issued,lastPos,lastProgress=nil,0
        local function halt()goal=nil;ctx.goal=nil end
        local function go(_,_,target,failed)
            ctx.path=target
            if ctx.fail then failed();halt() else goal=target end
        end
        local function say()end
        local function drivePath()ctx.goal=goal end
        ]]..body..[[
        return function()trainers.caveStep({Position=ctx.pos},{WalkSpeed=32}) end
    end]]))()
    local ctx={time=0,calls=0,pos=vector.create(0,3,0)}
    local tick=factory(ctx)
    tick()
    local first=ctx.goal
    for i=1,8 do
        ctx.pos=ctx.goal+vector.create(0,3,0)
        ctx.time+=.2
        tick()
        assert(math.abs(vector.magnitude(ctx.goal)-12)<.01)
    end
    assert(vector.magnitude(first-ctx.goal)<.01,'loop closes')
    ctx.time+=.7
    tick()
    assert(vector.magnitude(ctx.goal)<11,'stalled leg shrinks')
    ctx.pos=ctx.goal+vector.create(0,3,0)
    ctx.wall=ctx.calls+1
    tick()
    assert(ctx.calls>ctx.wall and ctx.goal,'reject wall and try alternative')
    ctx.blocked=true
    ctx.pos=ctx.goal+vector.create(0,3,0)
    tick()
    assert(ctx.path and not ctx.goal,'blocked straight legs request a path instead of direct movement')
    local previous=ctx.path
    ctx.time+=3;ctx.fail=true
    tick()
    assert(ctx.path~=previous and not ctx.goal,'timeout rotates candidates and failed path stops safely')
    ctx.blocked=false;ctx.time+=.5
    tick()
    assert(ctx.goal,'movement resumes when a direction clears')
    return {passed=14}
end
