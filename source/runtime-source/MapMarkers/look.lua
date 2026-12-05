-- A marker's look: its block's own parts are hidden and its kind draws the marker (def.look) out
-- of parts added to the block, and actors of its own (L.spawn). In the editor every marker shows its look; a kind with def.active(s)
-- shows it in those sessions too (a teleporter in a match). Elsewhere, Creative's Playtest among
-- them, the block stays hidden with no look (the game's own objects stand there). Parts load their
-- assets when they come.
local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
return function(R,C,M)
    dofile(dir..'hide.lua')(R,M)   -- (parts hidden on this machine: M.hide, M.show, M.hidden)
    local looks,kept={},{}   -- block address -> its look; block address -> a part its look leaves alone
    local together,outline,helpers,sync_highlight   -- (the kinds outlined together; the 'objects' view's hiding; hover/select mirror: below)
    -- A part's place: a point in the world, and its turn: yaw, pitch and roll in the world, or with
    -- no yaw the block's own turn (all three axes, as the object of a match takes it) and then the
    -- pitch and roll given.
    local function quat(yaw,pitch,roll)
        local y,p,r=math.rad(yaw)/2,math.rad(pitch or 0)/2,math.rad(roll or 0)/2
        local sy,cy,sp,cp,sr,cr=math.sin(y),math.cos(y),math.sin(p),math.cos(p),math.sin(r),math.cos(r)
        return {X=cr*sp*sy-sr*cp*cy,Y=-cr*sp*cy-sr*cp*sy,Z=cr*cp*sy-sr*sp*cy,W=cr*cp*cy+sr*sp*sy}
    end
    local function transform(actor,point,scale,yaw,pitch,roll)
        local t=actor:GetTransform()
        t.Translation=point;t.Scale3D=scale or {X=1,Y=1,Z=1}
        if yaw then t.Rotation=quat(yaw,pitch,roll)
        else
            local a,b=t.Rotation,quat(0,pitch,roll)   -- (the block's turn, then the part's own)
            t.Rotation={W=a.W*b.W-a.X*b.X-a.Y*b.Y-a.Z*b.Z,X=a.W*b.X+a.X*b.W+a.Y*b.Z-a.Z*b.Y,
                Y=a.W*b.Y-a.X*b.Z+a.Y*b.W+a.Z*b.X,Z=a.W*b.Z+a.X*b.Y-a.Y*b.X+a.Z*b.W}
        end
        return t
    end
    M.transform=transform
    -- Does a marker of this kind show its look here: in the editor, or in a session its kind is active in.
    function M.shown(def) return M.editing() or def.active~=nil and def.active(C.session()) end
    -- Only primitive parts collide (a decal or a light has no collision).
    local PRIMITIVE='/Script/Engine.PrimitiveComponent'
    local function solid(c) return c:IsA(M.asset(PRIMITIVE)) end
    local function component(actor,class,point,scale,yaw,pitch,roll)
        local full=class:find('/',1,true) and class or '/Script/'..(class=='NiagaraComponent' and 'Niagara.' or 'Engine.')..class
        local c=actor:AddComponentByClass(M.asset(full),
            true,M.transform(actor,point,scale,yaw,pitch,roll),false)
        c:SetMobility(2);c:SetComponentTickEnabled(false)
        -- The parts hang on the block: they go with it however it moves or turns (the game's gizmo,
        -- several blocks at once, the editors' own tools, the aiming preview).
        c:K2_AttachToComponent(actor.RootComponent,FName('None'),1,1,1,false)
        if solid(c) then c:SetCollisionEnabled(0);c:SetGenerateOverlapEvents(false) end
        if class=='StaticMeshComponent' then c:SetCastShadow(false) end
        return c
    end
    -- A part the editor's pointer meets (its object trace), and nothing else: no player, camera or
    -- other trace (an object trace takes no notice of the channels).
    local function clickable(c) c:SetCollisionEnabled(1);c:SetCollisionResponseToAllChannels(0) end
    -- A look's collision: the hidden block parts none, the look's parts their own - a part hidden here (the
    -- 'objects' view) none. (Selecting and unselecting a block sets every mesh of it solid or not: after that, again.)
    local function settle(look)
        for _,row in ipairs(look.original) do row.part:SetCollisionEnabled(0) end
        for _,part in ipairs(look) do
            if look.clicks[part] and not M.hidden(part) then clickable(part) elseif solid(part) then part:SetCollisionEnabled(0) end
        end
    end
    local function drop(look,actor)
        M.show(actor,'objects')
        for _,cancel in ipairs(look.loads) do cancel() end
        for _,part in ipairs(look) do part:K2_DestroyComponent(actor) end
        for _,a in ipairs(look.actors) do if R.valid(a) then a:K2_DestroyActor() end end
    end
    -- A part the looks of this block leave visible (a kind's own helper, such as a radius sphere).
    function M.keep(actor,part) kept[actor:GetAddress()]=part end
    -- A marker's label (def.label(info): its text) above it while labels are on: a widget on the
    -- screen at its place, so it faces the camera by itself.
    local HOST=C.HOST_WIDGET
    -- How the editor shows markers (the Marker view key, this machine only): 'plain'; 'labels' (each with its
    -- label); 'objects' - only what is seen in play (user 11-22: maps are crowded with markers): a look's real
    -- objects (L.spawn, L.real), its helpers (every other part, and what a kind draws on the block itself)
    -- hidden and not met by a click.
    M.view='plain'
    local VIEWS={plain='labels',labels='objects',objects='plain'}
    -- MapMarkers alone says whether a marker block is there (review 11-22: Fill a Pot+ hid its markers too, and a
    -- guest's look depended on whose hook ran first): shown (the editor, a kind active in the session) it is seen and
    -- met as its look says; else it is hidden and nothing meets it, on every machine - the game sends a guest that a
    -- block is hidden, not that it lets things through (live 11-21: guests ran into the hidden cauldron markers).
    -- (shown again - a playtest back in the editor: what was hidden here comes back; the rest stays as the game has it,
    -- the aiming preview among them)
    local hidden={}   -- block address -> true while hidden here
    local function present(actor,shown)
        local key=actor:GetAddress()
        if shown==not hidden[key] then return end
        hidden[key]=not shown or nil
        actor:SetActorHiddenInGame(not shown);actor:SetActorEnableCollision(shown)
    end
    -- Give the block the look of its marker (again after a change).
    local function draw(actor,info)
        local def=M.kindOf(info)
        present(actor,M.shown(def))
        if not def.look then return end   -- (a kind its own editor draws)
        local key=actor:GetAddress()
        local old=looks[key]
        if old then drop(old,actor) end
        local list={original=old and old.original or {},loads={},actors={},clicks={},real={},info=info};looks[key]=list
        if not old then
            for _,part in ipairs(M.values(actor:K2_GetComponentsByClass(M.asset('/Script/Engine.PrimitiveComponent')))) do
                if not kept[key] or part:GetAddress()~=kept[key]:GetAddress() then
                    list.original[#list.original+1]={part=part,visible=part.bVisible,collision=part:GetCollisionEnabled()}
                    part:SetVisibility(false,false)   -- (unseen, and not met either: settle)
                end
            end
        end
        C.state('MapMarkers','Marker look '..tostring(def.name),M.shown(def) and 'drawn' or 'hidden - the kind is not active in this session and this is not the editor')
        if not M.shown(def) then settle(list);return end
        local p=actor:K2_GetActorLocation()
        local L={at=p,list=list}
        -- A widget on the screen at a height above the marker (z), pivot: its point there.
        local function screen(make,z,pivot)
            local pc=C.session().pc
            local w=StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):Create(pc,M.asset(HOST),pc)
            w.WidgetTree.RootWidget=make(w.WidgetTree)
            local part=L.part('/Script/UMG.WidgetComponent',{X=p.X,Y=p.Y,Z=p.Z+z},nil,0)
            part:SetWidgetSpace(1);part:SetDrawAtDesiredSize(true);part:SetPivot(pivot);part:SetWidget(w)
            return part
        end
        -- A picture (texture) in a colour, size by size, on the screen above the marker, as the game
        -- shows its objects (a cauldron's sign in a match: 64).
        function L.icon(texture,c,z,size)
            return screen(function(tree)
                local image=StaticConstructObject(M.asset('/Script/UMG.Image'),tree)
                image:SetDesiredSizeOverride({X=size,Y=size})
                L.asset(texture,function(value) image:SetBrushFromTexture(value,false) end)
                image:SetColorAndOpacity({R=c.R,G=c.G,B=c.B,A=1})
                return image
            end,z,{X=.5,Y=.5})
        end
        function L.label(text,c) screen(function(tree)
            local words=StaticConstructObject(M.asset('/Script/UMG.TextBlock'),tree)
            local font=words.Font;font.Size=16;words:SetFont(font)
            words:SetText(FText(text))
            words:SetColorAndOpacity({SpecifiedColor={R=c.R,G=c.G,B=c.B,A=1},ColorUseRule=0})
            words:SetShadowOffset({X=1,Y=1});words:SetShadowColorAndOpacity({R=0,G=0,B=0,A=.9})
            words:SetJustification(1)
            return words
        end,150,{X=.5,Y=1}) end
        function L.asset(path,ready) list.loads[#list.loads+1]=R.on_asset(path,ready) end
        -- In the editor a mesh part is what a click on the marker meets.
        local editing=M.editing() and not actor.IsPreview
        -- (the 'objects' view: a part is a helper - hidden, met by nothing - from its making, whenever it is made, a
        -- part an asset's arrival adds too, until L.real says it is a real object - review 23.11)
        local objects=M.view=='objects' and M.editing()
        function L.part(class,position,scale,yaw,pitch,roll)
            local c=component(actor,class,position or p,scale,yaw,pitch,roll);list[#list+1]=c
            if editing and (class=='StaticMeshComponent' or class=='BoxComponent') then list.clicks[c]=true;clickable(c) end
            if objects then M.hide(actor,'objects',{c}) end
            return c
        end
        -- A part seen in play as it is here (the kind's real object): kept in the 'objects' view.
        function L.real(part) list.real[part:GetAddress()]=true;M.show(actor,'objects',part);return part end
        -- A mesh tinted with the marker's colour (its 'Color' parameter).
        function L.mesh(path,scale,mat)
            local c=L.part('StaticMeshComponent',p,scale)
            local function tint() R.packages.WorldKit.paint(c,info.colour) end
            L.asset(path,function(value) c:SetStaticMesh(value);tint() end)
            if mat then L.asset(mat,function(value) c:SetMaterial(0,value);tint() end) end
            return c
        end
        -- A Niagara system of the look.
        function L.niagara(path)
            local c=L.part('NiagaraComponent')
            L.asset(path,function(value) c:SetAsset(value,true);c:Activate(true) end)
            return c
        end
        -- An actor of the look (a kind's real object): make(init) spawns it with init(actor) run
        -- before it starts; it is this machine's only, without collision, goes with the look and
        -- moves with the block (the aiming preview, a drag).
        -- In the editor a click on it selects the marker (its meshes again on the block, below).
        function L.spawn(make)
            local a=make(function(made) made:SetReplicates(false) end)
            if not a then return end
            a:SetActorEnableCollision(false)
            -- (a look stands still on its block: a physics object - the Carry valuables item - would come off it and,
            -- met by nothing, fall through the world; Anium 04.12)
            for _,c in ipairs(M.values(a:K2_GetComponentsByClass(M.asset(PRIMITIVE)))) do
                if R.valid(c) then c:SetSimulatePhysics(false) end
            end
            a:K2_AttachToActor(actor,FName('None'),1,1,1,false)
            -- (gameplay actors such as Catch Luaq / Pumpkin ghost turn on custom-depth highlight in
            -- BeginPlay; strip gameplay highlight in the editor and follow the marker's own hover/select)
            if editing then
                for _,c in ipairs(M.values(a:K2_GetComponentsByClass(M.asset(PRIMITIVE)))) do
                    if R.valid(c) and c.SetRenderCustomDepth then c:SetRenderCustomDepth(false) end
                end
                if R.next_frame then
                    list.loads[#list.loads+1]=R.next_frame(function() if R.valid(actor) then sync_highlight(actor) end end)
                end
            end
            if editing then
                -- (each visible mesh again on the block, unseen and fastened to the mesh, wherever it
                -- goes: the pointer's triangles, below; a mesh with no simple shape also gets its box,
                -- which the game's pointer meets first)
                for _,mesh in ipairs(M.values(a:K2_GetComponentsByClass(M.asset('/Script/Engine.StaticMeshComponent')))) do
                    local model=mesh.StaticMesh
                    if mesh:IsVisible() and model:IsValid() then
                        local copy=L.real(L.part('StaticMeshComponent',p,nil,0));copy:SetStaticMesh(model)
                        copy:K2_AttachToComponent(mesh,FName('None'),2,2,2,false);copy:SetVisibility(false,false)
                        local body=model.BodySetup
                        local shapes=body:IsValid() and body.AggGeom
                        if not (shapes and (body.CollisionTraceFlag==3 or #M.values(shapes.BoxElems)+#M.values(shapes.SphereElems)
                            +#M.values(shapes.SphylElems)+#M.values(shapes.ConvexElems)>0)) then
                            local lo,hi={},{}
                            mesh:GetLocalBounds(lo,hi)
                            local box=L.real(L.part('BoxComponent',p,nil,0))
                            box:K2_AttachToComponent(mesh,FName('None'),2,2,2,false)
                            box:K2_SetRelativeLocation({X=(lo.X+hi.X)/2,Y=(lo.Y+hi.Y)/2,Z=(lo.Z+hi.Z)/2},false,{},false)
                            -- (at least 1 cm thick: a flat mesh, a rune's plane, has none)
                            box:SetBoxExtent({X=math.max(1,(hi.X-lo.X)/2),Y=math.max(1,(hi.Y-lo.Y)/2),Z=math.max(1,(hi.Z-lo.Z)/2)},false)
                        end
                    end
                end
                -- (an animated mesh - a chicken, the Luaq, the anvil's hammer, the pumpkin ghost - has no model to copy:
                -- its box, round it as it stands now and fastened to it, is what the game's pointer meets - TODO 296)
                for _,mesh in ipairs(M.values(a:K2_GetComponentsByClass(M.asset('/Script/Engine.SkeletalMeshComponent')))) do
                    if mesh:IsVisible() then
                        local origin,extent,radius={},{},{}
                        StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):GetComponentBounds(mesh,origin,extent,radius)
                        local box=L.real(L.part('BoxComponent',{X=origin.X,Y=origin.Y,Z=origin.Z},nil,0))
                        box:K2_AttachToComponent(mesh,FName('None'),1,1,1,false)
                        box:SetBoxExtent({X=math.max(1,extent.X),Y=math.max(1,extent.Y),Z=math.max(1,extent.Z)},false)
                    end
                end
            end
            list.actors[#list.actors+1]=a
            return a
        end
        if def.look then def.look(actor,info,L) end
        if M.view=='labels' and def.label and M.editing() then L.label(def.label(info),info.colour or def.tint) end
        if objects then helpers(actor,list) end
        settle(list)
        if together[info.kind] then outline(actor,true) end
    end
    -- The 'objects' view: what a kind drew on the block itself, beside its look's parts (a respawn point's ghost), is
    -- hidden too (the look's own parts are as they are made: L.part); shown again as the look is dropped.
    local DECAL='/Script/Engine.DecalComponent'
    function helpers(actor,list)
        local skip={}
        for _,row in ipairs(list.original) do skip[row.part:GetAddress()]=true end
        if kept[actor:GetAddress()] then skip[kept[actor:GetAddress()]:GetAddress()]=true end
        local parts={}
        for _,class in ipairs({PRIMITIVE,DECAL}) do
            for _,part in ipairs(M.values(actor:K2_GetComponentsByClass(M.asset(class)))) do
                local a=part:GetAddress()
                if not skip[a] and not list.real[a] then parts[#parts+1]=part end
            end
        end
        M.hide(actor,'objects',parts)
    end
    -- Kinds whose markers go together (def.together): while one of them is selected in the editor,
    -- every marker of its kind has the game's selection outline.
    local SELECTED=253   -- (the custom depth stencil the game's selection outline is drawn with)
    together={}    -- kind name -> true while its markers are outlined
    function outline(actor,on)
        local parts=M.values(actor:K2_GetComponentsByClass(M.asset(PRIMITIVE)))
        local look=looks[actor:GetAddress()]
        for _,a in ipairs(look and look.actors or {}) do
            if R.valid(a) then for _,c in ipairs(M.values(a:K2_GetComponentsByClass(M.asset(PRIMITIVE)))) do parts[#parts+1]=c end end
        end
        for _,c in ipairs(parts) do c:SetRenderCustomDepth(on);if on then c:SetCustomDepthStencilValue(SELECTED) end end
    end
    local function regroup()
        local pc=C.session().pc
        local now,selected={},{}
        if M.editing() and R.valid(pc) and pc.CurrentPlayMode<=2 then
            for _,actor in ipairs(M.values(pc.SelectedActors)) do
                if R.valid(actor) and not actor.IsPreview then
                    selected[actor:GetAddress()]=true
                    local info,def=M.marker(actor)
                    if info and def.together then now[info.kind]=true end
                end
            end
        end
        for _,row in ipairs(M.markers()) do
            local kind=row.info.kind
            if now[kind] then outline(row.actor,true)
            elseif together[kind] and not selected[row.actor:GetAddress()] then outline(row.actor,false) end
        end
        together=now
    end
    -- (after the game's own selection outline has changed: WorldKit tells it once a frame)
    R.packages.WorldKit.on_selection(regroup)
    -- Playtest begins or ends: the selection's outlines again.
    C.on_playtest(function() R.next_frame(regroup) end)
    -- Where markers show (M.shown: the editor, a kind's own mode) changes with the session - Playtest begins or ends,
    -- a guest learns it is in Creative only once its game state arrives (live VM1 05.12: two markers came before and
    -- stayed hidden): every marker drawn again, with its look or without.
    local showing
    C.on_session(function(s)
        local now=tostring(s.mode)..'|'..tostring(s.is_playtest)
        if now==showing then return end
        showing=now
        for _,row in ipairs(M.markers()) do M.look(row.actor,row.info) end
    end)
    -- Looks are drawn a frame after they are asked for, all of that frame together, each block once
    -- (a layout's blocks arrive and load in one go): a kind's look sees the batch's number
    -- (M.batch) to work out what the whole map has once per batch, not once per marker.
    local pending,batch,drawing={},nil,nil
    M.batch=0
    local function flush()
        batch=nil
        local list=pending;pending={}
        drawing={};M.batch=M.batch+1
        -- (each look on its own: one that fails leaves the others drawn)
        for key,row in pairs(list) do
            if R.valid(row.actor) then drawing[key]=true;R.call(draw,row.actor,row.info) end
        end
        drawing=nil
    end
    function M.look(actor,info)
        local key=actor:GetAddress()
        if drawing and drawing[key] then return end   -- (drawn in this batch, with the whole map)
        pending[key]={actor=actor,info=info}
        if not batch then batch=R.next_frame(flush) end
    end
    -- The block is no marker any more: its own parts come back.
    function M.unlook(actor)
        local key=actor:GetAddress();local old=looks[key]
        pending[key]=nil
        if not old then return end
        drop(old,actor)
        for _,row in ipairs(old.original) do row.part:SetVisibility(row.visible,false);row.part:SetCollisionEnabled(row.collision) end
        looks[key]=nil
    end

    -- The next view (the key in the editor): every marker is drawn again.
    function M.next_view()
        M.view=VIEWS[M.view]
        C.state('MapMarkers','Marker view',M.view=='objects' and 'objects - only what is seen in play' or M.view)
        for _,row in ipairs(M.markers()) do M.look(row.actor,row.info) end
    end
    R.on('world_end',function() M.view='plain' end)
    -- A block placed, moved, changed or taken away in the editor (other: its marker, nil for a block
    -- that is no marker): the markers whose look depends on it (def.depends(info, other)) are drawn
    -- again.
    function M.changed(actor,other)
        if not M.editing() then return end
        for _,row in ipairs(M.markers()) do
            if row.def.depends and (not actor or row.actor:GetAddress()~=actor:GetAddress()) and row.def.depends(row.info,other) then
                M.look(row.actor,row.info)
            end
        end
    end
    -- Blocks moved, placed or taken away in the editor (WorldKit tells it once a frame): a moved
    -- marker is drawn again where it went, and the markers that depend on other blocks once; a
    -- layout shows its markers.
    R.packages.WorldKit.on_changed(function(moved,added)
        if not M.editing() then return end
        local others=added
        for _,actor in ipairs(moved) do
            local info=M.marker(actor)
            if info then M.look(actor,info);M.changed(actor,info) else others=true end
        end
        if others then M.changed(nil,nil) end
    end)
    M.onEditor.on('layout_loaded',function()
        for _,row in ipairs(M.markers()) do M.look(row.actor,row.info) end
    end)
    -- A marker block that arrives (placed, loaded or replicated to a guest; on a guest also when the host changed its
    -- record - MapKit's mapkit.block, TODO 316), or is there when the
    -- session's mode becomes known, gets its look: in the editor, or in a session its kind is
    -- active in; elsewhere it is hidden (present). Then its listeners hear it (M.on_arrival). Never in
    -- a vanilla session.
    local placeable='/Game/Blueprints/StaticProps/Placeable/BP_PlaceableStaticProp.BP_PlaceableStaticProp_C'
    -- (the markers that arrived, told once a frame: which kinds, drawn or hidden - live 11-21 some guests'
    -- markers were not recognized and no log said which)
    local arrived
    C.scoped(function(s) return s.mode~='vanilla' and s.mode~='none' end).actors(placeable..':InitMaterialsBySavedIndices',placeable,function(actor)
        local info,def=M.reread(actor)
        if not info then return end
        local shown=M.shown(def)
        if shown then M.look(actor,info) else present(actor,false) end
        M.arrived(actor,info,def)
        if not arrived then
            arrived={}
            R.next_frame(function()
                local parts={}
                for name,n in pairs(arrived) do parts[#parts+1]=name..' '..n end
                table.sort(parts)
                R.log('MapMarkers','Markers arrived: %s',table.concat(parts,', '))
                arrived=nil
            end)
        end
        local name=tostring(def.title or def.name)..(shown and ' (drawn)' or ' (hidden, nothing meets it)')
        arrived[name]=(arrived[name] or 0)+1
    end)
    -- Mirror the marker block's editor hover / selection highlight onto its spawned look actors,
    -- and keep gameplay custom-depth highlights off when the marker itself is not highlighted.
    function sync_highlight(actor)
        if not R.valid(actor) then return end
        local look=looks[actor:GetAddress()]
        if not look or #look.actors==0 then return end
        local on,stencil=false,SELECTED
        if together[look.info.kind] then
            on,stencil=true,SELECTED
        else
            local ref
            for _,row in ipairs(look.original) do if R.valid(row.part) and solid(row.part) then ref=row.part;break end end
            if not ref then for _,p in ipairs(look) do if R.valid(p) and solid(p) then ref=p;break end end end
            if ref and ref.bRenderCustomDepth~=nil then
                on=ref.bRenderCustomDepth==true
                stencil=ref.CustomDepthStencilValue or SELECTED
            elseif actor.IsHighlighted~=nil then
                on=actor.IsHighlighted==true
            end
        end
        for _,a in ipairs(look.actors) do
            if R.valid(a) then
                for _,c in ipairs(M.values(a:K2_GetComponentsByClass(M.asset(PRIMITIVE)))) do
                    if R.valid(c) and c.SetRenderCustomDepth then
                        c:SetRenderCustomDepth(on)
                        if on and c.SetCustomDepthStencilValue then c:SetCustomDepthStencilValue(stencil) end
                    end
                end
            end
        end
    end
    for _,method in ipairs({'SelectForEditing','UnselectFromEditing'}) do
        M.onEditor.post('/Game/Blueprints/StaticProps/Placeable/BP_PlaceableActor.BP_PlaceableActor_C:'..method,function(actor)
            local look=looks[actor:GetAddress()];if look then settle(look);sync_highlight(actor) end
        end)
    end
    for _,method in ipairs({'SetHighlight','SetHighlightChannel','RefreshHighlight'}) do
        M.onEditor.post('/Game/Blueprints/StaticProps/Placeable/BP_PlaceableActor.BP_PlaceableActor_C:'..method,sync_highlight)
    end
    -- The editor's pointer meets the simple shapes of what is placed (a box round a sign, a hull):
    -- on a marker it meets what is seen, the shapes' triangles (both ways: a flat mesh, a rune, may
    -- show its back), and through a marker's empty space it goes on to what is behind.
    local pickable={'/Game/Blueprints/StaticProps/Placeable/BP_PlaceableActor.BP_PlaceableActor_C',
        '/Game/Blueprints/Props/Bases/B_StaticMeshProp.B_StaticMeshProp_C'}
    local function nearest(pc,ignore,from,to,best)
        local hits={}
        StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):LineTraceMultiForObjects(pc,from,to,{3,1,0},true,
            ignore,0,hits,true,{R=0,G=0,B=0,A=0},{R=0,G=0,B=0,A=0},0)
        for _,row in ipairs(hits) do
            local hit=row:get();local part=hit.Component:Get();local owner=part:GetOwner()
            local p=hit.ImpactPoint
            local d=(p.X-best.from.X)^2+(p.Y-best.from.Y)^2+(p.Z-best.from.Z)^2
            if d<best.d and not part:IsA('/Script/Engine.BoxComponent') then   -- (a look's box only catches the game's pointer)
                for _,class in ipairs(pickable) do
                    if owner:IsA(class) then best.d,best.actor=d,owner;break end
                end
            end
        end
    end
    M.onEditor.post(M.path(M.CR,'B_CreativePlayerController','TransformTrace'),function(pc,pawn,picked,axis)
        local actor=picked:get()
        if axis:get()~=4 or not R.valid(actor) or not looks[actor:GetAddress()] then return end   -- (4: no gizmo arrow)
        local from,to={},{}
        pc:GetMouseTraceStartAndEndPoints(300000,from,to)
        local best={from=from,d=math.huge}
        nearest(pc,{pawn},from,to,best);nearest(pc,{pawn},to,from,best)
        -- (a look with no surface to meet, a respawn point's ghost, keeps the game's pick: its box)
        if best.actor then picked:set(best.actor) end
    end)
    -- A block that ends takes its look with it (a deleted marker, the aiming preview).
    R.on('actor_end',function(actor,reason)
        local key=actor:GetAddress();local look=looks[key]
        if look then
            for _,cancel in ipairs(look.loads) do cancel() end
            for _,a in ipairs(look.actors) do if R.valid(a) then a:K2_DestroyActor() end end
        end
        looks[key],kept[key],pending[key],hidden[key]=nil,nil,nil,nil
        -- (deleted in the editor: 0, destroyed)
        if reason==0 and actor:IsA(placeable) and not actor.IsPreview then M.changed(actor,look and look.info or M.marker(actor)) end
    end)
    R.on('world_end',function()
        for _,look in pairs(looks) do for _,cancel in ipairs(look.loads) do cancel() end end
        looks,kept,pending,batch,together,hidden={},{},{},nil,{},{}
    end)
end
