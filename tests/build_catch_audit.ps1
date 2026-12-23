param([string]$OutputPath = (Join-Path $env:LOCALAPPDATA 'Temp\opencode\Aqua-catch-variant-audit.luau'))
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$source = [IO.File]::ReadAllText((Join-Path $root 'AquaAnimon.luau')).Replace("`r`n", "`n")
function Extract-Function([string]$header) {
    $first = $source.IndexOf($header, [StringComparison]::Ordinal)
    if ($first -lt 0) { throw "Missing function: $header" }
    $last = $source.IndexOf("`nend", $first, [StringComparison]::Ordinal)
    if ($last -lt 0) { throw "Missing function end: $header" }
    return $source.Substring($first, $last + 4 - $first)
}
$first = $source.IndexOf("    local names,seen={},{}\n    trainers.shinyNamesById={}".Replace('\n', "`n"), [StringComparison]::Ordinal)
if ($first -lt 0) { throw 'Missing native name index builder' }
$last = $source.IndexOf('    table.sort(names)', $first, [StringComparison]::Ordinal)
$index = $source.Substring($first, $last - $first)
$safeFirst = $source.IndexOf('    local function safe()', [StringComparison]::Ordinal)
if ($safeFirst -lt 0) { throw 'Missing late attack guard' }
$safeLast = $source.IndexOf("`n    end", $safeFirst, [StringComparison]::Ordinal)
$safe = $source.Substring($safeFirst, $safeLast + 8 - $safeFirst)
$header = @'
-- Read-only: all opts, models and target lists below are isolated test doubles.
local ok,result=pcall(function()
local nativeGame=game
local data=require(nativeGame.ReplicatedStorage.Data.AnimonData)
local opt={battle=true,zone='audit',targets={audit={}}}
local trainers={}
local player={GetAttribute=function() return nil end}
local game={GetService=function() return {Data={AnimonData=data}} end}
local function require(value) return value end
'@
$tail = @'
local currentAuditModel
local function selectedInGroup() return selected(currentAuditModel) end
__WILD_TARGETED__
local function attackAllowed(enemy,kind)
    local drop,macro
    local panel={}
    local function stillHere() return true end
    local function visible() return true end
    local function readRarity() return 'normal' end
    local function confirmedForBattle() return true end
    local function decision() return 'fight' end
__LATE_ATTACK_GUARD__
    return safe()
end
local report={species=0,checks=0,variants=0,failures={}}
for id,entry in pairs(data.Anidex) do
    if type(entry)=='table' and type(entry.name)=='string' then
        report.species+=1
        if entry.model and entry.model~=entry.name then report.variants+=1 end
        local cases={entry.name}
        if type(entry.model)=='string' then table.insert(cases,entry.model) end
        if type(entry.variantName)=='string' then table.insert(cases,entry.variantName) end
        for _,name in ipairs(cases) do
            for _,suffix in ipairs({'',' (Shiny)'}) do
                for _,withId in ipairs({true,false}) do
                    local model={Name=name..suffix,GetAttribute=function(_,key) if key=='ScoutSpecies' and withId then return id end;return nil end}
                    opt.targets.audit={entry.name}
                    report.checks+=1
                    if not selected(model) or trainers.shinySpeciesName(model)~=entry.name then
                        table.insert(report.failures,{id=id,model=model.Name,withId=withId,expected=entry.name})
                    end
                    currentAuditModel=model
                    report.checks+=4
                    if attackAllowed(model,'wild') or attackAllowed(model,'horde') then
                        table.insert(report.failures,{id=id,model=model.Name,error='late attack guard permits selected target'})
                    end
                    if not trainers.wildTargeted('wild',{model=model}) or not trainers.wildTargeted('horde',{}) then
                        table.insert(report.failures,{id=id,model=model.Name,error='wild-mode flee protection misses selected target'})
                    end
                    opt.targets.audit={}
                    report.checks+=1
                    if selected(model) then table.insert(report.failures,{id=id,error='empty selection unexpectedly matches'}) end
                end
            end
        end
    end
end
return report
end)
print('[Aqua catch audit] '..game:GetService('HttpService'):JSONEncode({ok=ok,data=ok and result or tostring(result)}))
'@
$tail = $tail.Replace('__WILD_TARGETED__', (Extract-Function 'function trainers.wildTargeted(')).Replace('__LATE_ATTACK_GUARD__', $safe)
$code = $header + "`n" + $index + "`n" + (Extract-Function 'local function picks(') + "`n" + (Extract-Function 'local function selected(') + "`n" + (Extract-Function 'function trainers.shinySpeciesName(') + "`n" + $tail
[IO.File]::WriteAllText($OutputPath, $code, (New-Object Text.UTF8Encoding($false)))
Write-Output $OutputPath
