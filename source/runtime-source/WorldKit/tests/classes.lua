-- A class not in memory at the first question is found once it is (live VM2 23.11: K.class kept "not in the game"
-- for the rest of the session); a class found is not asked for again.
local game = dofile('review-tests/reflection/game.lua')
local PATH = '/Game/Blueprints/StaticProps/Placeable/Utility/BP_PlaceableLight.BP_PlaceableLight_C'
local loaded, asks = nil, 0
local R = {valid = function(v) return v end, on = function() end, post = function() end, pre = function() end, native = {},
    asset = function(path) asks = asks + 1; return path == PATH and loaded or nil end}
local C = {session = function() return {} end, on_session = function() end, CREATIVE_PC = 'PC'}
local M = dofile('candidate/runtime-source/WorldKit/math.lua')
local K = {M = M}
StaticFindObject = function() return nil end
dofile('candidate/runtime-source/WorldKit/objects.lua')(R, C, K, M)
assert(K.class(PATH) == nil, 'not in memory yet: none')
loaded = game.stub('/Script/Engine.BlueprintGeneratedClass', {path = PATH})
assert(K.class(PATH) == loaded, 'in memory now: found (a miss is not kept)')
local before = asks
assert(K.class(PATH) == loaded and asks == before, 'a class found is kept')
print('PASS WorldKit classes: a class missing at the first question is found once in memory')
