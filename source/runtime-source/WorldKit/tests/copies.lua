-- What the game's place function does not carry (TODO 195, probe VM2 11-22): a copied light gets its original's
-- shadows, being directional and cone angle - after the game's own copy (NotifyDuplicatedActors) and after an undo
-- places a deleted light again; props keep all theirs and are left alone.
local game = dofile('review-tests/reflection/game.lua')
local hooks, pres = {}, {}
local R = {log = function() end, pre = function(p, f) pres[p] = f end, post = function(p, f) hooks[p] = f end,
    on = function() end, next_frame = function(f) f() end}
R.finally = function(fn, after, ...) local r = table.pack(xpcall(fn, debug.traceback, ...)) after() if not r[1] then error(r[2], 0) end return table.unpack(r, 2, r.n) end
R.call = function(fn, ...) return fn(...) end
R.values = function(t) return t end
R.valid = function(v) if v ~= nil and (type(v) ~= 'table' or v.IsValid == nil or v:IsValid()) then return v end end
R.packages = {MapKit = {set_bytes = function() end}, UIKit = {close_colour = function() end, over_colour = function() return false end}}
local LIGHT_PATH = '/Game/Blueprints/StaticProps/Placeable/Utility/BP_PlaceableLight.BP_PlaceableLight_C'
local LIGHT = game.stub('/Script/Engine.BlueprintGeneratedClass', {IsValid = function() return true end, GetFullName = function() return 'BlueprintGeneratedClass ' .. LIGHT_PATH end})
StaticFindObject = function(p)
    if p == LIGHT_PATH then return LIGHT end
    if p == '/Script/Engine.Default__KismetSystemLibrary' then
        return game.stub('/Script/Engine.KismetSystemLibrary', {GetPrimaryAssetIdFromClass = function() return {PrimaryAssetName = {ToString = function() return 'BP_PlaceableLight' end}} end})
    end
end
R.native = {on_input = function() end, key_down = function() return false end}
R.assets, R.asset = function() end, function(path) return StaticFindObject(path) end   -- (the runtime's: the game's own objects in memory)
local n = 0
local function light(o)
    n = n + 1
    local id = n
    local a = {CastsShadows = o.shadows, IsDirectional = o.directional, DirectionalLightAngle = o.angle,
        Color = {X = 1, Y = 1, Z = 1}, SavedMaterialIndices = {}}
    function a:IsValid() return true end
    function a:IsA(c) return c == LIGHT end
    function a:GetClass() return LIGHT end
    function a:GetAddress() return id end
    function a:GetFullName() return 'BP_PlaceableLight_C /Game/Level.Level:PersistentLevel.BP_PlaceableLight_C_' .. id end
    function a:K2_GetActorLocation() return {X = 0, Y = 0, Z = 0} end
    function a:K2_GetActorRotation() return {Pitch = 0, Yaw = 0, Roll = 0} end
    function a:GetActorScale3D() return {X = 1, Y = 1, Z = 1} end
    return game.stub(LIGHT_PATH, a)
end
local barrel = light({})
function barrel:IsA() return false end
local placed, calls = {}, {}
local pc = {PlacedActors = setmetatable({}, {__index = function(_, i) return placed[i] end})}
function pc.PlacedActors:GetArrayNum() return #placed end
function pc:ChangeCastShadowsServer(v, a) calls[#calls + 1] = {'shadows', v, a} end
function pc:ChangeDirectionalLightServer(v, a) calls[#calls + 1] = {'directional', v, a} end
function pc:ChangeDirectionalLightAngleServer(v, a) calls[#calls + 1] = {'angle', v, a} end
function pc:DeleteMultipleServer() end
function pc:DeselectMultipleActors() end
function pc:PlaceActorServer() placed[#placed + 1] = light({shadows = true, directional = false, angle = 45}) end
pc.SelectedActors = {}
game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C', pc)
local C = {session = function() return {pc = pc, is_creative = true} end, owns = function() return true end,
    CREATIVE_PC = '/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C',
    CREATIVE_GS = '/Game/Blueprints/Gamemodes/CreativeMode/B_CreativeGameState.B_CreativeGameState_C'}
local K = dofile('candidate/runtime-source/WorldKit/package.lua')(R, C)
K.selection = function() return {} end
local function wrap(x) return {get = function() return x end} end
local function map(list) return {ForEach = function(_, fn) for _, p in ipairs(list) do fn(wrap(p[1]), wrap(p[2])) end end} end

-- The game's own copy: the copy (its defaults) gets the original's three settings; a prop is left alone.
local original = light({shadows = false, directional = true, angle = 33})
local copy = light({shadows = true, directional = false, angle = 45})
hooks[C.CREATIVE_GS .. ':NotifyDuplicatedActors'](nil, map({{original, copy}, {barrel, light({})}}))
assert(#calls == 3, 'three editor calls for the one light, none for the prop')
local got = {}
for _, c in ipairs(calls) do assert(c[3] == copy, 'given to the copy, not the original'); got[c[1]] = c[2] end
assert(got.shadows == false and got.directional == true and got.angle == 33, "the copy gets the original's settings")

-- Undo of a delete places the light again with the game's place function, then gives it back its settings.
calls = {}
local gone = light({shadows = false, directional = true, angle = 20})
K.delete(pc, {gone})
K.undo.last(pc)
local back = placed[#placed]
got = {}
for _, c in ipairs(calls) do if c[3] == back then got[c[1]] = c[2] end end
assert(got.shadows == false and got.directional == true and got.angle == 20, 'a light placed again by undo has its settings back')

-- TODO 314: a player's copy (the palette's Ctrl+drag). The game empties PlacedActors, makes the copies, tells the
-- pairs, and never selects them: WorldKit asks the game's own ConfirmDuplicateMultipleServer to select the copies and
-- go on dragging them; the copy is one step of the undo, and the undo takes the copies away.
local CTRL = C.CREATIVE_PC .. ':DuplicateMultipleServer'
local confirmed, deleted = {}, {}
function pc:ConfirmDuplicateMultipleServer(list, drag) confirmed[#confirmed + 1] = {list = list, drag = drag} end
function pc:DeleteMultipleServer(list) for _, a in ipairs(list) do deleted[#deleted + 1] = a end end
game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C', pc)
local a1, a2 = barrel, light({})
local c1, c2 = light({}), light({})
local find = StaticFindObject
StaticFindObject = function(p)
    for _, a in ipairs({c1, c2}) do if a:GetFullName():match('^%S+%s+(.+)$') == p then return a end end
    return find(p)
end
placed = {}   -- (the game's PlacedActors, emptied by the copy: no count from before finds the copies)
pres[CTRL](pc)
hooks[C.CREATIVE_GS .. ':NotifyDuplicatedActors'](nil, map({{a1, c1}, {a2, c2}}))
hooks[CTRL](pc, {a1, a2}, true)
assert(#confirmed == 1, 'the game is asked once to select the copies')
assert(#confirmed[1].list == 2 and confirmed[1].list[1] == c1 and confirmed[1].list[2] == c2, 'the copies are selected, not the originals')
assert(confirmed[1].drag == true, 'the drag that made them goes on with the copies')
assert(K.undo.top() == 'copy', 'the copy is a step of the undo')
K.undo.last(pc)
assert(#deleted == 2 and deleted[1] == c1 and deleted[2] == c2, 'undoing the copy deletes the copies, not the originals')

-- Ctrl+click on the gizmo copies without a drag: the copies are selected, the gizmo's own move goes on with them.
confirmed = {}
pres[CTRL](pc)
hooks[C.CREATIVE_GS .. ':NotifyDuplicatedActors'](nil, map({{a1, c1}}))
hooks[CTRL](pc, {a1}, false)
assert(#confirmed == 1 and confirmed[1].drag == false and confirmed[1].list[1] == c1, 'copied without a drag: selected only')

-- A copy made by an editor (Creative Tools, through WorldKit) keeps the editor's selection: the game's call runs
-- inside the editor's, which is no player's. K.copy takes the copy the game told.
confirmed = {}
local made = light({})
function pc:DuplicateMultipleServer(list)
    pres[CTRL](self, list, false)
    hooks[C.CREATIVE_GS .. ':NotifyDuplicatedActors'](nil, map({{list[1], made}}))
    hooks[CTRL](self, list, false)
end
game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C', pc)
K.move = function() return true end
assert(K.copy(pc, a1, {X = 0, Y = 0, Z = 0}) == made, 'K.copy returns the copy the game told')
assert(#confirmed == 0, "an editor's copy does not take the selection")
print('PASS WorldKit copies keep a light\'s settings; a player\'s copy is selected and dragged')

-- Replace (review 23.11: groups followed it by a second rename path of Creative Tools'): WorldKit's one action - the
-- old ones go first, a new one is made in each one's place, and each new one is its old one now for every editor that
-- keeps objects (K.on_renamed, told as it is made: no listener of the level's changes in between can lose it). One step.
deleted = {}
local heard, order = {}, {}
K.on_renamed(function(old, new) heard[#heard + 1] = {old, new}; order[#order + 1] = 'renamed' end)
local o1, o2 = light({}), light({})
local poses = {}
local count = K.replace(pc, {o1, o2}, function(pose)
    order[#order + 1] = 'made'
    poses[#poses + 1] = pose
    return light({})
end)
assert(#deleted == 2 and deleted[1] == o1 and deleted[2] == o2, 'the old ones go first')
assert(count == 2 and #poses == 2 and poses[1].path == o1:GetFullName():match('^%S+%s+(.+)$') and poses[1].loc.X == 0,
    'a new one in each old one\'s place')
assert(#heard == 2 and heard[1][1] == poses[1].path and heard[1][2] ~= heard[1][1] and order[2] == 'renamed',
    'each new one is told as its old one at once')
assert(K.undo.top() == 'replace', 'one step of the undo')
print('PASS WorldKit Replace: the old go first, each new one is its old one for every editor, one step')
