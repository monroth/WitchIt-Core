-- One undo for every editor: an action is one step (nested actions too); another editor's part is
-- asked once per key and step and put back last-in first; a world end forgets the steps.
local game=dofile('review-tests/reflection/game.lua')
local ends
local hooks,frames={},{}
local pres={}
local R={log=function() end,pre=function(p,f) pres[p]=f end,on=function(e,f) if e=='world_end' then local before=ends;ends=function() if before then before() end;f() end end end,
    post=function(p,f) hooks[p]=f end,next_frame=function(f) frames[#frames+1]=f end}
-- (the runtime's own: a callback's failure is told, not thrown; a valid object or nil)
R.finally=R.finally or function(fn,after,...) local r=table.pack(xpcall(fn,debug.traceback,...)) after() if not r[1] then error(r[2],0) end return table.unpack(r,2,r.n) end   -- (the runtime's)
R.call=R.call or function(fn,...) local ok,v=pcall(fn,...) if ok then return v end;print('[Error] '..tostring(v)) end
R.native=R.native or {}
R.asset=function(p) return StaticFindObject(p) end
R.native.on_input=R.native.on_input or function() end
R.native.key_down=R.native.key_down or function() return false end
R.assets=function() end
R.packages={UIKit = {close_colour = function() end, over_colour = function() return false end}}   -- (UIKit's colour window: WorldKit closes it with another selection)
R.valid=R.valid or function(v) if v~=nil and (type(v)~='table' or v.IsValid==nil or v:IsValid()) then return v end end
local pc=game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C',{IsLocalController=function() return true end,IsValid=function() return true end})
local session={is_creative=true,pc=pc}
local C={session=function() return session end}
StaticFindObject=function() return nil end
C.CREATIVE_PC='/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C'
C.CREATIVE_GS='/Game/Blueprints/Gamemodes/CreativeMode/B_CreativeGameState.B_CreativeGameState_C'
local K=dofile('candidate/runtime-source/WorldKit/package.lua')(R,C)
local reverted={}
local value='a'
local function change(to,key)
    K.undo.add(key or 'value',function() local before=value;return function() value=before;reverted[#reverted+1]=before end end)
    value=to
end
-- What shows the next undo hears every change of the steps at once (user 11-20: the label lagged a step).
local told={};K.undo.on_change(function() told[#told+1]=K.undo.top() or 'none' end)
K.undo.begin('rename');change('b');K.undo.begin('inner');change('c');K.undo.finish();K.undo.finish()
assert(K.undo.count()==1 and K.undo.top()=='rename','nested actions are one step')
assert(#told==1 and told[1]=='rename','told once, when the step is added')
change('d')
assert(K.undo.count()==2,'a change outside an action is a step of its own')
K.undo.begin('nothing');K.undo.finish()
assert(K.undo.count()==2,'an action that changed nothing is no step')
assert(K.undo.last({})=='change' and value=='c')
local label,left=K.undo.last({})
assert(label=='rename' and left==0 and value=='a' and #reverted==2,'one revert per key and step: the state before the step')
assert(K.undo.last({})==nil,'nothing more to undo')
assert(told[#told]=='none','told when the last step is undone: nothing left')
K.undo.begin('two');change('x','one');change('y','other');K.undo.finish()
value='z';K.undo.last({})
assert(reverted[#reverted]=='a','parts are put back last-in first')
change('q');ends();assert(K.undo.count()==0,'a new level forgets the steps')
-- The selection: the game's select functions tell a change once a frame, for the local player only.
local told=0
K.on_selection(function(p) assert(p==pc);told=told+1 end)
local cp='/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C:'
hooks[cp..'SelectActor'](pc);hooks[cp..'DeselectSingleActor'](pc)
hooks[cp..'SelectMultiple'](game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C',{IsLocalController=function() return false end}))
assert(#frames==1,'one telling per frame');frames[1]();assert(told==1)
-- Selecting many: each new object is marked once and the game's SelectMultiple runs once (it
-- marks every selected object again, so one call per object would cost the square).
local tally={marks=0,selected={}}
local function actor(n) return game.stub('/Script/Engine.Actor',{n=n,GetAddress=function() return n end,IsValid=function() return true end,IsA=function() return false end}) end
local function arr(t) return setmetatable({GetArrayNum=function() return #t end},{__index=function(_,i) return t[i] end}) end
local gpc={}
function gpc:SelectActor(a) tally.marks=tally.marks+1;a.marked=true end
function gpc:SelectMultiple(a) self.list[#self.list+1]=a;for _,x in ipairs(self.list) do self:SelectActor(x) end end
function gpc:DeselectMultipleActors() self.list={} end
gpc.list={}
setmetatable(gpc,{__index=function(t,k) if k=='SelectedActors' then return arr(rawget(t,'list')) end end,
    __newindex=function(t,k,v) if k=='SelectedActors' then rawset(t,'list',v) else rawset(t,k,v) end end})
game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C',gpc)
local many={};for i=1,300 do many[i]=actor(i) end
K.selectMany(gpc,many,false)
local all=true;for _,a in ipairs(many) do all=all and a.marked==true end
assert(all and #gpc.list==300,'every object is selected')
-- (each through the game's SelectMultiple, as a Shift+click: the game moves only what it set up - live VM2 11-21;
-- the old one-call shortcut kept marks linear but left a moved group behind)
assert(#gpc.list==300 and gpc.list[300]==many[300],'each object went through SelectMultiple')
local more={actor(301),many[1]};K.selectMany(gpc,more,true)
assert(#gpc.list==301,'adding keeps the selection and skips the selected')
-- The player's own editing with the game is a step too (user 11-20: the undo named an old action of the tools).
local CTRL='/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C:'
R.values=R.values or function(t) return t end
local placed={}
local gp={PlacedActors=setmetatable({},{__index=function(_,i) return placed[i] end})}
function gp.PlacedActors:GetArrayNum() return #placed end
local function named(n) local a=actor(n);a.GetFullName=function() return 'BP_Barrel /Game/Level.Level:PersistentLevel.B_'..n end;return a end
local before=K.undo.count()
pres[CTRL..'PlaceActorServer'](gp);placed[#placed+1]=named(501);hooks[CTRL..'PlaceActorServer'](gp)
assert(K.undo.count()==before+1 and K.undo.top()=='place','the palette\'s place is a step: undo names it')
K.undo.begin('brush stroke');K.undo.finish()
-- (the game's copy tells its pairs - original, copy - and is then asked to select the copies, TODO 314)
local pair={ForEach=function(_,fn) fn({get=function() return placed[1] end},{get=function() return named(502) end}) end}
function gp:ConfirmDuplicateMultipleServer() end
game.stub('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C',gp)
pres[CTRL..'DuplicateMultipleServer'](gp);hooks[C.CREATIVE_GS..':NotifyDuplicatedActors'](nil,pair);hooks[CTRL..'DuplicateMultipleServer'](gp,{placed[1]},false)
assert(K.undo.top()=='copy','the game\'s copy after a tool\'s step: the copy is the last')
print('PASS WorldKit undo and selection')
-- The game's own drag is a "move" step only when the press was the game's: a press an editor claimed (the mods'
-- gizmo resizing a blocker) is that editor's step alone (live VM2 22.11: the resize was undone as "move").
do
    local FIRE=C.CREATIVE_PC..':InpActEvt_Fire_K2Node_InputActionEvent_'
    local STOP=C.CREATIVE_PC..':StopModifyingAndDraggingActor'
    local box={z=0}
    K.selection=function() return {box} end
    K.fullName=function() return 'Box' end
    K.getLoc=function(a) return {X=0,Y=0,Z=a.z} end
    K.getRot=function() return {Pitch=0,Yaw=0,Roll=0} end
    K.getScale=function() return {X=1,Y=1,Z=1} end
    R.native.key_down=function() return true end
    R.codes=R.codes or {LEFT_MOUSE=1}
    local claimed=false
    K.claimWorld(function() return claimed end)
    ends()
    claimed=true;pres[FIRE..'7'](pc)
    K.undo.begin('size');K.undo.add('size',function() return function() end end);box.z=50;K.undo.finish()
    R.native.key_down=function() return false end;pres[FIRE..'8'](pc);hooks[STOP](pc)
    assert(K.undo.count()==1 and K.undo.top()=='size','a claimed press records no move of the game: '..tostring(K.undo.top()))
    claimed=false;R.native.key_down=function() return true end
    os.execute('sleep 0.06')
    pres[FIRE..'7'](pc);box.z=80
    R.native.key_down=function() return false end;pres[FIRE..'8'](pc);hooks[STOP](pc)
    assert(K.undo.count()==2 and K.undo.top()=='move','the game\'s own drag is a move step')
end
-- The game's Transform panel (TODO 404: a typed size stayed when the step before it was undone): a number typed, a
-- reset, the lock button - each a step of what it moved; a number left as it was, or a tool's own change, is none.
do
    local TAB='/Game/Blueprints/Gamemodes/CreativeMode/PlacementAndEditUI/Tabs/WB_WorldSettingsTab.WB_WorldSettingsTab_C'
    local PANEL=TAB..':ExecuteUbergraph_WB_WorldSettingsTab'
    local tab=game.stub(TAB,{OwningCreativePlayerController=pc})
    local box={name='Box',at=0,size=1};local other={name='Other',at=5,size=1}
    local put
    K.selection=function() return {box,other} end
    K.fullName=function(a) return a.name end
    K.resolve=function(p) return p=='Box' and box or p=='Other' and other or nil end
    K.getLoc=function(a) return {X=a.at,Y=0,Z=0} end
    K.getScale=function(a) return {X=a.size,Y=a.size,Z=a.size} end
    K.moveMany=function(_,list) put=list end
    ends()
    pres[PANEL](tab);box.size=5;hooks[PANEL](tab)
    assert(K.undo.count()==1 and K.undo.top()=='transform','a typed size is a step: '..tostring(K.undo.top()))
    pres[PANEL](tab);box.at,other.at=100,105;hooks[PANEL](tab)
    pres[PANEL](tab);box.at=100.004;hooks[PANEL](tab)   -- (the box left: the number it shows, rounded)
    assert(K.undo.count()==2,'a number left as it was is no step')
    K.undo.begin('tool');pres[PANEL](tab);box.at=300;hooks[PANEL](tab);K.undo.finish()
    assert(K.undo.count()==2,'within a tool\'s action: the tool\'s own')
    K.undo.last(pc)
    assert(#put==2 and put[1][1]==box and put[1][2].X==0 and put[2][2].X==5,'the place: both of the selection go back')
    K.undo.last(pc)
    assert(#put==1 and put[1][1]==box and put[1][4].X==1,'the size: what it was before')
end
print('PASS a claimed press is no game move step; the Transform panel is a step')
-- The Transform panel's numbers follow what an undo or a tool did to the selected objects (live VM2 26.12: they stayed,
-- and a box left gives the object the number it shows); objects you did not select are none of it.
do
    local K=dofile('candidate/runtime-source/WorldKit/package.lua')(R,C)
    local function thing(n) local a=actor(n);a.GetFullName=function() return 'Actor '..n end;a.K2_SetActorTransform=function(_,T) a.T=T end;return a end
    local mine,other=thing(1),thing(2)
    local shown,sent=0,0
    K.selection=function() return {mine} end
    K.getLoc=function() return {X=0,Y=0,Z=0} end;K.getRot=function() return {Pitch=0,Yaw=0,Roll=0} end;K.getScale=function() return {X=1,Y=1,Z=1} end
    K.limitScale=function(_,s) return s end
    local pc={UpdateActorTransformServer=function() end,UpdateSelectedActorsTransforms=function() sent=sent+1 end,
        EditUI={IsValid=function() return true end,WorldSettingsTab={UpdateTransformTextFields=function() assert(mine.T and sent==1,'after the move');shown=shown+1 end}}}
    K.moveMany(pc,{{other,{X=5,Y=0,Z=0}}});assert(shown==0,'not selected: the panel shows another one')
    assert(K.moveMany(pc,{{mine,{X=5,Y=0,Z=0}}})==1 and shown==1,'selected: the numbers are asked again')
end
print('PASS the Transform panel shows a moved selection as it is')
-- An object that is another one now is found by its old names (24.12): undo placed a deleted one again under a new
-- name - an earlier step of the undo (its place, its move) and what an editor keeps by name follow it.
do
    local K=dofile('candidate/runtime-source/WorldKit/package.lua')(R,C)
    local level={}
    local find=StaticFindObject
    StaticFindObject=function(p) return level[p] end
    level.C='third'
    assert(K.resolve('A')==nil)
    K.became('A','B');K.became('B','C')
    assert(K.resolve('A')=='third' and K.resolve('B')=='third','by the first name and by the second')
    level.B='new B';K.became('C','B')   -- (a name used again: the object that has it now)
    assert(K.resolve('B')=='new B' and K.resolve('A')=='new B' and K.resolve('C')=='new B','a name used again leads to the last one, never round')
    ends();assert(K.resolve('A')==nil,'another level: forgotten')
    StaticFindObject=find
end
print('PASS an object is found by the names it had')
