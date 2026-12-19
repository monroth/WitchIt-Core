-- The session mode decision: one function, every case a package scope relies on. A mod's mode is
-- the mode module that says the session plays it.
local modeOf=dofile('candidate/runtime-source/Core/mode.lua')
local game=dofile('review-tests/reflection/game.lua')
local STATES={B_GameState_C='/Game/Blueprints/Core/B_GameState.B_GameState_C',
 B_ObjectiveGameState_C='/Game/Blueprints/Gamemodes/ObjectiveMode/B_ObjectiveGameState.B_ObjectiveGameState_C',
 B_CreativeGameState_C='/Game/Blueprints/Gamemodes/CreativeMode/B_CreativeGameState.B_CreativeGameState_C'}
local function state(class)
 return game.stub(STATES[class],{GetClass=function() return game.stub('/Script/CoreUObject.Class',{GetFName=function() return {ToString=function() return class end} end}) end})
end
local present=true
local modules={['mod.mode']={plays=function(s) return s.gs:GetClass():GetFName():ToString()=='B_ObjectiveGameState_C' end}}
local map={ids=function() return present and {'mod.mode'} or {} end,spec=function(id) return modules[id] end}
local objective=state('B_ObjectiveGameState_C')
local function session(fields)
 local s={role='host',is_vanilla_session=false,is_creative=false,gs=objective,mode_id='B_ObjectiveGameMode_C'}
 for k,v in pairs(fields) do s[k]=v end
 return s
end
-- Host of a modded server.
assert(modeOf(session{},map)=='mod.mode','A mode module plays the session it says it plays')
assert(modeOf(session{gs=state('B_GameState_C'),mode_id='B_HideAndSeekGameMode_C'},map)=='B_HideAndSeekGameMode_C',
 'A match the module does not play is the native mode')
present=false
assert(modeOf(session{},map)=='B_ObjectiveGameMode_C','A module that is not there is no mode')
present=true
-- A vanilla server is no mode (user 19.12): no mod mode plays it - the host's mode is the game's - and Creative stays
-- Creative (each player's own Creative mods work there; the mods guests need are off in their own views, C.session_of).
assert(modeOf(session{is_vanilla_session=true},map)=='B_ObjectiveGameMode_C','No mod mode plays a vanilla server')
assert(modeOf(session{is_creative=true,is_vanilla_session=true,gs=state('B_CreativeGameState_C')},map)=='creative',
 'Creative on a vanilla server is Creative')
-- Creative.
assert(modeOf(session{is_creative=true,gs=state('B_CreativeGameState_C')},map)=='creative','Modded Creative enables the editor tools')
assert(modeOf(session{role='offline',is_creative=true,is_vanilla_session=true},map)=='creative','Offline Creative is Creative')
-- Clients follow the host's publication; before it arrives they assume vanilla.
assert(modeOf(session{role='client'},map)=='vanilla','Guests wait for the host publication')
assert(modeOf(session{role='client'},map,'mod.mode')=='mod.mode','Guests follow the host')
assert(modeOf(session{role='client'},map,'B_ObjectiveGameMode_C')=='B_ObjectiveGameMode_C')
-- Menus outside a match.
assert(modeOf(session{role='offline'},map)=='none','The main menu is in no mode')
print('PASS session mode: a mod mode by the module\'s word, none on a vanilla server, Creative always Creative, guests follow the host')
