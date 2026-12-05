-- A look's spawned object in the editor: a click on it selects the marker. Its static meshes are copied onto the
-- block; an animated (skeletal) mesh - a chicken, the Luaq, the anvil's hammer, the pumpkin ghost - gets a box round
-- it as it stands (TODO 296: these could not be clicked).
FName=function(s) return s end
local game=dofile('review-tests/reflection/game.lua')
local PATHS={WidgetComponent='/Script/UMG.WidgetComponent',BoxComponent='/Script/Engine.BoxComponent'}
FText=function(s) return s end
local frames={}
local function run() local list=frames;frames={};for _,fn in ipairs(list) do fn() end end
local R={log=function() end,next_frame=function(fn) frames[#frames+1]=fn;return function() end end,valid=function(v) return v end,
    post=function() end,call=function(fn,...) fn(...) end,on=function() end,
    on_asset = function() return function() end end, native={},packages={WorldKit={on_selection=function() end,on_changed=function() end}}}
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
    function c:SetSimulatePhysics(on) self.physics=on end
    if class~='DecalComponent' then
        function c:SetCollisionEnabled(v) self.collision=v end
        function c:GetCollisionEnabled() return self.collision end
        function c:SetGenerateOverlapEvents() end
        function c:SetCastShadow() end
        function c:SetCollisionResponseToAllChannels() end
    end
    if class=='BoxComponent' then function c:SetBoxExtent(e) self.extent=e end end
    if class=='StaticMeshComponent' then function c:SetStaticMesh() end end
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
StaticFindObject=function() return {Create=function() return {WidgetTree={}} end,
    GetComponentBounds=function(_,c,origin,extent) origin.X,origin.Y,origin.Z=c.at.X,c.at.Y,c.at.Z;extent.X,extent.Y,extent.Z=20,15,0 end} end
StaticConstructObject=function() return {Font={},SetFont=function() end,SetText=function() end,SetColorAndOpacity=function() end,
    SetShadowOffset=function() end,SetShadowColorAndOpacity=function() end,SetJustification=function() end,
    SetDesiredSizeOverride=function() end,SetBrushFromTexture=function() end} end
local chicken=actor()
chicken.parts={}
local skin=part('SkeletalMeshComponent',chicken);skin.at={X=100,Y=200,Z=30}
function skin:IsVisible() return true end
local hidden=part('SkeletalMeshComponent',chicken);hidden.at={X=0,Y=0,Z=0}
function hidden:IsVisible() return false end
chicken.parts={skin,hidden}
skin.physics=true   -- (a physics object, as the Carry valuables item: Anium 04.12, it fell through the world)
local base=chicken.K2_GetComponentsByClass
function chicken:K2_GetComponentsByClass(class)
    if class=='/Script/Engine.SkeletalMeshComponent' then return {skin,hidden} end
    if class=='/Script/Engine.StaticMeshComponent' then return {} end
    return base(self,class)
end
function chicken:SetReplicates() end
function chicken:K2_AttachToActor() end
function chicken:K2_DestroyActor() end
game.stub('/Script/Engine.Actor',chicken)
game.stub('/Script/Engine.SkeletalMeshComponent',skin);game.stub('/Script/Engine.SkeletalMeshComponent',hidden)
local kinds={task={look=function(a,info,L) L.spawn(function(init) init(chicken);return chicken end) end}}
local rows={}
local M={asset=function(p) return p end,values=function(t) return t end,
    kindOf=function(info) return kinds[info.kind] end,editing=function() return true end,markers=function() return rows end,
    onEditor=hooks,path=function() return '' end,marker=function() end}
dofile('candidate/runtime-source/Core/tests/lib/effects.lua')(R,C)
dofile('candidate/runtime-source/MapMarkers/look.lua')(R,C,M)
local block=actor()
rows={{actor=block,info={kind='task',colour={R=1,G=1,B=1}}}}
M.look(block,rows[1].info)
run()
assert(skin.physics==false,'a look stands still on its block: its physics stopped')
local boxes={}
for _,c in ipairs(block.parts) do if c.class=='BoxComponent' and not c.dead then boxes[#boxes+1]=c end end
assert(#boxes==1,'one box for the visible animated mesh, none for the hidden one: '..#boxes)
local box=boxes[1]
assert(box.collision==1,'the pointer meets the box')
assert(box.extent.X==20 and box.extent.Y==15 and box.extent.Z==1,'the box is the mesh\'s bounds, at least 1 cm thick')
M.next_view();M.next_view();run()
assert(M.view=='objects','objects only view')
for _,c in ipairs(block.parts) do if c.class=='BoxComponent' and not c.dead then assert(c.collision==1,'the box stays clickable in the objects-only view: it belongs to a real object') end end
print('PASS look: an animated mesh of a look object is clicked as its marker')
