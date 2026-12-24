-- The gizmo is the game's own (TODO 305): its moving and turning actors put in the level (drawn with the camera of
-- the frame), sized and lit as the game's, the mouse finding the parts by the game's shapes; the marks are balls and
-- rods in the game's gizmo material. Its x puts it away until a point's dot is clicked or the editor tells that the
-- points changed (TODO 309: it never came back after the same selection or tool again).
FName = function(s) return s end
local game = dofile('review-tests/reflection/game.lua')
local M = dofile('candidate/runtime-source/WorldKit/math.lua')
local v3 = M.v3
local states, logs = {}, {}
local R = { valid = function(o) return o end, log = function(_, fmt, ...) logs[#logs + 1] = string.format(fmt, ...) end,
    asset = function(path) return { path = path, slots = 1, GetAddress = function() return path end } end, native = {} }
local Core = { state = function(owner, what, text) states[#states + 1] = owner .. ' ' .. what .. ': ' .. text end }
-- The game: a camera at X -500 looking along +X; the screen 1000 x 1000, a point (x, y, z) at (500 + y, 500 - z)
-- (no perspective: the sizes are easy to read), the field of view 90.
local mouse = { 0, 0 }
local pc = { PlayerCameraManager = game.stub('/Script/Engine.PlayerCameraManager', {
    GetCameraLocation = function() return { X = -500, Y = 0, Z = 0 } end,
    GetCameraRotation = function() return { Pitch = 0, Yaw = 0, Roll = 0 } end,
    GetFOVAngle = function() return 90 end }) }
function pc:ProjectWorldLocationToScreen(p, out) out.X, out.Y = 500 + p.Y, 500 - p.Z; return true end
game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C', pc)
local layout = game.stub('/Script/UMG.WidgetLayoutLibrary', { GetMousePositionOnViewport = function() return { X = mouse[1], Y = mouse[2] } end,
    GetViewportScale = function() return 1 end, GetViewportSize = function() return { X = 1000, Y = 1000 } end })
StaticFindObject = function() return layout end
-- Actors put in the level to draw with: what is done to them is kept.
local actors = {}
local function part()
    local c = { colour = nil, opacity = nil }
    function c:SetVectorParameterValueOnMaterials(_, v) self.colour = v end
    function c:SetScalarParameterValueOnMaterials(_, o) self.opacity = o end
    return game.stub('/Script/Engine.StaticMeshComponent', c)
end
local function drawActor(path, mesh)
    local a = { path = path, mesh = mesh, hidden = false, teleports = 0 }
    function a:K2_TeleportTo(p, r) self.at, self.rot, self.teleports = p, r, self.teleports + 1 end
    function a:SetActorScale3D(s) self.scale = s end
    function a:SetActorHiddenInGame(h) self.hidden = h end
    function a:K2_DestroyActor() self.gone = true end
    -- (fastened to a part: the engine's attach and its answer)
    local root = { GetAttachParent = function() return a.parent end }
    function a:K2_GetRootComponent() return root end
    function a:K2_AttachToComponent(parent, _, l, r, s) self.parent, self.rule, self.attaches = parent, { l, r, s }, (self.attaches or 0) + 1 end
    function a:K2_DetachFromActor() self.parent = nil end
    local mid = {}
    function mid:SetVectorParameterValue(_, c) a.colour = c end
    function mid:SetScalarParameterValue(n, o) if n == 'Checker' then a.checker = o else a.opacity = o end end
    game.stub('/Script/Engine.MaterialInstanceDynamic', mid)
    a.slots = { 'own 0', 'own 1', 'own 2' }
    a.StaticMeshComponent = { CreateDynamicMaterialInstance = function(_, slot, material) a.material = material; a.slots[slot + 1] = mid; return mid end,
        GetNumMaterials = function() return mesh and mesh.slots or 1 end, SetMaterial = function(_, slot, m) a.slots[slot + 1] = m end,
        SetTranslucentSortPriority = function(_, p) a.sort = p end }
    game.stub('/Script/Engine.StaticMeshComponent', a.StaticMeshComponent)
    a.mid = mid
    -- (the game's gizmo: its parts and colours, as B_BaseGizmo's defaults)
    if not mesh then
        for _, axis in ipairs({ 'X', 'Y', 'Z', 'Uniform' }) do
            a['Selected' .. axis] = { R = 1, G = 1, B = 1, A = 1, sel = axis }
            a['Unselected' .. axis] = { R = .5, G = .5, B = .5, A = 1, sel = false }
        end
        a.SelectedOpacity, a.UnselectedOpacity = 1, .5
        -- (the moving gizmo has the arrows and the ball, the turning one the rings)
        local names = path:find('B_MovementGizmo', 1, true) and { 'X', 'Y', 'Z', 'Uniform' } or { 'X1', 'X2', 'X3', 'X4', 'Y1', 'Y2', 'Y3', 'Y4', 'Z1', 'Z2', 'Z3', 'Z4' }
        for _, n in ipairs(names) do a[n] = part() end
    end
    actors[#actors + 1] = a
    game.stub(mesh and '/Script/Engine.StaticMeshActor' or path, a)
    return a
end
local K = { M = M, levelKey = function() return 'L1' end, drawActor = drawActor,
    libs = function() return { layout = layout } end,
    mouseRay = function() return v3(-500, mouse[1] - 500, 500 - mouse[2]), v3(1, 0, 0) end,
    traceMouse = function() return { x = 0, y = mouse[1] - 500, z = 500 - mouse[2] } end }
dofile('candidate/runtime-source/WorldKit/gizmo.lua')(R, Core, K)
dofile('candidate/runtime-source/WorldKit/marks.lua')(R, Core, K)
local function find(path) for _, a in ipairs(actors) do if a.path and a.path:find(path, 1, true) then return a end end end
local function keys(out) local t = {}; for _, m in ipairs(out) do t[m.key] = true end; return t end

local moved
local h1 = { id = 'a', pos = v3(0, 0, 0), move = function(p) moved = p end }
local h2 = { id = 'b', pos = v3(0, 100, 0), move = function() end }
local gz = K.newGizmo({ snap = function() return 0, 0 end, click = function() return false end })

-- The game's moving gizmo at the picked point, at the game's size (500 away: 1), collision off (made so).
mouse = { 545, 500 }
local out, consumed = gz.update(pc, { h1, h2 }, false)
local move = find('B_MovementGizmo')
assert(gz.active() == 'a' and move and not move.hidden and move.at.X == 0 and move.scale.X == 1, 'the game\'s gizmo at the first point, size distance / 500')
assert(not find('B_RotationGizmo'), 'no turning gizmo for a point that does not turn')
-- The mouse over the green arrow (20..70.7 out along Y): lit as the game lights it, the others not.
assert(gz.wants() and not consumed, 'the arrow under the mouse is the gizmo\'s')
assert(move.Y.colour.X == 1 and move.Y.opacity == 1 and move.X.opacity == .5 and move.Uniform.opacity == .5, 'the part under the mouse is lit, the others are not')
assert(keys(out).gzob and not keys(out).gzoa, 'the other point is a dot to click')
-- Over the ball: the free part; over the gap before an arrow begins (the arrow begins 20 out): the ball reaches 15.
mouse = { 510, 500 }; gz.update(pc, { h1, h2 }, false)
assert(move.Uniform.opacity == 1 and move.Y.opacity == .5, 'the yellow ball under the mouse')
mouse = { 585, 500 }; gz.update(pc, { h1, h2 }, false)
assert(not gz.wants() and move.Y.opacity == .5, 'beyond the arrow\'s end (70.7) nothing')
-- A drag on the arrow moves the point along it, the gizmo with it.
mouse = { 545, 500 }; gz.update(pc, { h1, h2 }, false)
local _, took = gz.update(pc, { h1, h2 }, true)
assert(took and gz.dragging(), 'a press on the arrow starts a drag')
mouse = { 595, 500 }; gz.update(pc, { h1, h2 }, true)
assert(moved and math.abs(moved.Y - 50) < 1e-6 and moved.X == 0 and moved.Z == 0, 'moved along the arrow as far as the mouse')
assert(move.at.Y == moved.Y, 'the gizmo goes with the point')
local _, _, finished = gz.update(pc, { h1, h2 }, false)
assert(finished and not gz.dragging(), 'let go: the drag is finished')
h1.pos = v3(0, 0, 0)

-- A point that turns: moved while the game's gizmo moves; the game's key (Q: its ModifyMode) to turning shows the
-- game's turning gizmo instead (user 04.12: Q switched only the game's), turned as the point; the white rod its front,
-- while it turns only (Anium 20.12: "idk whats the white line with the purple pivot").
local turned
local h3 = { id = 'c', pos = v3(0, 0, 0), frame = { Pitch = 0, Yaw = 90, Roll = 0 }, move = function() end, turn = function(r) turned = r end }
mouse = { 0, 0 }
pc.ModifyMode = 0
out = gz.update(pc, { h3 }, false)
assert(not find('B_RotationGizmo') and not move.hidden and not keys(out).gzfrontc, 'the game\'s gizmo moving: ours moves, no white line')
-- (its ball the game's own, in the handle's colour: magenta unless the handle is cyan - user 12-14)
assert(not keys(out).gzball and move.Uniform.colour.X == 1 and move.Uniform.colour.Y == 0 and move.Uniform.colour.Z == 1, 'the game\'s ball, magenta')
h1.colour = { R = 0, G = 1, B = 1, A = 1 };gz.update(pc, { h1 }, false)
assert(move.Uniform.colour.X == 0 and move.Uniform.colour.Z == 1, 'a cyan handle: the game\'s ball cyan');h1.colour = nil
out = gz.update(pc, { h3 }, false)
pc.ModifyMode = 1
out = gz.update(pc, { h3 }, false)
local turn = find('B_RotationGizmo')
assert(turn and not turn.hidden and turn.rot.Yaw == 90 and turn.scale.X == 1, 'Q to turning: the turning gizmo, turned as the point')
assert(move.hidden, 'and not the moving one: one at a time, as the game\'s')
assert(keys(out).gzfrontc, 'its front is shown: how far it is turned')
-- (its ring round its own Y: the quarter between its Z and X nearest the camera, 49.5 out - on the screen from
-- straight up to the left here; its middle under the mouse lights that ring as the game lights it)
mouse = { 500 - 49.5 * math.sin(math.pi / 4), 500 - 49.5 * math.cos(math.pi / 4) }
gz.update(pc, { h3 }, false)
assert(turn.Y1.opacity == 1 and turn.Y4.opacity == 1 and turn.X1.opacity == .5, 'the ring under the mouse is lit')
gz.update(pc, { h3 }, true)
mouse = { 500 - 49.5, 500 }; gz.update(pc, { h3 }, true)
assert(turned and math.abs(math.abs(turned.Yaw - 90) + math.abs(turned.Pitch) + math.abs(turned.Roll) - 45) < 1e-6, 'a drag on it turns the point round that axis')
gz.update(pc, { h3 }, false)
gz.update(pc, { h1 }, false)
assert(turn.hidden and move.hidden, 'a point that does not turn: no gizmo while the game\'s turns (user 09.12: Q on all)')
pc.ModifyMode = 0

-- A tool's own two points (Anium 20.12, Array: "both of them visible at the same time, because its hard to spot the tiny
-- dot"): each its gizmo, in its colour; a drag on the second's part picks it; the points between are dots as before.
do
    local gz2 = K.newGizmo({ snap = function() return 0, 0 end, click = function() return false end })
    local first = #actors
    local seen
    local turnPoint = { id = 'turnpoint', gizmo = true, pos = v3(0, 0, 0), frame = { Pitch = 0, Yaw = 0, Roll = 0 }, move = function() end, turn = function() end }
    local copy = { id = 'copy', gizmo = true, colour = { R = 0, G = 1, B = 1, A = 1 }, pos = v3(0, 200, 0), move = function(p) seen = p end }
    local dot = { id = 'dot', pos = v3(0, 0, 300), move = function() end }
    mouse = { 0, 0 }
    local out = gz2.update(pc, { turnPoint, dot, copy }, false)
    local one, two = actors[first + 1], actors[first + 2]
    assert(#actors == first + 2 and not one.hidden and not two.hidden and one.at.Y == 0 and two.at.Y == 200, 'both gizmos at once, each at its point')
    assert(one.Uniform.colour.X == 1 and two.Uniform.colour.X == 0 and two.Uniform.colour.Y == 1, 'one ball magenta, one cyan')
    assert(keys(out).gzodot and not keys(out).gzocopy and not keys(out).gzoturnpoint, 'only the point without a gizmo is a dot')
    mouse = { 745, 500 }; gz2.update(pc, { turnPoint, dot, copy }, false)
    assert(gz2.wants() and two.Y.opacity == 1 and one.Y.opacity == .5 and gz2.active() == 'turnpoint', 'the second\'s arrow under the mouse is lit, the first\'s is not')
    gz2.update(pc, { turnPoint, dot, copy }, true)
    assert(gz2.active() == 'copy' and gz2.dragging(), 'a press on it picks and drags the second at once')
    mouse = { 775, 500 }; gz2.update(pc, { turnPoint, dot, copy }, true)
    assert(math.abs(seen.Y - 230) < 1e-6 and two.at.Y == 230 and one.at.Y == 0, 'it moves, the first stays')
    gz2.update(pc, { turnPoint, dot, copy }, false)
    assert(not one.hidden and not two.hidden and #actors == first + 2, 'both stay shown, no more actors made')
    pc.ModifyMode = 1; mouse = { 0, 0 }; out = gz2.update(pc, { turnPoint, dot, copy }, false)
    assert(one.hidden and two.hidden and #actors == first + 3 and not actors[first + 3].hidden, 'turning: the one that turns shows its rings')
    pc.ModifyMode = 0
    copy.pos = v3(0, 5, 0); gz2.update(pc, { turnPoint, dot, copy }, false)
    assert(not one.hidden and two.hidden, 'two points in one place: one gizmo')
    copy.pos = v3(0, 200, 0); gz2.dismiss()
    assert(one.hidden and two.hidden, 'its x puts both away')
    gz2.hide()
end

-- TODO 309: its x puts it away; the points stay dots; the same points again keep it away ...
gz.dismiss()
out = gz.update(pc, { h1, h2 }, false)
assert(gz.dismissed() and gz.active() == nil and move.hidden, 'put away: no point picked, the gizmo hidden')
assert(keys(out).gzoa and keys(out).gzob, 'the points stay dots to click')
gz.update(pc, {}, false); gz.update(pc, { h1, h2 }, false)
assert(gz.dismissed(), 'no points for a while and the same again: still away (only the editor tells a change)')
-- ... until the editor tells another selection or tool:
gz.back('another selection')
gz.update(pc, { h1, h2 }, false)
assert(not gz.dismissed() and gz.active() == 'a' and not move.hidden, 'another selection: the gizmo is back')
assert(states[#states]:find('back - another selection', 1, true), 'its coming back is logged with why')
-- ... or a click on a point's dot.
gz.dismiss(); gz.update(pc, { h1, h2 }, false)
mouse = { 600, 500 }
gz.update(pc, { h1, h2 }, false)
assert(gz.wants(), 'a dot under the mouse: the click will be the gizmo\'s')
local _, picked = gz.update(pc, { h1, h2 }, true)
assert(picked and gz.active() == 'b' and not gz.dismissed(), 'a click on a dot brings it back on that point')
gz.update(pc, { h1, h2 }, false)
-- No points at all: the gizmo goes; the mouse over where it was is no one's.
gz.update(pc, {}, false)
assert(move.hidden and not gz.wants(), 'no points: hidden, nothing claimed')
gz.update(pc, { h1 }, false); gz.hide()
assert(move.hidden, 'hidden when the editor stops')

-- Marks: a ball and a rod in the game's gizmo material, of their size on the screen (fov 90, 1000 wide:
-- 500 deep, 10 points across = 10 units: a ball of 100 at 0.1).
local MK = K.newMarks()
local RED = { R = 1, G = 0, B = 0, A = 1 }
MK:set({ { key = 'd', pos = v3(0, 0, 0), color = RED, size = 10, kind = 'dot' },
    { key = 'l', a = v3(0, 0, 0), b = v3(0, 0, 200), color = RED, size = 4, kind = 'line' } })
MK:update(pc)
local dot, rod
for _, a in ipairs(actors) do if a.mesh and a.mesh.path:find('Sphere') and a.colour == RED then dot = a elseif a.mesh and a.mesh.path:find('Cylinder') then rod = a end end
assert(dot and rod and dot.material.path:find('M_Mark', 1, true) and dot.colour == RED and dot.opacity == 1, 'marks in WorldKit\'s own material (unlit, over everything)')
assert(math.abs(dot.scale.X - 0.1) < 1e-9 and dot.at.X == 0, 'a dot keeps its size on the screen')
assert(rod.at.Z == 100 and math.abs(rod.scale.Z - 2) < 1e-9 and math.abs(rod.scale.X - 0.04) < 1e-9, 'a line: a rod from end to end, as thick as asked')
local t = dot.teleports
MK:update(pc)
assert(dot.teleports == t, 'the camera and the marks still: nothing moved')
MK:set({ { key = 'l', a = v3(0, 0, 0), b = v3(0, 0, 200), color = RED, size = 4, kind = 'line' } }); MK:update(pc)
assert(dot.hidden and not rod.hidden, 'a mark no longer wanted is hidden')
-- A mesh mark (TODO 308/319: the meshes view - the engine's wireframe material is not in the game): a see-through
-- copy of the object's own mesh, every slot in the gizmo material, at the mesh's place, turn and size; it moves only
-- when the mesh moved, not with the camera.
local chair = { path = 'SM_Chair', slots = 3, GetAddress = function() return 'chair' end }
local CYAN = { R = 0, G = 1, B = 1, A = 1 }
local function chairMark(x) return { key = 'c', kind = 'mesh', mesh = chair, pos = v3(x, 0, 0), rot = { Pitch = 0, Yaw = 90, Roll = 0 }, scale = v3(2, 2, 2), color = CYAN, opacity = .35 } end
MK:set({ chairMark(50) }); MK:update(pc)
local copy
for _, a in ipairs(actors) do if a.mesh == chair then copy = a end end
assert(copy and not copy.hidden and copy.material.path:find('M_Mark', 1, true) and copy.colour == CYAN and copy.opacity == .35, 'the mesh itself, see-through in the gizmo material')
assert(copy.slots[1] == copy.mid and copy.slots[2] == copy.mid and copy.slots[3] == copy.mid, 'every slot of the mesh in it')
assert(copy.at.X == 50 and copy.rot.Yaw == 90 and copy.scale.X == 2, 'at the mesh\'s place, turn and size')
assert(rod.hidden, 'the line not wanted now: hidden')
t = copy.teleports
local cam = pc.PlayerCameraManager.GetCameraLocation
pc.PlayerCameraManager.GetCameraLocation = function() return { X = -800, Y = 0, Z = 0 } end
MK:set({ chairMark(50) }); MK:update(pc)
assert(copy.teleports == t and copy.scale.X == 2, 'the camera moved, the mesh did not: the copy stays (its size is its own)')
MK:set({ chairMark(80) }); MK:update(pc)
assert(copy.teleports == t + 1 and copy.at.X == 80, 'the mesh moved: its copy follows')
pc.PlayerCameraManager.GetCameraLocation = cam
-- Marks no longer wanted never pile up (TODO 308: walking with the hitbox view on meets ever new objects): a
-- drawing not wanted waits hidden for the next mark of its shape; at most 32 wait, the rest are destroyed.
local function live() local n = 0; for _, a in ipairs(actors) do if a.mesh and not a.gone then n = n + 1 end end; return n end
local made = #actors
MK:set({ { key = 'other', kind = 'mesh', mesh = chair, pos = v3(0, 0, 0), rot = { Pitch = 0, Yaw = 0, Roll = 0 }, scale = v3(1, 1, 1), color = CYAN } })
MK:update(pc)
assert(#actors == made and copy.at.X == 0 and not copy.hidden, 'a new mark of the same mesh takes the drawing no longer wanted')
for step = 1, 200 do
    local list = {}
    for i = 1, 5 do
        local m = { path = 'SM_' .. step .. '_' .. i, slots = 1, GetAddress = function() return 'm' .. step .. '_' .. i end }
        list[i] = { key = step .. ':' .. i, kind = 'mesh', mesh = m, pos = v3(step, i, 0), rot = { Pitch = 0, Yaw = 0, Roll = 0 }, scale = v3(1, 1, 1), color = CYAN }
    end
    list[6] = { key = 'l' .. step, a = v3(0, 0, 0), b = v3(0, 0, step), color = RED, size = 4, kind = 'line' }
    MK:set(list); MK:update(pc)
end
assert(live() <= 6 + 32, 'walking among new meshes: the drawings stay bounded (' .. live() .. ')')
-- A mark on a part (the hitbox view, review 23.11): fastened to the part, of its size in the level; the camera
-- moving or the object moving (the engine takes it along) places nothing again.
MK:clear()
local function comp(name) return { name = name, GetAddress = function() return name end } end
local crate = comp('crate')
local function edge() return { key = 'e', on = crate, a = v3(0, 0, 0), b = v3(0, 0, 100), width = 2, color = RED, kind = 'line' } end
local function onCrate() return { key = 'm', on = crate, mesh = chair, color = CYAN, kind = 'mesh' } end
MK:set({ edge(), onCrate() }); MK:update(pc)
local line, body
for _, a in ipairs(actors) do if a.parent == crate and a.mesh == chair then body = a elseif a.parent == crate then line = a end end
assert(line and line.rule[1] == 1 and math.abs(line.scale.X - 0.02) < 1e-9 and line.scale.Z == 1 and line.at.Z == 50,
    'a line on a part: placed where it is now, 2 cm thick, fastened keeping that place')
assert(body and body.rule[1] == 2 and body.rule[3] == 2, 'a mesh copy on a part: fastened onto it (its place, turn and size)')
local t1, a1 = line.teleports, line.attaches
pc.PlayerCameraManager.GetCameraLocation = function() return { X = -900, Y = 300, Z = 50 } end
MK:set({ edge(), onCrate() }); MK:update(pc)
assert(line.teleports == t1 and line.attaches == a1 and body.attaches == 1, 'the camera moved: nothing placed again')
pc.PlayerCameraManager.GetCameraLocation = cam
line.parent = nil   -- (its part gone: the engine lets it go)
MK:set({ edge(), onCrate() }); MK:update(pc)
assert(line.parent == crate and line.attaches == a1 + 1, 'let go: fastened again')
MK:set({ { key = 'd', pos = v3(0, 0, 0), color = RED, size = 10, kind = 'dot' } }); MK:update(pc)
assert(line.parent == nil and body.parent == nil, 'no longer wanted: let go of the part, waiting hidden')
MK:clear()
assert(live() <= 32, 'cleared: only the spares wait (' .. live() .. ')')
for _, a in ipairs(actors) do assert(a.gone or not a.mesh or a.hidden, 'cleared: nothing shown') end
print('PASS gizmo: the game\'s own, in the level, a tool\'s two at once; put away until a dot is clicked or the points change')
