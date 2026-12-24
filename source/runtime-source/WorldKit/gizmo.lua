--[[
  WorldKit gizmo: K.newGizmo(opts) for an editor's own points.

  The editor gives a list of "handles" (points they use: the custom contact point, the first copy of Copies, the
  fixed curve points, the measuring points ...). The gizmo at the picked handle is the game's own Creative gizmo
  (TODO 305, user 22.11: ours looked unlike the game and lagged behind the camera): its actors are put in the
  level, so the engine draws them with the camera of the frame, and they look, light up and keep their size on
  the screen as the game's do (distance / 500):
    red / green / blue arrows   drag = move along X / Y / Z (the object's own axes where the point belongs to it)
    ball                        drag = slide it over the surface under the mouse; the game's own ball in the
                                handle's colour: magenta (K.GIZMO_FIRST, the point on the object) or cyan
                                (K.GIZMO_SECOND, where something goes) - user 12-14, every gizmo of ours one of the
                                two, the game's yellow being the object's own gizmo
    quarter rings (handles that turn: the game's turning gizmo, its ring nearest the camera)
                                drag = turn around the handle's own X (red) / Y (green) / Z (blue)
  As the game's own gizmo, it shows one of the two at a time: the game's key for it (Q, its ModifyMode) switches
  between moving and turning (user 04.12: Q switched only the game's gizmo); while turning, a handle that cannot turn
  shows no gizmo (user 09.12: its straight arrows next to the rings - "Q does not work on all").
    white rod (while turning)   the handle's front (+X) - how far it is turned (Anium 20.12: "idk whats the white line
                                with the purple pivot" - while moving it told nothing)
  A tool's own points (gizmo = true: Array's turn point and first copy ...) each show their gizmo, all at the same time
  (Anium 20.12: "both of them visible at the same time, because its hard to spot the tiny dot"); a drag on any of them
  picks it. The other handles are dots (WorldKit marks); clicking one picks it. With "Click in the level moves the point" on, a click anywhere else
  puts the picked handle there. Its clicks are claimed from the game's (WorldKit's claimed world clicks) only over its parts.

  handle = { id, pos = {X,Y,Z}, frame = rotator or nil, label, colour = K.GIZMO_SECOND or nil (its ball; nil: K.GIZMO_FIRST),
             gizmo = true (its gizmo shown though another point is picked),
             move = function(newPos), turn = function(newRotator), done = function() }
  opts: snap() -> step (cm), angle (degrees) for dragging (0: free); click() -> true when a click in
  the level moves the picked point.
  Returns { update(pc, handles, pressed) -> marks, consumed, finished; hide(); reset(); dismiss(); back();
  dismissed(); dragging(); wants(); active() }.
]]
return function(R, Core, K)
-- The colours of our gizmos' balls (user 09.12's drawing; 12-14: every gizmo of ours one of them).
K.GIZMO_FIRST, K.GIZMO_SECOND = { R = 1, G = 0, B = 1, A = 1 }, { R = 0, G = 1, B = 1, A = 1 }
function K.newGizmo(opts)
local U, M = K, K.M
local v3, vadd, vsub, vmul, vdot, vcross, vlen, vnorm = M.v3, M.vadd, M.vsub, M.vmul, M.vdot, M.vcross, M.vlen, M.vnorm
local mFromRot, mToRot = M.mFromRot, M.mToRot

local G = { active = nil, drag = nil, wasDown = false, hover = nil, changed = false, off = false }
local WHITE = { R = 1, G = 1, B = 1, A = 1 }
local AXES = { { "x", v3(1, 0, 0) }, { "y", v3(0, 1, 0) }, { "z", v3(0, 0, 1) } }
local ZERO = { Pitch = 0, Yaw = 0, Roll = 0 }
-- The game's gizmo (/Game/Features/CreativMode/Gizmos): its moving and its turning actors, and their parts as the
-- game names them (B_BaseGizmo's colours: Selected<axis> / Unselected<axis>, SelectedOpacity / UnselectedOpacity).
local GAME = "/Game/Features/CreativMode/Gizmos/"
local MOVE, TURN = GAME .. "B_MovementGizmo.B_MovementGizmo_C", GAME .. "B_RotationGizmo.B_RotationGizmo_C"
local PARTS = {
    move = { x = { "X" }, y = { "Y" }, z = { "Z" }, free = { "Uniform" } },
    turn = { rx = { "X1", "X2", "X3", "X4" }, ry = { "Y1", "Y2", "Y3", "Y4" }, rz = { "Z1", "Z2", "Z3", "Z4" } },
}
local GAME_AXIS = { x = "X", y = "Y", z = "Z", free = "Uniform", rx = "X", ry = "Y", rz = "Z" }
-- Their shapes at size 1 (from the game's assets): an arrow (MoveGizmo, 40 out along its axis) reaches from 20 to
-- 70.7 out, 5 thick; the ball (Sphere x0.3) is 15 round; the quarter rings (RotationGizmoArrow at (+-35, +-35)
-- between the other two axes) are 49.5 out. The mouse finds the parts by these.
local ARROW_FROM, ARROW_TO, ARROW_R, BALL, RING = 20, 70.7, 5, 15, 49.5
local RING_SEG = 8   -- (a quarter ring as segments, for the mouse)
local TURNING = 1    -- (the creative controller's ModifyMode while the game's gizmo turns: Q goes move, turn, size)

local WLL
local function mousePx(pc)
    WLL = WLL or StaticFindObject("/Script/UMG.Default__WidgetLayoutLibrary")
    local mp = WLL:GetMousePositionOnViewport(pc)
    local sc = WLL:GetViewportScale(pc)
    return mp.X * sc, mp.Y * sc
end
local function screen(pc, p)
    local out = {}
    if pc:ProjectWorldLocationToScreen(p, out, false) then return out.X, out.Y end
end
local function camLoc(pc)
    local c = pc.PlayerCameraManager:GetCameraLocation()
    return v3(c.X, c.Y, c.Z)
end
local function segDist(px, py, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    local L2 = dx * dx + dy * dy
    local t = L2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (py - ay) * dy) / L2)) or 0
    local qx, qy = ax + dx * t, ay + dy * t
    return math.sqrt((px - qx) ^ 2 + (py - qy) ^ 2)
end
-- rotate v around unit axis n by angle th (radians)
local function rotAround(v, n, th)
    local c, s = math.cos(th), math.sin(th)
    return vadd(vadd(vmul(v, c), vmul(vcross(n, v), s)), vmul(n, vdot(n, v) * (1 - c)))
end
local function frameAxes(rot)
    local m = mFromRot(rot)
    return { m.X, m.Y, m.Z }
end
local function planeHit(pc, p, n)
    local s, d = U.mouseRay(pc)
    if not s then return nil end
    local den = vdot(d, n)
    if math.abs(den) < 0.03 then return nil end
    local t = vdot(vsub(p, s), n) / den
    if t <= 0 then return nil end
    return vadd(s, vmul(d, t))
end
local function snapStep() local step = opts.snap(); return math.max(0, step) end
local function snapAng() local _, angle = opts.snap(); return math.max(0, angle) end

-- the parts of the gizmo at handle h (world positions), at the game's size: distance / 500 (its UpdateGizmoActor)
local function parts(pc, h)
    local cam = camLoc(pc)
    local s = math.max(0.02, vlen(vsub(h.pos, cam)) / 500)
    local P = { s = s, L = ARROW_TO * s, axes = {}, rings = {} }
    local A = h.axes and frameAxes(h.axes) or nil   -- the object's own axes (X = its front) when the handle has them
    local turning = pc.ModifyMode == TURNING
    for i, a in ipairs(turning and {} or AXES) do
        local dir = A and A[i] or a[2]
        P.axes[i] = { id = a[1], dir = dir, from = vadd(h.pos, vmul(dir, ARROW_FROM * s)), tip = vadd(h.pos, vmul(dir, ARROW_TO * s)) }
    end
    if h.frame and h.turn then
        local F = frameAxes(h.frame)
        local c = vsub(cam, h.pos)
        for i, a in ipairs(turning and AXES or {}) do
            -- (of each ring the game shows the quarter nearest the camera, between the other two axes)
            local u, w = F[i % 3 + 1], F[(i + 1) % 3 + 1]
            if vdot(u, c) < 0 then u = vmul(u, -1) end
            if vdot(w, c) < 0 then w = vmul(w, -1) end
            local pts = {}
            for k = 0, RING_SEG do
                local t = k / RING_SEG * math.pi / 2
                pts[#pts + 1] = vadd(h.pos, vmul(vadd(vmul(u, math.cos(t)), vmul(w, math.sin(t))), RING * s))
            end
            P.rings[i] = { id = "r" .. a[1], n = F[i], pts = pts }
        end
        if turning then
            P.front = vadd(h.pos, vmul(F[1], ARROW_TO * s))
        end
    end
    return P
end

-- which part of the picked handle is under the mouse (px): "free", "x", "rx" ... or nil
local function pick(pc, h, P, mx, my)
    local cx, cy = screen(pc, h.pos)
    if not cx then return nil end
    local _, _, up = M.axes(pc.PlayerCameraManager:GetCameraRotation())
    -- (a size in the level at the handle, in pixels on the screen)
    local function px(r)
        local x, y = screen(pc, vadd(h.pos, vmul(up, r * P.s)))
        return x and math.sqrt((x - cx) ^ 2 + (y - cy) ^ 2) or 0
    end
    if P.axes[1] and math.sqrt((mx - cx) ^ 2 + (my - cy) ^ 2) < math.max(11, px(BALL)) then return "free" end
    local best, bd = nil, math.max(9, px(ARROW_R) + 2)
    for _, a in ipairs(P.axes) do
        local fx, fy = screen(pc, a.from)
        local tx, ty = screen(pc, a.tip)
        if fx and tx then local d = segDist(mx, my, fx, fy, tx, ty); if d < bd then best, bd = a.id, d end end
    end
    for _, r in ipairs(P.rings) do
        local qx, qy
        for _, q in ipairs(r.pts) do
            local x, y = screen(pc, q)
            if x and qx then local d = segDist(mx, my, qx, qy, x, y); if d < bd then best, bd = r.id, d end end
            qx, qy = x, y
        end
    end
    return best
end

local function startDrag(pc, h, P, part, mx, my)
    local d = { part = part, id = h.id, p0 = v3(h.pos.X, h.pos.Y, h.pos.Z), m0x = mx, m0y = my, L = P.L }
    if part == "x" or part == "y" or part == "z" then
        for _, a in ipairs(P.axes) do if a.id == part then d.dir = a.dir end end
        local ax, ay = screen(pc, d.p0)
        local bx, by = screen(pc, vadd(d.p0, vmul(d.dir, P.L)))
        if not (ax and bx) then return nil end
        d.sx, d.sy = bx - ax, by - ay
    elseif part:sub(1, 1) == "r" then
        for _, r in ipairs(P.rings) do if r.id == part then d.n = r.n end end
        d.frame0 = { Pitch = h.frame.Pitch, Yaw = h.frame.Yaw, Roll = h.frame.Roll }
        local q = planeHit(pc, d.p0, d.n)
        if not q then return nil end
        d.v0 = vsub(q, d.p0)
    end
    return d
end

local function dragTo(pc, h, mx, my)
    local d = G.drag
    if d.part == "free" then
        local hit = U.traceMouse(pc)
        if hit then h.move(v3(hit.x, hit.y, hit.z)); h.pos = v3(hit.x, hit.y, hit.z) end
    elseif d.dir then
        local s2 = d.sx * d.sx + d.sy * d.sy
        if s2 < 1 then return end
        local t = ((mx - d.m0x) * d.sx + (my - d.m0y) * d.sy) / s2 * d.L
        local st = snapStep()
        if st > 0 then t = math.floor(t / st + 0.5) * st end   -- moves in whole steps along the arrow
        local np = vadd(d.p0, vmul(d.dir, t))
        h.move(np); h.pos = np
    elseif d.n then
        local q = planeHit(pc, d.p0, d.n)
        if not q then return end
        local v = vsub(q, d.p0)
        if vlen(v) < 1e-3 or vlen(d.v0) < 1e-3 then return end
        local th = math.atan(vdot(d.n, vcross(d.v0, v)), vdot(d.v0, v))
        local sa = snapAng()
        if sa > 0 then th = math.rad(math.floor(math.deg(th) / sa + 0.5) * sa) end
        local F = frameAxes(d.frame0)
        local X, Y, Z = rotAround(F[1], d.n, th), rotAround(F[2], d.n, th), rotAround(F[3], d.n, th)
        local r = mToRot({ X = X, Y = Y, Z = Z })
        h.turn(r); h.frame = r
    end
    G.changed = true
end

-- ---------------------------------------------------------------- the game's gizmo actors in the level
-- One moving and one turning actor for each gizmo shown at a time (a slot), made when first shown; their collision off
-- (the game's own traces never take them for its gizmo - its TransformTrace takes any B_BaseGizmo it hits). The part under the mouse or
-- dragged is lit as the game lights its own (each part's Color and Opacity, as B_BaseGizmo's SetColor sets them);
-- the ball, unlit, is the handle's colour.
local level, slots = nil, {}
local function slot(i)
    local now = U.levelKey()
    if level ~= now then level, slots = now, {} end   -- (another level's are gone with it)
    slots[i] = slots[i] or { on = {} }
    return slots[i]
end
local function actor(A, which)
    local a = A[which]
    if a and R.valid(a) then return a end
    a = U.drawActor(which == "move" and MOVE or TURN)
    A[which], A.on[which], A.lit = a, false, nil
    return a
end
local function light(A, hot, colour)
    for which, list in pairs(PARTS) do
        local a = A[which]
        if a and R.valid(a) then
            for id, names in pairs(list) do
                local on = id == hot
                local c = (id == "free" and not on) and colour or a[(on and "Selected" or "Unselected") .. GAME_AXIS[id]]
                local o = on and a.SelectedOpacity or a.UnselectedOpacity
                for _, n in ipairs(names) do
                    a[n]:SetVectorParameterValueOnMaterials(FName("Color"), v3(c.R, c.G, c.B))
                    a[n]:SetScalarParameterValueOnMaterials(FName("Opacity"), o)
                end
            end
        end
    end
end
local function place(A, which, pos, rot, s)
    local a = actor(A, which)
    if not a then return end
    local at = table.concat({ pos.X, pos.Y, pos.Z, rot.Pitch, rot.Yaw, rot.Roll, s }, " ")
    if A[which .. "At"] ~= at then
        A[which .. "At"] = at
        a:K2_TeleportTo(pos, rot)
        a:SetActorScale3D(v3(s, s, s))
    end
    if not A.on[which] then A.on[which] = true; a:SetActorHiddenInGame(false) end
end
local function hideOne(A, which)
    if not A.on[which] then return end
    A.on[which] = false
    if R.valid(A[which]) then A[which]:SetActorHiddenInGame(true) end
end
-- (the gizmos from the i-th on)
local function hide(i)
    if level ~= U.levelKey() then return end
    for k = i or 1, #slots do hideOne(slots[k], "move"); hideOne(slots[k], "turn") end
end
local function draw(A, h, P, hot)
    if P.axes[1] then place(A, "move", h.pos, h.axes or ZERO, P.s) else hideOne(A, "move") end
    if P.rings[1] then place(A, "turn", h.pos, h.frame, P.s) else hideOne(A, "turn") end
    local colour = h.colour or K.GIZMO_FIRST
    local lit = (hot or "") .. " " .. colour.R .. colour.G .. colour.B
    if A.lit ~= lit then A.lit = lit; light(A, hot, colour) end
end

-- the marks with the gizmos shown: the fronts of the handles turned, and the dots of the handles without one
local function marks(shown, handles, out)
    local has = {}
    for _, g in ipairs(shown) do
        local h, P = g.h, g.P
        has[h.id] = h.id == G.active or P.axes[1] ~= nil or P.rings[1] ~= nil
        if P.front then
            out[#out + 1] = { key = "gzfront" .. h.id, a = h.pos, b = P.front, color = WHITE, size = 3, kind = "line" }
            out[#out + 1] = { key = "gzfronttip" .. h.id, pos = P.front, color = WHITE, size = 7, kind = "dot" }
        end
    end
    for _, o in ipairs(handles) do   -- (small dots so they look clickable)
        if not has[o.id] then out[#out + 1] = { key = "gzo" .. o.id, pos = o.pos, color = o.colour or K.GIZMO_FIRST, size = 9, kind = "dot" } end
    end
end

-- every frame step. handles: list (see top); pressed: the press in the level is the editors' (WorldKit's).
-- returns: marks to draw, consumed (the click was the gizmo's), finished (a drag / set just ended)
local function update(pc, handles, pressed)
    local out = {}
    local byId = {}
    for _, h in ipairs(handles) do byId[h.id] = h end
    if G.active and not byId[G.active] then G.active = nil end
    if not G.active and not G.off and handles[1] then G.active = handles[1].id end
    local h = G.active and byId[G.active]
    if G.drag and h and G.drag.id == h.id and G.drag.pos then h.pos = G.drag.pos end
    -- (its handle gone during a drag: the drag ends as a drag ends - its handle told, the change finished;
    -- audit 11-20, it was dropped silently and the next drag reported this one's change)
    if not h then
        hide()
        G.hover = nil
        local finished = false
        if G.drag then
            finished, G.changed = G.changed, false
            local old = G.drag.handle
            G.drag = nil
            if old and old.done then old.done() end
        end
        -- (put away: the points stay dots, a click on one picks it again)
        local consumed = false
        G.near = nil
        if G.off and handles[1] then
            local mx, my = mousePx(pc)
            for _, o in ipairs(handles) do
                local x, y = screen(pc, o.pos)
                if x and math.sqrt((mx - x) ^ 2 + (my - y) ^ 2) < 12 then G.near = o.id end
            end
            if pressed == true and not G.wasDown and G.near then
                G.active, consumed = G.near, true
                G.off = false
                Core.state("WorldKit", "Gizmo", "back - a point's dot was clicked")
            end
        end
        G.wasDown = pressed == true
        marks({}, handles, out)
        return out, consumed, finished
    end
    local mx, my = mousePx(pc)
    -- The gizmos shown, in the handles' order: the picked point's, and those of the tool's own points (one on the picked
    -- point's ball stays a dot: two gizmos in one place would only flicker).
    local P = parts(pc, h)
    local shown = {}
    for _, o in ipairs(handles) do
        if o.id == h.id then shown[#shown + 1] = { h = h, P = P }
        elseif o.gizmo and vlen(vsub(o.pos, h.pos)) > BALL * P.s then shown[#shown + 1] = { h = o, P = parts(pc, o) } end
    end
    local consumed, finished = false, false
    local down = pressed == true
    if G.drag then
        consumed = true
        if down then
            dragTo(pc, h, mx, my)
            G.drag.pos = h.pos
            for _, g in ipairs(shown) do if g.h == h then g.P = parts(pc, h) end end
        else
            G.drag = nil; finished = G.changed; G.changed = false
            if h.done then h.done() end
        end
    else
        -- (the picked point's gizmo first; a part of another's: a press on it picks that point)
        local over = { h = h, P = P }
        G.hover = pick(pc, h, P, mx, my)
        for _, g in ipairs(shown) do
            if G.hover then break end
            if g.h ~= h then G.hover = pick(pc, g.h, g.P, mx, my); over = G.hover and g or over end
        end
        G.over = over.h.id
        -- (another handle's dot under the mouse: a click picks it)
        G.near = nil
        for _, o in ipairs(handles) do
            local x, y = screen(pc, o.pos)
            if x and o.id ~= h.id and math.sqrt((mx - x) ^ 2 + (my - y) ^ 2) < 12 then G.near = o.id end
        end
        if down and not G.wasDown then
            if G.hover then
                h, G.active = over.h, over.h.id
                G.drag = startDrag(pc, h, over.P, G.hover, mx, my)
                if G.drag then G.drag.handle = h end
                consumed = G.drag ~= nil   -- (no drag began: the press is not the gizmo's)
            else
                -- another handle's dot: pick it (or, a handle that is only a choice, choose it: picked())
                if G.near then
                    local o = byId[G.near]
                    if o and o.picked then o.picked() else G.active = G.near end
                    consumed, finished = true, o ~= nil and o.picked ~= nil
                end
                if not consumed and opts.click() then   -- click in the level: the picked point goes there
                    local hit = U.traceMouse(pc)
                    if hit then
                        h.move(v3(hit.x, hit.y, hit.z)); h.pos = v3(hit.x, hit.y, hit.z)
                        if h.done then h.done() end
                        consumed, finished = true, true
                    end
                end
            end
        end
    end
    G.wasDown = down
    for i, g in ipairs(shown) do
        draw(slot(i), g.h, g.P, G.drag and G.drag.id == g.h.id and G.drag.part or not G.drag and G.over == g.h.id and G.hover or nil)
    end
    hide(#shown + 1)
    marks(shown, handles, out)
    return out, consumed, finished
end

-- A new level: nothing picked or held (its actors went with the old level).
local function reset() G.active, G.drag, G.hover, G.near, G.wasDown, G.off = nil, nil, nil, nil, false, false end
-- Put the gizmo away (its panel's x, user 11-21): no point picked, none moves; the points stay dots.
local function dismiss()
    G.active, G.drag, G.hover, G.near, G.off = nil, nil, nil, nil, true
    hide()
    Core.state("WorldKit", "Gizmo", "put away")
end
-- Bring it back: the editor tells when what the points belong to changed - another selection, another tool or page
-- (TODO 309, user 22.11: after its x it never came back - the set was compared by a key taken only while points
-- showed, so the same selection or tool again, after a time without points, kept it away).
local function back(why)
    if not G.off then return end
    G.off = false
    Core.state("WorldKit", "Gizmo", "back - " .. why)
end
local function dragging() return G.drag ~= nil end
-- Whether a click in the level now is the gizmo's (a handle part or another handle's dot under the
-- mouse, a drag on, or "click in the level moves the point" with a point picked).
local function wants() return G.drag ~= nil or G.hover ~= nil or G.near ~= nil or (G.active ~= nil and opts.click()) end
return { update = update, hide = hide, reset = reset, dismiss = dismiss, back = back, dismissed = function() return G.off end,
    dragging = dragging, wants = wants, active = function() return G.active end }
end
end
