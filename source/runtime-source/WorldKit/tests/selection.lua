-- The selection changed: told once a frame by every function of the game's controller that writes SelectedActors
-- (B_CreativePlayerController) - TODO 323: its Delete (HandleDelete) and DeselectMultiple empty the list themselves,
-- unheard, and the windows kept "Replace 5" after the selection was deleted.
local game = dofile('review-tests/reflection/game.lua')
local post, queue = {}, {}
local R = {post = function(p, f) post[p:match(':(.+)$')] = f end, on = function() end, next_frame = function(f) queue[#queue + 1] = f end}
R.call = function(fn, ...) local ok, v = pcall(fn, ...) if ok then return v end; error(v) end
R.valid = function(v) if v ~= nil and (type(v) ~= 'table' or v.IsValid == nil or v:IsValid()) then return v end end
local function frame() local q = queue; queue = {}; for _, f in ipairs(q) do f() end end
local K = {}
local CREATIVE_PC = '/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C'
local pc = game.stub(CREATIVE_PC, {IsValid = function() return true end, IsLocalController = function() return true end})
local session = {is_creative = true, pc = pc}
StaticFindObject = function(path) return game.stub('/Script/CoreUObject.Class', {IsValid = function() return true end, path = path}) end
dofile('candidate/runtime-source/WorldKit/objects.lua')(R, {session = function() return session end, CREATIVE_PC = CREATIVE_PC}, K, dofile('candidate/runtime-source/WorldKit/math.lua'))
local told = 0
K.on_selection(function(who) assert(who == pc); told = told + 1 end)
for _, fn in ipairs({'SelectActor', 'SelectMultiple', 'DeselectSingleActor', 'DeselectMultipleActors', 'DeselectMultiple', 'HandleDelete', 'ChangePlayerMode'}) do
    assert(post[fn], 'the game\'s ' .. fn .. ' is heard')
    local was = told
    post[fn](pc); post[fn](pc)
    assert(told == was, 'told a frame later')
    frame()
    assert(told == was + 1, fn .. ': told once')
end
print('PASS selection: every game function that changes it tells it, once a frame')
