return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(name)
        local first=assert(source:find('function drops.'..name..'(',1,true),name)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local factory=assert(loadstring([[return function(ctx)
        local world=ctx.world
        local os={clock=function() return ctx.now end}
        local drops={}
        local trainers={statusBoard={fields={}}}
        local function at(x,...) for i=1,select('#',...) do if not x then return end;x=x[select(i,...)] end;return x end
        ]]..extract('inspect')..'\n'..extract('presentSummary')..'\n'..extract('presentReceipt')..[[
        return drops,trainers.statusBoard
    end]]))()
    local function object(name,class,parent)
        local obj={Name=name,class=class,Parent=parent,children={},attrs={}}
        if parent then parent[name]=obj;table.insert(parent.children,obj) end
        function obj:IsA(kind) return self.class==kind or (kind=='PVInstance' and (self.class=='Model' or self.class=='BasePart')) end
        function obj:GetAttribute(key) return self.attrs[key] end
        function obj:GetChildren() return self.children end
        function obj:FindFirstChild(key,recursive)
            for _,child in ipairs(self.children) do
                if child.Name==key then return child end
                if recursive then local found=child:FindFirstChild(key,true);if found then return found end end
            end
        end
        function obj:FindFirstChildWhichIsA(kind,recursive)
            for _,child in ipairs(self.children) do
                if child:IsA(kind) then return child end
                if recursive then local found=child:FindFirstChildWhichIsA(kind,true);if found then return found end end
            end
        end
        function obj:FindFirstChildOfClass(kind) return self:FindFirstChildWhichIsA(kind) end
        function obj:FindFirstAncestor(key)
            local p=self.Parent
            while p do if p.Name==key then return p end;p=p.Parent end
        end
        return obj
    end
    local world=object('Workspace','Workspace')
    local maps=object('Maps','Folder',world)
    local map=object('Map(Christmas)','Model',maps)
    local folder=object('Present Spawn','Folder',map)
    local present=object('Present','Model',folder)
    local part=object('Ribbon','BasePart',present)
    local click=object('ClickDetector','ClickDetector',present);click.MaxActivationDistance=14
    local hidden=object('Present','Model',folder);object('Body','BasePart',hidden)
    local disabled=object('ClickDetector','ClickDetector',hidden);disabled.MaxActivationDistance=0
    local ctx={world=world,now=100}
    local d,board=factory(ctx)
    local found=d.inspect(click)
    check(found and found.auto and found.title=='Christmas Present' and found.part==part,'native enabled account-specific gift is collectible')
    check(not d.inspect(disabled),'native masked-out gifts are never interacted with')
    check(d.presentSummary()=='Christmas Presents: 1 collectible / 2 loaded spots','overview distinguishes enabled gifts from total loaded spots')
    folder.Name='Present Shop'
    check(not d.inspect(click),'present shop is not a pickup')
    folder.Name='Present Spawn';map.Name='Map2(Shibuya)'
    check(not d.inspect(click),'exact Christmas map scope prevents generic Present models from being collected')
    map.Name='Map(Christmas)';present.Name='ChristmasStarter'
    check(not d.inspect(click),'starter or banner props are not presents')
    present.Name='Present'
    d.presentReceipt('collect',nil)
    check(board.fields.presentReceipt==nil,'a send or malformed receipt never claims collection')
    d.presentReceipt('collect',1)
    check(board.fields.presentReceipt=='Present collected (server confirmed)','server collect receipt updates the central event note')
    d.presentReceipt('full',1)
    check(not d.inspect(click) and d.presentBlockedUntil==160,'full bag pauses present attempts for one minute')
    check(d.presentSummary():find('inventory full',1,true)~=nil,'full inventory appears in the central event status')
    ctx.now=161
    check(d.inspect(click)~=nil,'full inventory backoff expires rather than permanently disabling collection')
    d.presentReceipt('santa',3)
    check(board.fields.presentReceipt=='Santa refreshed present availability','Santa receipt is reported without claiming an item was collected')
    world.Maps=nil
    check(d.presentSummary()=='Christmas Presents: map/spots not loaded','unstreamed map is unknown rather than zero gifts')
    check(source:find('ChristmasPresent_State")',1,true)~=nil,'controller subscribes to native server receipts')
    check(not extract('presentReceipt'):find('FireServer',1,true),'receipt handling never buys, opens or requests presents')
    check(source:find('Snowflakes are Wild reward currency, not ground pickups',1,true)~=nil,'event instructions distinguish reward currency from world pickups')
    return {passed=checks}
end
