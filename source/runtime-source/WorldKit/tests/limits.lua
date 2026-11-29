-- The game's size limits: WorldKit keeps them (the game's own clamp) unless the editor with the setting lifts them
-- (K.lift_limits - review 11-22: a library K.limits that always said yes was replaced by a consumer's function).
local game = dofile('review-tests/reflection/game.lua')
local placeable = {}
function placeable:IsA(class) return class.path:find('PlaceableActor', 1, true) ~= nil end
StaticFindObject = function(path) return game.stub('/Script/CoreUObject.Class', {path = path, IsValid = function() return true end}) end
local R = {valid = function(v) return v end, on = function() end, post = function() end, pre = function() end, native = {},
    asset = function(path) return StaticFindObject(path) end}   -- (the runtime's R.asset: the game's own objects in memory)
local C = {session = function() return {} end, on_session = function() end, CREATIVE_PC = 'PC'}
local M = dofile('candidate/runtime-source/WorldKit/math.lua')
local K = {M = M}
dofile('candidate/runtime-source/WorldKit/objects.lua')(R, C, K, M)
local pc = {}
function pc:DetermineClampActorScale(_, wanted, out) out.ClampedScale = math.max(.5, math.min(4, wanted)) end
game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C', pc)
K.pc = function() return pc end
game.stub('/Script/Engine.Actor', placeable)
local big = K.limitScale(placeable, M.v3(10, 1, .1))
assert(big.X == 4 and big.Y == 1 and big.Z == .5, 'The game\'s limits hold by default')
K.lift_limits(true)
local free = K.limitScale(placeable, M.v3(10, 1, .1))
assert(free.X == 10 and free.Z == .1, 'Lifted: any size')
K.lift_limits(false)
assert(K.limitScale(placeable, M.v3(10, 1, 1)).X == 4, 'Back on')
print('PASS WorldKit size limits: the game\'s by default, lifted only by the editor\'s setting')
