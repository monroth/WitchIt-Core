-- The Marker view key (user 11-22, TODO 301): plain -> labels -> objects -> plain. In 'objects' only what is
-- seen in play stays: a look's real objects (L.spawn, L.real); its other parts and what a kind drew on the
-- block itself (a respawn point's ghost) are hidden and met by no click, and come back in the next view.
FName=function(s) return s end
local game=dofile('review-tests/reflection/game.lua')
local PATHS={WidgetComponent='/Script/UMG.WidgetComponent'}
FText=function(s) return s end
local frames,arrivals={},{}
local function run() local list=frames;frames={};for _,fn in ipairs(list) do fn() end end
local R={log=function() end,next_frame=function(fn) frames[#frames+1]=fn;return function() end end,valid=function(v) return v end,
    post=function() end,call=function(fn,...) fn(...) end,on=function() end,
    on_asset = function(_,fn) arrivals[#arrivals+1]=fn;return function() end end, native={},packages={WorldKit={on_selection=function() end,on_changed=function() end}}}
local hooks={post=function() end,on=function() end}
local C={state=function() end,session=function() return {pc={}} end,HOST_WIDGET='host',
    scoped=function() return {actors=function() end,post=function() end,on=function() end} end,on_playtest=function() end,on_session=function() end}
local serial=0
local function part(class,owner)
    local path=class:find('/',1,true) and class or PATHS[class] or '/Script/Engine.'..class
    class=class:match('([^.]+)$')
    serial=serial+1
    local c={class=class,id=serial,bVisible=true,collision=nil,owner=owner}
    function c:GetAddress() return self.id end
    function c:SetMobility() end
    function c:SetComponentTickEnabled() end
    function c:K2_AttachToComponent() end
    function c:IsA(path) return path=='/Script/Engine.PrimitiveComponent' and self.class~='DecalComponent' end
    function c:SetVisibility(v) self.bVisible=v end
    function c:K2_DestroyComponent() self.dead=true end
    if class~='DecalComponent' then
        function c:SetCollisionEnabled(v) self.collision=v end
        function c:GetCollisionEnabled() return self.collision end
        function c:SetGenerateOverlapEvents() end
        function c:SetCastShadow() end
        function c:SetCollisionResponseToAllChannels() end
    end
    if class=='WidgetComponent' then
        function c:SetWidgetSpace() end
        function c:SetDrawAtDesiredSize() end
        function c:SetPivot() end
        function c:SetWidget() end
    end
    return game.stub(path,c)
end
local function actor()
    serial=serial+1
    local a={id=serial,parts={},RootComponent={root=true}}
    a.parts[1]=part('StaticMeshComponent',a)   -- (the block's own mesh)
    function a:GetAddress() return self.id end
    function a:K2_GetActorLocation() return {X=0,Y=0,Z=0} end
    function a:K2_GetActorRotation() return {Yaw=0} end
    function a:GetTransform() return {Rotation={X=0,Y=0,Z=0,W=1}} end
    function a:K2_GetComponentsByClass(class)
        local out={}
        for _,c in ipairs(self.parts) do
            if not c.dead and (class=='/Script/Engine.DecalComponent' and c.class=='DecalComponent' or c:IsA(class)) then out[#out+1]=c end
        end
        return out
    end
    function a:AddComponentByClass(class) local c=part(class,self);self.parts[#self.parts+1]=c;return c end
    function a:SetActorHiddenInGame() end
    function a:SetActorEnableCollision() end
    return game.stub('/Game/Blueprints/StaticProps/Placeable/BP_PlaceableStaticProp.BP_PlaceableStaticProp_C',a)
end
StaticFindObject=function() return {Create=function() return {WidgetTree={}} end} end
StaticConstructObject=function() return {Font={},SetFont=function() end,SetText=function() end,SetColorAndOpacity=function() end,
    SetShadowOffset=function() end,SetShadowColorAndOpacity=function() end,SetJustification=function() end,
    SetDesiredSizeOverride=function() end,SetBrushFromTexture=function() end} end
local drawn={}
local kinds={
    -- (a cauldron: its mesh is the real thing, its arrow a helper)
    pot={label=function() return 'Pot' end,look=function(a,info,L) drawn.mesh=L.real(L.part('StaticMeshComponent'));drawn.arrow=L.part('StaticMeshComponent') end},
    -- (a respawn point: a ghost the kind draws on the block itself, as Fill a Pot+ does)
    -- (a kind whose part comes with its asset, after the look is drawn - as Imposturous' field outline)
    late={look=function(a,info,L) L.asset('mesh',function() drawn.late=L.part('StaticMeshComponent') end) end},
    spawn={look=function(a) for _,c in ipairs(drawn.ghost or {}) do c:K2_DestroyComponent() end
        drawn.ghost={a:AddComponentByClass('/Script/Engine.StaticMeshComponent'),a:AddComponentByClass('/Script/Engine.DecalComponent')}
        drawn.ghost[1]:SetCollisionEnabled(1) end},
}
local rows={}
local M={asset=function(p) return p end,values=function(t) return t end,
    kindOf=function(info) return kinds[info.kind] end,editing=function() return true end,markers=function() return rows end,
    onEditor=hooks,path=function() return '' end,marker=function() end}
dofile('candidate/runtime-source/Core/tests/lib/effects.lua')(R,C)
dofile('candidate/runtime-source/MapMarkers/look.lua')(R,C,M)
local pot,spawn,late=actor(),actor(),actor()
rows={{actor=pot,info={kind='pot',colour={R=1,G=1,B=1}}},{actor=spawn,info={kind='spawn'}},{actor=late,info={kind='late'}}}
for _,row in ipairs(rows) do M.look(row.actor,row.info) end
run()
assert(M.view=='plain' and drawn.arrow.bVisible and drawn.mesh.bVisible,'plain: the whole look')
assert(drawn.arrow.collision==1,'plain: a click meets the helper arrow')
M.next_view();run()
assert(M.view=='labels','the key goes on to labels')
local widgets=0;for _,c in ipairs(pot.parts) do if c.class=='WidgetComponent' and not c.dead then widgets=widgets+1 end end
assert(widgets==1,'labels: the marker\'s label is drawn')
M.next_view();run()
assert(M.view=='objects','then to objects only')
assert(drawn.mesh.bVisible and not drawn.arrow.bVisible,'objects: the real mesh stays, the helper arrow is hidden')
assert(drawn.arrow.collision==0 and drawn.mesh.collision==1,'objects: no click meets a hidden helper; the real mesh is still picked')
widgets=0;for _,c in ipairs(pot.parts) do if c.class=='WidgetComponent' and not c.dead then widgets=widgets+1 end end
assert(widgets==0,'objects: no labels')
local ghost=drawn.ghost
assert(not ghost[1].bVisible and not ghost[2].bVisible and ghost[1].collision==0,'objects: what a kind drew on the block itself is hidden, its click box off')
assert(not pot.parts[1].bVisible,'the block\'s own mesh stays hidden under its look')
for _,fn in ipairs(arrivals) do fn('mesh') end
assert(not drawn.late.bVisible and drawn.late.collision==0,'objects: a helper part made later (its asset came) is hidden and met by nothing too')
-- (one helper for every view of this machine: a part another view hid too stays hidden until both give it back)
M.hide(spawn,'map preview',{drawn.ghost[1]})
M.next_view();run()
assert(M.view=='plain' and drawn.arrow.bVisible and not ghost[1].bVisible and ghost[2].bVisible,'plain again: everything is back but what the other view still hides')
M.show(spawn,'map preview')
assert(ghost[1].dead and ghost[1].bVisible and ghost[1].collision==1,'the old ghost was given back as it was before its kind replaced it')
print('PASS marker view: plain, labels, objects only (real objects kept, helpers hidden and not clicked)')
