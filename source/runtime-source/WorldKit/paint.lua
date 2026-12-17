-- Painting in the level (it moved here from EffectKit: markers and editors draw so): colours of meshes and
-- decals, flat unlit colours. Each machine paints its own; nothing here is sent. (Dots and lines at points: marks.lua.)
--   K.paint(mesh, color, opts)  the colour of a mesh (every material slot): opts.material: a dynamic
--       instance of it (else its own); opts.param: the colour's parameter ('Color'); opts.scalars
--       {name = value}. The instances made.
--   K.decal(decal, material, color, opts)  a decal: an instance of material (opts as K.paint)
--   K.unlit(component, color)  a mesh in one flat colour: not lit, no shadow
--   K.drawActor(path, mesh)  an actor (of the class at path, or showing mesh: a mesh in memory) put in the level to draw with
--   K.colors  pink, blue, green, yellow
return function(R, C, K)
    local function find(path) return StaticFindObject(path) end
    -- The drawing's assets (said once as WorldKit starts: R.assets); nothing is drawn until its asset is in memory.
    R.assets({'/Engine/BasicShapes/Sphere.Sphere', '/Engine/BasicShapes/Cylinder.Cylinder',
        '/Game/WorldKit/M_Mark.M_Mark', '/Game/WorldKit/M_MarkWire.M_MarkWire',
        '/Game/Features/CreativMode/Gizmos/B_MovementGizmo.B_MovementGizmo_C', '/Game/Features/CreativMode/Gizmos/B_RotationGizmo.B_RotationGizmo_C',
        '/Engine/EngineMaterials/Widget3DPassThrough_Opaque.Widget3DPassThrough_Opaque', '/Engine/EngineResources/WhiteSquareTexture.WhiteSquareTexture'})
    local asset = R.asset
    local missing = {}   -- (each drawing not put yet, told once)
    local function set(mid, param, color, scalars)
        mid:SetVectorParameterValue(FName(param), color)
        for name, value in pairs(scalars or {}) do mid:SetScalarParameterValue(FName(name), value) end
    end
    function K.decal(decal, material, color, opts)
        opts = opts or {}
        local mid = find('/Script/Engine.Default__KismetMaterialLibrary'):CreateDynamicMaterialInstance(decal, material, FName('None'), 0)
        set(mid, opts.param or 'Color', color, opts.scalars)
        decal:SetDecalMaterial(mid)
        return mid
    end
    function K.paint(component, color, opts)
        opts = opts or {}
        local param = opts.param or 'Color'
        if not opts.material then
            -- (the engine makes each slot's instance itself)
            component:SetVectorParameterValueOnMaterials(FName(param), {X = color.R, Y = color.G, Z = color.B})
            for name, value in pairs(opts.scalars or {}) do component:SetScalarParameterValueOnMaterials(FName(name), value) end
            return {}
        end
        local mids = {}
        for slot = 0, component:GetNumMaterials() - 1 do
            mids[#mids + 1] = component:CreateDynamicMaterialInstance(slot, opts.material, FName('None'))
            set(mids[#mids], param, color, opts.scalars)
        end
        return mids
    end

    -- Flat: the engine's widget pass-through material (unlit: a texture times a tint), fed white.
    function K.unlit(component, color)
        component:SetCastShadow(false)
        local mid = component:CreateDynamicMaterialInstance(0, asset('/Engine/EngineMaterials/Widget3DPassThrough_Opaque.Widget3DPassThrough_Opaque'), FName('None'))
        mid:SetTextureParameterValue(FName('SlateUI'), asset('/Engine/EngineResources/WhiteSquareTexture.WhiteSquareTexture'))
        mid:SetVectorParameterValue(FName('TintColorAndOpacity'), {R = color.R, G = color.G, B = color.B, A = 1})
        return mid
    end

    K.colors = {
        pink = {R = 1, G = .15, B = .75, A = 1}, blue = {R = .15, G = .45, B = 1, A = 1},
        green = {R = .2, G = 1, B = .35, A = 1}, yellow = {R = 1, G = .85, B = .1, A = 1},
    }
    -- An actor of the class at path (a mesh actor when nil) put in the level for drawing: no collision (no trace and
    -- no game function takes it for a thing of the level), out of sight until placed. With mesh (the mesh itself, in
    -- memory: a drawing's shape, an object's own mesh): a movable mesh actor showing it. nil (logged) when the level has
    -- none to spawn in.
    function K.drawActor(path, mesh)
        local statics = find('/Script/Engine.Default__GameplayStatics')
        local cls = path and asset(path) or not path and find('/Script/Engine.StaticMeshActor')
        local xf = {Rotation = {X = 0, Y = 0, Z = 0, W = 1}, Translation = {X = 0, Y = 0, Z = -100000}, Scale3D = {X = .05, Y = .05, Z = .05}}
        local a = cls and R.valid(statics:BeginDeferredActorSpawnFromClass(C.session().world, cls, xf, 1, nil, 0))
        if not a then
            local what = path or 'a mesh'
            if not missing[what] then missing[what] = true; R.log('WorldKit', 'A drawing is not put in the level yet: %s not in memory (or no level)', what) end
            return
        end
        statics:FinishSpawningActor(a, xf, 0)
        a:SetActorEnableCollision(false)
        if mesh then
            local c = a.StaticMeshComponent
            c:SetMobility(2)
            c:SetStaticMesh(mesh)
            c:SetCollisionEnabled(0)
            c:SetCastShadow(false)
        end
        return a
    end
end
