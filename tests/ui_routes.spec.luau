return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local first=assert(source:find('\nlocal groups={',1,true))
    local last=assert(source:find('\nlocal icons=',first,true))
    local groups=assert(loadstring(source:sub(first,last-1)..'\nreturn groups'))()
    first=assert(source:find('local sections={',last,true))
    last=assert(source:find('\nlocal function invoke(',first,true))
    local code=source:sub(first,last-1)
    local route,sections=assert(loadstring([[local function section(page,title,column)
        local value={title=title,column=column}
        table.insert(page.sections,value)
        return value
    end
    ]]..code..'\nreturn route,sections'))()
    local names={}
    for _,group in ipairs(groups) do
        for _,name in ipairs(group[2]) do check(not names[name],'sidebar names are unique: '..name);names[name]=true end
    end
    local registered={}
    for name in source:gmatch('win:Tab%(%{Title="([^"]+)"') do
        registered[name]=true
        check(names[name],'each content tab has a real sidebar link: '..name)
        check(type(sections[name])=='table','each content tab has an explicit layout schema: '..name)
        local page={name=name,groups={},sections={}}
        local ok=pcall(route,page,'Smoke check')
        check(ok and page.target~=nil,'production routing builds a first control without crashing: '..name)
    end
    check(registered.Overview and groups[1][2][1]=='Overview','Overview is reachable at the top of the sidebar')
    local page={name='Overview',groups={},sections={}}
    route(page,'Live status')
    check(page.target.column==1,'Overview current activity occupies the first column')
    route(page,'World & events')
    check(page.target.column==2,'Overview world events occupy the second column')
    route(page,'Reading this panel')
    check(page.target.title=='Help','Overview explanation has a deliberate layout destination')
    local future={name='Future tab',groups={},sections={}}
    check(pcall(route,future,'New control') and future.target~=nil,'unregistered future layout falls back instead of ipairs(nil)')
    return {passed=checks}
end
