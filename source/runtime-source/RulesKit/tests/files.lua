-- The mods' rules saved and loaded beside the game's rules files (files.lua over a rulebook stand-in).
local game=dofile('review-tests/reflection/game.lua')
local base=arg and arg[1] or 'candidate/runtime-source/'
local hooks,files={},{}
local R={prepare_directory=function() end,log=function() end,pre=function() end,post=function(path,fn) hooks[path:match(':(.+)$')]=fn end}
local session={mode='none',role='offline'}
local C={owns=function(s) return (s or session).role~='client' end,files={write_json=function(rel,value) files[rel]=value end,read_json=function(rel) return files[rel] end}}
function C.scoped(applies)
    return {post=function(path,fn) R.post(path,function(...) if applies(session) then return fn(...) end end) end}
end
-- (the hooked object: the Save/Load Game Rules page)
local page=game.stub('/Game/UserInterface/Play/GameRules/WB_SaveLoadGameRules.WB_SaveLoadGameRules_C',{})
local stored,loaded='saved',{}
local K={sections=function() return {Mod=stored} end,load_sections=function(value) loaded[#loaded+1]=value.Mod or 'defaults' end}
dofile(base..'RulesKit/files.lua')(R,C,K)
hooks.OnSaved(page,'Fun')
assert(files['RulesKit/rules/Fun.json'].Mod=='saved','Saving writes each mod\'s section under the native name')
hooks.SaveFileLoaded(page,{ToString=function() return 'Fun' end})
assert(loaded[1]=='saved','Loading gives each mod its section')
hooks.SaveFileLoaded(page,'Old')
assert(#loaded==1,'A native file with no mods\' rules beside it leaves them as they are (user 11-21)')
hooks.ResetRules(page)
assert(loaded[2]=='defaults','Reset loads the defaults')
files['RulesKit/rules/Removed.json']={Gone={kept=true},Mod='old'}
hooks.SaveFileLoaded(page,'Removed')
assert(loaded[3]=='old','A section of a removed mod is ignored')
hooks.OnSaved(page,'Removed')
assert(files['RulesKit/rules/Removed.json'].Gone.kept and files['RulesKit/rules/Removed.json'].Mod=='saved','Saving over a file keeps a removed mod\'s section')
session.role='client'
hooks.OnSaved(page,'Guest')
assert(not files['RulesKit/rules/Guest.json'],'Guests do not save')
session.role='host';session.is_vanilla_session=true
hooks.OnSaved(page,'Vanilla')
assert(not files['RulesKit/rules/Vanilla.json'],'A vanilla session stays vanilla')
print('PASS: mods\' rules are saved and loaded beside the native rules files')
