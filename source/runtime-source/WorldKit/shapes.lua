-- Hitboxes: an object's collision as the physics engine has it (TODO 308). Each mesh with collision has simple
-- shapes in its mesh's body setup - boxes, spheres, capsules, tapered capsules and convex hulls - read here as line
-- segments in the mesh's own space; a mesh whose collision is the mesh itself (the body setup says "use complex as
-- simple", or it has no simple shape) is told apart: its hitbox is its mesh.
--   K.hitboxes(actor) -> { {comp = mesh component, edges = { {p, q}, ... }, complex = true|nil}, ... }
--   K.placeOf(comp)   -> function(p) the world point of a point of the component's space (its place, turn, size)
return function(R, C, K, M)
    local v3, vadd, vsub, vmul, vmul3, vcross, mFromRot, mApply = M.v3, M.vadd, M.vsub, M.vmul, M.vmul3, M.vcross, M.mFromRot, M.mApply
    local SEG = 16   -- (segments of a circle)
    local COMPLEX_AS_SIMPLE = 3   -- (ECollisionTraceFlag CTF_UseComplexAsSimple)
    local function vec(v) return v3(v.X, v.Y, v.Z) end
    local function rot(r) return mFromRot({ Pitch = r.Pitch, Yaw = r.Yaw, Roll = r.Roll }) end
    -- A quaternion {X,Y,Z,W} turning v (a convex hull's own transform is kept as one).
    local function qApply(q, v)
        local u = v3(q.X, q.Y, q.Z)
        local t = vmul(vcross(u, v), 2)
        return vadd(vadd(v, vmul(t, q.W)), vcross(u, t))
    end
    local function circle(edges, c, u, w, r, from, to)
        from, to = from or 0, to or 2 * math.pi
        local prev
        for i = 0, SEG do
            local a = from + (to - from) * i / SEG
            local p = vadd(c, vadd(vmul(u, math.cos(a) * r), vmul(w, math.sin(a) * r)))
            if prev then edges[#edges + 1] = { prev, p } end
            prev = p
        end
    end
    -- A box of centre c, axes m and half sizes h: its 12 edges.
    local function box(edges, c, m, h)
        local function corner(i)
            local sx, sy, sz = (i & 1 == 0) and -1 or 1, (i & 2 == 0) and -1 or 1, (i & 4 == 0) and -1 or 1
            return vadd(c, mApply(m, v3(sx * h.X, sy * h.Y, sz * h.Z)))
        end
        for i = 0, 7 do
            for _, bit in ipairs({ 1, 2, 4 }) do
                if i & bit == 0 then edges[#edges + 1] = { corner(i), corner(i | bit) } end
            end
        end
    end
    -- A capsule along m's Z: radius r0 at the top end, r1 at the bottom, its straight part half long.
    local function capsule(edges, c, m, r0, r1, half)
        local top, bottom = vadd(c, vmul(m.Z, half)), vsub(c, vmul(m.Z, half))
        circle(edges, top, m.X, m.Y, r0)
        circle(edges, bottom, m.X, m.Y, r1)
        for _, s in ipairs({ 1, -1 }) do
            edges[#edges + 1] = { vadd(top, vmul(m.X, s * r0)), vadd(bottom, vmul(m.X, s * r1)) }
            edges[#edges + 1] = { vadd(top, vmul(m.Y, s * r0)), vadd(bottom, vmul(m.Y, s * r1)) }
        end
        for _, u in ipairs({ m.X, m.Y }) do
            circle(edges, top, u, m.Z, r0, 0, math.pi)
            circle(edges, bottom, u, vmul(m.Z, -1), r1, 0, math.pi)
        end
    end
    local I = { X = v3(1, 0, 0), Y = v3(0, 1, 0), Z = v3(0, 0, 1) }
    -- A convex hull: the edges of its triangles once each (its vertices through its own transform).
    local function convex(edges, e)
        local t = e.Transform
        local q, tr, sc = t.Rotation, vec(t.Translation), vec(t.Scale3D)
        local verts = {}
        for i, p in ipairs(R.values(e.VertexData)) do verts[i - 1] = vadd(tr, qApply(q, vmul3(vec(p), sc))) end
        local idx = R.values(e.IndexData)
        if #idx < 3 then   -- (no triangles kept: the hull's box)
            local lo, hi = vec(e.ElemBox.Min), vec(e.ElemBox.Max)
            return box(edges, vmul(vadd(lo, hi), 0.5), I, vmul(vsub(hi, lo), 0.5))
        end
        local seen = {}
        for i = 1, #idx - 2, 3 do
            for _, pair in ipairs({ { idx[i], idx[i + 1] }, { idx[i + 1], idx[i + 2] }, { idx[i + 2], idx[i] } }) do
                local a, b = math.min(pair[1], pair[2]), math.max(pair[1], pair[2])
                local key = a .. ":" .. b
                if not seen[key] and verts[a] and verts[b] then seen[key] = true; edges[#edges + 1] = { verts[a], verts[b] } end
            end
        end
    end
    -- One mesh's collision in its own space: edges, and whether it is the mesh itself.
    local function bodyEdges(setup)
        local g = setup.AggGeom
        local edges = {}
        for _, e in ipairs(R.values(g.BoxElems)) do box(edges, vec(e.Center), rot(e.Rotation), v3(e.X / 2, e.Y / 2, e.Z / 2)) end
        for _, e in ipairs(R.values(g.SphereElems)) do
            local c, r = vec(e.Center), e.Radius
            circle(edges, c, I.X, I.Y, r); circle(edges, c, I.X, I.Z, r); circle(edges, c, I.Y, I.Z, r)
        end
        for _, e in ipairs(R.values(g.SphylElems)) do capsule(edges, vec(e.Center), rot(e.Rotation), e.Radius, e.Radius, e.Length / 2) end
        for _, e in ipairs(R.values(g.TaperedCapsuleElems)) do capsule(edges, vec(e.Center), rot(e.Rotation), e.Radius0, e.Radius1, e.Length / 2) end
        for _, e in ipairs(R.values(g.ConvexElems)) do convex(edges, e) end
        return edges, setup.CollisionTraceFlag == COMPLEX_AS_SIMPLE or #edges == 0
    end
    local MESH = "/Script/Engine.StaticMeshComponent"
    function K.hitboxes(actor)
        local out = {}
        for _, comp in ipairs(R.values(actor:K2_GetComponentsByClass(K.class(MESH)))) do
            local mesh = K.valid(comp) and comp:GetCollisionEnabled() ~= 0 and R.valid(comp.StaticMesh)   -- (ECollisionEnabled: 0 is none)
            local setup = mesh and R.valid(mesh.BodySetup)
            if setup then
                local edges, complex = bodyEdges(setup)
                out[#out + 1] = { comp = comp, edges = complex and {} or edges, complex = complex or nil }
            end
        end
        return out
    end
    function K.placeOf(comp)
        local l, r, s = comp:K2_GetComponentLocation(), comp:K2_GetComponentRotation(), comp:K2_GetComponentScale()
        local cl, cr, cs = v3(l.X, l.Y, l.Z), rot(r), v3(s.X, s.Y, s.Z)
        return function(p) return vadd(cl, mApply(cr, vmul3(p, cs))) end
    end
end
