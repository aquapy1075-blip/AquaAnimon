return function(source)
    source=source:gsub('\r\n','\n')
    local first=assert(source:find('function side.approach(',1,true))
    local fn=source:sub(first,assert(source:find('\nend',first,true))+3)
    local factory=assert(loadstring([[return function(ctx)
        local side,opt,player,world=ctx.side,ctx.opt,ctx.player,ctx.world
        local CFrame,Vector3,RaycastParams=ctx.CFrame,ctx.Vector3,ctx.RaycastParams
        local os={clock=function() return 10 end}
        local function halt() ctx.halts+=1 end
        local function say() end
        local function go() ctx.walks+=1 end
        local function fireclickdetector() ctx.clicks+=1 end
        ]]..fn..'\nreturn side.approach end'))()
    local n=0
    local function check(v,msg) n+=1;assert(v,msg) end
    local function setup()
        local v={X=4,Y=3,Z=0}
        setmetatable(v,{__sub=function() return {Magnitude=80} end,__add=function() return v end})
        local c={side={attempts=0},opt={sideId='adaptation'},player={Character={}},halts=0,walks=0,clicks=0}
        c.Vector3={new=function() return v end,zero={}}
        c.CFrame={new=function() return {} end,lookAt=function() return 'teleported' end}
        c.RaycastParams={new=function() return {} end}
        c.ground={Position=v,Normal={Y=1}}
        c.world={Raycast=function() return c.ground end}
        c.side.wait=function(msg) c.wait=msg end
        local part={CFrame=setmetatable({},{__mul=function() return {Position=v} end})}
        function part:GetPivot() return self.CFrame end
        part.CFrame.Position=v
        local npc={Name='ShadowTrainer1'}
        function npc:FindFirstChild() return part end
        function npc:FindFirstChildWhichIsA(kind)
            if kind=='ClickDetector' then return {MaxActivationDistance=15} end
        end
        c.npc=npc;c.root={Position=v};c.h={MoveTo=function() c.walks+=1 end}
        return c,factory(c)
    end
    local c,approach=setup()
    approach(c.npc,c.root,c.h,false)
    check(c.root.CFrame=='teleported','distant Adaptation NPC approach teleports')
    check(c.walks==0 and c.clicks==0,'teleport does not walk or click before position settles')
    check(c.root.AssemblyLinearVelocity==c.Vector3.zero and c.side.nextAt==11,'placement clears velocity and waits one tick')
    c,approach=setup();c.ground=nil
    approach(c.npc,c.root,c.h,false)
    check(c.root.CFrame==nil and c.walks==0 and c.wait~=nil,'missing ground neither teleports nor falls back to walking')
    c,approach=setup();c.ground.Normal.Y=0.3
    approach(c.npc,c.root,c.h,false)
    check(c.root.CFrame==nil and c.side.nextAt==15,'steep ground backs off')
    c,approach=setup();c.opt.sideId='other'
    approach(c.npc,c.root,c.h,false)
    check(c.walks==0 and c.root.CFrame=='teleported','all side quest NPC navigation uses teleport')
    c,approach=setup()
    approach(c.npc,c.root,c.h,true)
    check(c.walks==0 and c.root.CFrame=='teleported','distant room entry triggers teleport nearby')
    c,approach=setup()
    getmetatable(c.root.Position).__sub=function() return {Magnitude=6} end
    approach(c.npc,c.root,c.h,true)
    check(c.walks==1 and c.root.CFrame==nil,'nearby room trigger keeps final native movement')
    return {passed=n}
end
