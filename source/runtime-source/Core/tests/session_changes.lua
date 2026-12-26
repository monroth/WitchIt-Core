-- The real Core session (review 11-22, B1): derived from the game at each moment a fact can change, its listeners
-- told only when one really changed. The role is the world's network mode from the world's first moment (AutoHost
-- asked the game itself because the role once read offline there).
local J=dofile('candidate/runtime-source/WitchItRuntime/Scripts/json.lua')
function FName(s) return s end
function FText(s) return s end
function WitchItNativeUpdater() end
function WitchItNativeUpdateFile() return true end
local game=dofile('review-tests/reflection/game.lua')
local function object(o) o=o or {};local a=tostring(o):match('0x%x+');function o:GetAddress() return a end;return o end
local function class(name) return function() return game.stub('/Script/CoreUObject.Class',{GetFName=function() return {ToString=function() return name end} end}) end end
local function options(mode) return object{GameMode=class(mode)()} end
local WORLD,GAMEMODE,GAMEINSTANCE='/Script/Engine.World','/Game/Blueprints/Core/B_GameMode.B_GameMode_C','/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C'
local GAMESTATE,CREATIVESTATE='/Game/Blueprints/Core/B_GameState.B_GameState_C','/Game/Blueprints/Gamemodes/CreativeMode/B_CreativeGameState.B_CreativeGameState_C'
local PLAYERCONTROLLER='/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C'
local gi=game.stub(GAMEINSTANCE,object{IsCurrentlyInMatch=false})
gi.NextMatchOptions=options('B_HideAndSeekGameMode_C');gi.UsedMatchOptions=gi.NextMatchOptions
local gp=game.stub('/Script/Engine.GameplayStatics',{})
function gp:GetGameInstance() return gi end
function gp:GetGameMode(world) return world.gm end
function gp:GetGameState(world) return world.gs end
game.stub('/Script/Engine.GameplayStatics',gp)
local kismet=game.stub('/Script/Engine.KismetSystemLibrary',{GetProjectSavedDirectory=function() return '/unused' end,
  IsStandalone=function(_,w) return w.standalone==true end,IsServer=function(_,w) return w.server==true end})
local version=game.stub('/Script/PropWitchHuntModule.ProjectVersionBlueprint',{GetProjectVersion=function() return '1.8.0' end})
function StaticFindObject(path)
 if path:find('GameplayStatics',1,true) then return gp end
 if path:find('KismetSystemLibrary',1,true) then return kismet end
 return version
end
-- (the runtime: hooks, events, and the world and local player it follows)
local R={loaded=setmetatable({},{__index=function() return true end}),package_ids={'Core'},prepare_directory=function() end,json=J,base64=dofile('candidate/runtime-source/WitchItRuntime/Scripts/base64.lua'),
 native={on_save=function() end,on_update=function() end},hooks={},events={},config={Core={VanillaServer=false}}}
local world,player
function R.local_player() return world,player end
function R.pre(path,fn) R.hooks['pre'..path]=R.hooks['pre'..path] or {};table.insert(R.hooks['pre'..path],fn) end
function R.post(path,fn) R.hooks['post'..path]=R.hooks['post'..path] or {};table.insert(R.hooks['post'..path],fn) end
R.observe=R.pre
function R.on(event,fn) R.events[event]=R.events[event] or {};table.insert(R.events[event],fn) end
local function emit(event,...) for _,fn in ipairs(R.events[event] or {}) do fn(...) end end
local function call(path,...) for _,fn in ipairs(R.hooks['post'..path] or {}) do fn(...) end end
function R.valid(x) return x and x.valid~=false and x or nil end
function R.settings(id,defaults) R.config[id]=R.config[id] or {};for k,v in pairs(defaults) do if R.config[id][k]==nil then R.config[id][k]=v end end;return R.config[id] end
function R.after() return function() end end
function R.log() end
dofile('candidate/runtime-source/Core/tests/lib/mods.lua')(R)
local C=dofile('candidate/runtime-source/Core/package.lua')(R)
local told,last=0,nil
C.on_session(function(s) told=told+1;last=s end)
assert(told==1,'a listener hears the session once as it registers')

-- A hosted world begins: the role is the host's at once, before a game state or a player (review 11-22: AutoHost
-- asked the game for the role itself, the session once read offline there).
world=game.stub(WORLD,object{server=true,gm=game.stub(GAMEMODE,object()),GetFullName=function() return 'World /Game/Maps/Test.Test' end})
emit('world_begin',world)
assert(told==2 and last.role=='host' and C.owns() and last.pc==nil,'the host from the world\'s first moment')
assert(last.is_vanilla_session,'a server that no mod said more of is a vanilla one')
-- The game's own moments that change nothing: nobody is told again (they were: every mod redid its work, and the rules
-- went to every guest 6-7 times a map).
local UI='/Game/Blueprints/UserInterface/B_IngameUIManager.B_IngameUIManager_C:'
for _=1,3 do
 call(UI..'Initialize',{});call(UI..'ShowHUD',{});call(UI..'ShowTeamSelectionObjective',{})
 call('/Game/Blueprints/Core/B_GameMode.B_GameMode_C:Initialize',world.gm)
end
assert(told==2,'nothing changed: nobody is told')
-- Each real change is told once: the game state arrives, the local player, the options in force.
world.gs=game.stub(GAMESTATE,object{GetClass=class('B_GameState_C')});call(UI..'ShowHUD',{})
assert(told==3 and last.gs==world.gs,'the game state is there')
player=game.stub(PLAYERCONTROLLER,object{GetWorld=function() return world end});emit('local_player',player)
assert(told==4 and last.pc==player,'the local player is there')
call(UI..'ShowHUD',{});assert(told==4)
gi.IsCurrentlyInMatch=true;gi.UsedMatchOptions=options('B_ObjectiveGameMode_C')
call('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:SetIsCurrentlyInMatch',gi)
assert(told==5 and last.mode_id=='B_ObjectiveGameMode_C','the options in force changed')
call('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:SetIsCurrentlyInMatch',gi);assert(told==5)
-- Creative's Playtest: told when it begins and ends, and the playtest listeners with it.
local playtests=0
C.on_playtest(function() playtests=playtests+1 end)
world.gs=game.stub(CREATIVESTATE,object{GetClass=class('B_CreativeGameState_C'),IsPlayTestMode=false});call(UI..'ShowHUD',{})
assert(told==6 and last.is_creative and not last.is_playtest and playtests==0)
local CREATIVE='/Game/Blueprints/Gamemodes/CreativeMode/B_CreativeGameState.B_CreativeGameState_C:'
world.gs.IsPlayTestMode=true;call(CREATIVE..'OnRep_IsPlayTestMode',world.gs);call(CREATIVE..'TogglePlayTestMultiCast',world.gs)
assert(told==7 and last.is_playtest and playtests==1,'Playtest begins: told once')
-- The world ends: told once, offline.
world,player=nil,nil;emit('world_end')
assert(told==8 and last.role=='offline' and last.world==nil,'the world ended')
assert(not last.is_vanilla_session,'no server is no vanilla server: the menu shows the mods\' rules (TODO 414)')
emit('world_end');assert(told==8)
-- A guest's world: a client from its first moment.
world=game.stub(WORLD,object{GetFullName=function() return 'World /Game/Maps/Test.Test' end});emit('world_begin',world)
assert(told==9 and last.role=='client' and C.guest() and not C.owns())
-- What the online session's mods say is a fact too: the join's mod message reaches the session's listeners (UIKit shows
-- it once there is a player).
local entries={}
local advert=J.encode({protocol=3,packages={core='9.9.9',examplemod='0.1.0'},required={examplemod='0.1.0'},vanilla=false,mode='monroth.fap'})
function entries:Contains(k) return k=='WitchItModpack' end
function entries:Find() return {get=function() return {Data={AsString=advert,AsBool=false}} end} end
function entries:ForEach() end
for _,fn in ipairs(R.hooks['pre/Script/OnlineSubsystemBlueprints.OnlineSessionSubsystemJoinSession:JoinSession']) do
 fn({},gi,{},'Game',{Session={SessionSettings={Settings=entries}}})
end
assert(told==10 and last.mode=='monroth.fap' and C.mods.take_message(),'the host\'s mode and the join\'s message are told')
print('PASS session: derived at each moment a fact can change, told only on a real change; the role from the world\'s first moment')
