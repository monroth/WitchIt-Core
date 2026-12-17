-- Marks: bright dots and lines at 3D points, seen through walls, of a constant size on the screen.
-- (TODO 305, user 22.11: the marks looked unlike the game and lagged a little behind the camera - they were
-- widgets placed on the screen from the camera of the frame before.) They are drawn in the level, in the game's
-- own material, WorldKit's pak (M_Mark: unlit, no fog, drawn over everything, a colour and an opacity - TODO 325: the
-- game's gizmo material took Creative's fog and every colour went blue-grey; user 24.11 "draw over everything, build
-- our own material"; built by the Linux editor with Microsoft's shader compiler, content/build-marks.sh):
-- a dot is a ball, a line a rod. The engine draws them with the camera of its frame; only their size follows
-- the camera here (as the game sizes its own gizmo), which does not show. A mesh mark is a see-through copy of a mesh
-- at its place, turn and size (TODO 308/319: an object's mesh exactly, in the same material), or with wire its
-- triangles' edges alone (M_MarkWire: M_Mark drawn as a wireframe - TODO 381, Anium 12-09 "there should be some
-- outlines so you can see the shape exactly"). A mark on a part of an object (on = the part: the hitbox view's lines and
-- copies) is fastened to that part and of its size in the level: the engine moves it with the part, and nothing of it
-- is done again here while the camera or the object moves (review 23.11: up to 900 lines were placed again each
-- frame of a flight).
return function(R, C, K)
    local M = K.M
    local v3, vadd, vsub, vmul, vdot, vlen = M.v3, M.vadd, M.vsub, M.vmul, M.vdot, M.vlen
    local MATERIAL, WIRE = '/Game/WorldKit/M_Mark.M_Mark', '/Game/WorldKit/M_MarkWire.M_MarkWire'
    local SHAPE = { dot = '/Engine/BasicShapes/Sphere.Sphere', line = '/Engine/BasicShapes/Cylinder.Cylinder' }   -- (both 100 across; the rod 100 long, along Z)
    local ZERO = { Pitch = 0, Yaw = 0, Roll = 0 }
    -- (marks no longer wanted wait hidden for the next of their shape, at most this many: the rest are destroyed -
    -- walking with the hitbox view on met ever new objects, TODO 308)
    local SPARE = 32
    function K.newMarks()
        local Mk = { level = nil, items = {}, want = {}, spare = {} }
        -- A mark's drawing goes: hidden into the spares (the oldest spare beyond SPARE destroyed).
        local function release(key)
            local it = Mk.items[key]
            Mk.items[key] = nil
            if not R.valid(it.actor) then return end
            if it.shown then it.shown = false; it.actor:SetActorHiddenInGame(true) end
            if it.on then it.on = false; it.actor:K2_DetachFromActor(1, 1, 1) end   -- (EDetachmentRule KeepWorld)
            table.insert(Mk.spare, it)
            if #Mk.spare > SPARE then
                local old = table.remove(Mk.spare, 1)
                if R.valid(old.actor) then old.actor:K2_DestroyActor() end
            end
        end
        -- the drawing of a mark: its actor and its material (every slot of its mesh); a spare of its shape, else made
        local function item(m)
            local shape = m.mesh or R.asset(SHAPE[m.kind])
            local id = shape and m.kind .. (m.wire and '/wire:' or ':') .. tostring(shape:GetAddress())
            local it = Mk.items[m.key]
            if it and it.id == id and R.valid(it.actor) then return it end
            if it then release(m.key) end   -- (the key's other shape)
            for i, s in ipairs(Mk.spare) do
                if s.id == id and R.valid(s.actor) then
                    table.remove(Mk.spare, i)
                    s.size, s.pos, s.a, s.b, s.rot, s.scale = nil, nil, nil, nil, nil, nil   -- (placed anew)
                    Mk.items[m.key] = s
                    return s
                end
            end
            local material = R.asset(m.wire and WIRE or MATERIAL)
            local a = material and shape and K.drawActor(nil, shape)
            if not a then return nil end
            local c = a.StaticMeshComponent
            local mid = c:CreateDynamicMaterialInstance(0, material, FName('None'))
            for slot = 1, c:GetNumMaterials() - 1 do c:SetMaterial(slot, mid) end
            it = { actor = a, mid = mid, id = id, shown = true }
            Mk.items[m.key] = it
            return it
        end
        -- list of { key, pos={X,Y,Z}, color, size(px), kind="dot" } or { key, a=pos, b=pos, color, size, kind="line" }
        -- or { key, mesh=a static mesh, pos, rot={Pitch,Yaw,Roll}, scale={X,Y,Z}, color, kind="mesh" }; opacity
        -- (0..1) of any: 1 unless told. On a part (on = a scene component): a line { key, on, a, b (where they are now),
        -- width (cm), color, kind="line" }, a mesh { key, on, mesh, color, kind="mesh", wire } (a copy of the part's mesh on
        -- it; wire: its triangles' edges).
        function Mk:set(list) self.want = list or {} end
        local function same(a, b) return a and b and a.X == b.X and a.Y == b.Y and a.Z == b.Z end
        local function sameRot(a, b) return a and b and a.Pitch == b.Pitch and a.Yaw == b.Yaw and a.Roll == b.Roll end
        -- Is the mark's drawing fastened to its part now (the engine's own answer: a part gone, or another one at its
        -- address, has let it go)?
        local function fastened(it, m)
            local parent = R.valid(it.actor:K2_GetRootComponent():GetAttachParent())
            return parent ~= nil and parent:GetAddress() == m.on:GetAddress()
        end
        local function fasten(it, m)
            if m.kind == "line" then
                local d = vsub(m.b, m.a)
                local w = m.width / 100
                it.actor:K2_TeleportTo(vadd(m.a, vmul(d, 0.5)), M.mToRot(M.mBetween(M.MI.Z, d)))
                it.actor:SetActorScale3D(v3(w, w, math.max(vlen(d), 0.01) / 100))
                it.actor:K2_AttachToComponent(m.on, FName('None'), 1, 1, 1, false)   -- (EAttachmentRule KeepWorld)
            else
                it.actor:K2_AttachToComponent(m.on, FName('None'), 2, 2, 2, false)   -- (SnapToTarget: the part's place, turn and size)
            end
            it.on = true
        end
        -- Draws what was set. True while a mark waits for its drawing (its shape or material not in memory yet):
        -- update again later.
        function Mk:update(pc)
            if not pc then return false end
            local level = K.levelKey()
            if self.level ~= level then self.level, self.items, self.spare = level, {}, {} end   -- (another level's are gone with it)
            if #self.want == 0 and next(self.items) == nil then return false end
            local layout = K.libs().layout
            local sc = layout:GetViewportScale(pc)
            local vw = layout:GetViewportSize(pc).X
            local cam = pc.PlayerCameraManager
            local cl, cr, fov = cam:GetCameraLocation(), cam:GetCameraRotation(), cam:GetFOVAngle()
            -- (a mark whose place and size and the camera did not change stays as drawn)
            local view = table.concat({ cl.X, cl.Y, cl.Z, cr.Pitch, cr.Yaw, cr.Roll, vw, sc, fov }, " ")
            local still = view == self.view
            self.view = view
            local eye, ahead = v3(cl.X, cl.Y, cl.Z), (M.axes(cr))
            -- the size in the level of n points of the screen (slate units: pixels over the scale) at p
            local perPoint = 2 * math.tan(math.rad(fov) / 2) / math.max(1, vw) * sc
            local function across(p, n) return math.max(10, vdot(vsub(p, eye), ahead)) * perPoint * n end
            -- (the marks not wanted now go first: their drawings serve the new ones)
            local wanted = {}
            for _, m in ipairs(self.want) do wanted[m.key] = true end
            for k in pairs(self.items) do if not wanted[k] then release(k) end end
            local waiting = false
            for _, m in ipairs(self.want) do
                local it = item(m)
                waiting = waiting or it == nil
                if it then
                    if m.on then
                        if not (it.shown and fastened(it, m)) then fasten(it, m) end
                    elseif m.kind == "mesh" then
                        -- (its size is its own, not the screen's: it moves only when its mesh moved)
                        if not (it.shown and same(it.pos, m.pos) and sameRot(it.rot, m.rot) and same(it.scale, m.scale)) then
                            it.pos, it.rot, it.scale = m.pos, m.rot, m.scale
                            it.actor:K2_TeleportTo(m.pos, m.rot)
                            it.actor:SetActorScale3D(m.scale)
                        end
                    elseif not (still and it.shown and it.size == m.size and (m.kind == "line" and same(it.a, m.a) and same(it.b, m.b) or m.kind ~= "line" and same(it.pos, m.pos))) then
                        it.size, it.pos, it.a, it.b = m.size, m.pos, m.a, m.b
                        if m.kind == "line" then
                            local d = vsub(m.b, m.a)
                            local mid = vadd(m.a, vmul(d, 0.5))
                            local w = across(mid, m.size or 3) / 100
                            it.actor:K2_TeleportTo(mid, M.mToRot(M.mBetween(M.MI.Z, d)))
                            it.actor:SetActorScale3D(v3(w, w, math.max(vlen(d), 0.01) / 100))
                        else
                            local s = across(m.pos, m.size or 10) / 100
                            it.actor:K2_TeleportTo(m.pos, ZERO)
                            it.actor:SetActorScale3D(v3(s, s, s))
                        end
                    end
                    if it.color ~= m.color then
                        it.color = m.color
                        it.mid:SetVectorParameterValue(FName('Color'), m.color)
                    end
                    if it.opacity ~= (m.opacity or 1) then
                        it.opacity = m.opacity or 1
                        it.mid:SetScalarParameterValue(FName('Opacity'), it.opacity)
                    end
                    if not it.shown then it.shown = true; it.actor:SetActorHiddenInGame(false) end
                end
            end
            return waiting
        end
        function Mk:clear()
            self.want = {}
            for k in pairs(self.items) do release(k) end
        end
        return Mk
    end
end
