return function(source)
    source=source:gsub('\r\n','\n')
    local checks=0
    local function check(value,message) checks+=1;assert(value,message) end
    local function extract(prefix)
        local first=assert(source:find(prefix,1,true),prefix)
        return source:sub(first,assert(source:find('\nend',first,true))+3)
    end
    local best=assert(loadstring(extract('local function bestMove(')..'\nreturn bestMove'))()
    local helpers=assert(loadstring([[local trainers={}
        local function at(x,key) return x and x[key] end
        local function visible(x) return x and x.visible~=false end
        local soften={hp=function(x) return x.hp end}
        ]]..extract('function trainers.doubleLivePanels(')..'\n'..extract('function trainers.doubleSpreadScore(')..'\nreturn trainers'))()
    local data={Moves={MalevolentShrine={target='allAdjacentFoes'},Fuga={},MultiPunch={multiHit=true},FriendlyFire={target='allAdjacent'}}}
    local function move(id) return {GetAttribute=function() return id end} end
    local panels={{name='one'},{name='two'}}
    local scores={{40,30,40},{60,50,60}}
    local function score(_,panel) local s=scores[panel==panels[1] and 1 or 2];return s[1],s[2],s[3] end
    local spread=helpers.doubleSpreadScore(move('MalevolentShrine'),panels,score,data)
    check(spread.spreadTargets==2 and spread.fallback==100 and spread.low==80 and spread.high==100,'native spread move aggregates both positive foe estimates')
    spread.button='Shrine';spread.pp=5
    local single={button='Fuga',pp=5,fallback=200,low=180,high=200}
    check(best({single,spread},true)=='Shrine','Double prefers a usable two-foe move over a stronger single-target move')
    check(best({single,spread},false)=='Fuga' and best({single,spread})=='Fuga','single fights and raid macro fallback retain the old highest-damage choice')
    spread.pp=0
    check(best({single,spread},true)=='Fuga','empty PP cannot earn spread priority')
    spread.pp=5
    check(not helpers.doubleSpreadScore(move('Fuga'),panels,score,data),'large single-target animations do not become spread moves')
    check(not helpers.doubleSpreadScore(move('MultiPunch'),panels,score,data),'multiple hits on one target are not multiple-target attacks')
    check(not helpers.doubleSpreadScore(move('FriendlyFire'),panels,score,data),'moves that can hit allies are not granted the foe-only preference')
    check(not helpers.doubleSpreadScore(move('MalevolentShrine'),{panels[1]},score,data),'one remaining foe removes spread preference')
    check(not helpers.doubleSpreadScore(move('MalevolentShrine'),panels,score,nil),'missing native move metadata preserves ordinary selection')
    scores={{0,0,0},{60,50,60}}
    local partly=helpers.doubleSpreadScore(move('MalevolentShrine'),panels,score,data)
    partly.pp=5;partly.button='Shrine'
    check(partly.spreadTargets==1 and best({single,partly},true)=='Fuga','one immune foe prevents forced spread preference')
    scores={{0,0,0},{0,0,0}}
    local immune=helpers.doubleSpreadScore(move('MalevolentShrine'),panels,score,data)
    immune.pp=5;immune.button='Shrine'
    check(immune.spreadTargets==0 and best({immune},true)==nil,'fully immune spread moves never become usable attacks')
    scores={{40},{60}}
    local estimated=helpers.doubleSpreadScore(move('MalevolentShrine'),panels,score,data)
    estimated.pp=5;estimated.button='Estimated'
    check(estimated.low==nil and estimated.high==nil and estimated.fallback==100,'missing stats fall back to summed power/type/STAB estimates')
    check(best({single,estimated},true)=='Estimated','unknown damage ranges do not discard verified positive two-foe coverage')
    local stronger={pp=4,button='Stronger spread',fallback=150,low=110,high=130,spreadTargets=2}
    check(best({estimated,stronger},true)=='Stronger spread','multiple spread choices use the ordinary consistent fallback comparison')
    local live=helpers.doubleLivePanels({EnemyPanel={hp=30},EnemyPanel2={hp=0}})
    check(#live==1,'visible zero-HP foe is not counted as a second target')
    check(#helpers.doubleLivePanels({EnemyPanel={hp=30},EnemyPanel2={hp=30,visible=false}})==1,'hidden panels do not create phantom spread targets')
    check(#helpers.doubleLivePanels({EnemyPanel={hp=30},EnemyPanel2={hp=-1}})==1,'HP transition is not treated as a confirmed second target')
    check(source:find('if macro then move,sent=trainers.hunt.pick(moves,list) else move=bestMove(list,dual) end',1,true)~=nil,'Double-only preference never overrides configured raid macros')
    check(source:find('trainers.doubleSpreadScore(v,spreadPanels,scoreMove,moveData)',1,true)~=nil,'runtime uses native metadata and per-foe scoring, not a hardcoded move list')
    return {passed=checks}
end
