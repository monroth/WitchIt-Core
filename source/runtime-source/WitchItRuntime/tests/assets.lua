-- The native primitives behind assets and idle moments, and the runtime's one asset mechanism (review R3 #3, #10).
local scripts='candidate/runtime-source/WitchItRuntime/Scripts/'
do
    local calls={}
    function WitchItNativePrimitives() return function(op,...) calls[#calls+1]={op,...};return 12 end end
    local N=dofile(scripts..'native.lua')({})
    assert(N.load_asset==nil and N.on_asset==nil,'the native part has no asset getter of its own: R.asset / R.on_asset are the one way')
    local fn=function() end
    N.await_asset('/Game/A',fn)();N.on_key('/Game/W.W_C:OnPreviewKeyDown',fn)()
    assert(calls[1][1]=='await_asset' and calls[1][2]=='/Game/A' and calls[1][3]==fn and calls[2][1]=='cancel' and calls[2][2]==12)
    assert(calls[3][1]=='key_event' and calls[3][3]==fn and calls[4][1]=='cancel')
    -- An idle moment is delivered once by the native part (it lets go of the wait before calling): the wrapper hands
    -- fn over as it is - no flag, no cancel after the call.
    N.on_idle(fn)()
    assert(calls[5][1]=='await_idle' and calls[5][2]==fn and calls[6][1]=='cancel' and calls[6][2]==12)
end
print('PASS native asset and idle primitives: plain subscriptions')

-- The runtime as the game loads it: its world lifetime holds asset asks while a level loads.
local asks,answers,objects,hooks,logs={},{},{},{},{}
local function object(t) t=t or {};t.IsValid=function() return true end;t.GetAddress=function() return t end;return t end
function StaticFindObject(path) return objects[path] or {IsValid=function() return false end} end
objects['/Script/Engine.Default__KismetSystemLibrary']=object({GetProjectSavedDirectory=function() return '/tmp/wir-assets-test' end})
objects['/Script/Engine.Default__GameplayStatics']=object()
objects['/Script/UMG.Image']=object()
function WitchItNativePrimitives() return function(op,...)
    if op=='await_asset' then local path,fn=...;asks[#asks+1]=path;answers[path]=fn end
    if op=='cancel' then error('an asset ask is never cancelled at the native part: one ask per asset') end
    return 1
end end
function WitchItNativeProducerAttach() return true end
function NotifyOnNewObject() end
function RegisterHook() end
function ExecuteInGameThreadAfterFrames() return 1 end
ExecuteInGameThreadWithDelay=ExecuteInGameThreadAfterFrames
function CancelDelayedAction() end
function FindAllOf() return {} end
for _,event in ipairs({'LoadMapPre','LoadMapPost','InitGameStatePost','BeginPlayPre','BeginPlayPost','EndPlayPre'}) do
    _G['Register'..event..'Hook']=function(fn) hooks[event]=fn end
end
local R=dofile(scripts..'runtime.lua')()
R.log=function(_,fmt,...) logs[#logs+1]=fmt:format(...) end

-- Said once, asked once (two mods may say the same asset); nil until it is in, then the asset - never a new ask.
local mesh,texture=object(),object()
R.assets({'/Game/Mesh','/Game/Texture'});R.assets({'/Game/Mesh'})
assert(#asks==2 and asks[1]=='/Game/Mesh' and asks[2]=='/Game/Texture','each asset asked for once: '..table.concat(asks,','))
assert(R.asset('/Game/Mesh')==nil,'not in memory yet: nil, no wait')
answers['/Game/Mesh'](mesh)
assert(R.asset('/Game/Mesh')==mesh and #asks==2)
-- The game's own objects (always in memory) need no ask.
assert(R.asset('/Script/UMG.Image')==objects['/Script/UMG.Image'] and #asks==2)
-- One no mod said: asked for at its first use (told once), there on a later call.
local before=#logs
assert(R.asset('/Game/Late')==nil and #asks==3 and asks[3]=='/Game/Late' and #logs==before+1,'a late ask is told')
assert(R.asset('/Game/Late')==nil and #asks==3 and #logs==before+1,'and told once')
answers['/Game/Late'](object())
assert(R.asset('/Game/Late'))
-- on_asset: waiting ones get the asset when it comes, later ones at once; none in the game: nil and why; a cancel.
local got={}
local cancel=R.on_asset('/Game/Texture',function(a) got.cancelled=a end)
R.on_asset('/Game/Texture',function(a) got.first=a end)
cancel()
answers['/Game/Texture'](texture)
assert(got.first==texture and got.cancelled==nil)
R.on_asset('/Game/Texture',function(a) got.later=a end)
assert(got.later==texture and #asks==3)
R.on_asset('/Game/Missing',function(a,why) got.missing,got.why=a,why end)
answers['/Game/Missing'](nil,'no such asset')
assert(got.missing==nil and got.why=='no such asset' and R.asset('/Game/Missing')==nil and #asks==4,'a missing asset: nil, asked once')

-- While the game loads a level nothing is asked of it (a load asked for then stopped the game, live VM2 22.11):
-- the asks go when the level is in.
hooks.LoadMapPre()
R.assets({'/Game/DuringLoad'});R.asset('/Game/AlsoDuringLoad');R.on_asset('/Game/ThirdDuringLoad',function() end)
assert(#asks==4,'no ask during a level load')
assert(R.asset('/Game/DuringLoad')==nil)
hooks.LoadMapPost(nil,nil)
assert(#asks==7 and asks[5]=='/Game/DuringLoad' and asks[6]=='/Game/AlsoDuringLoad' and asks[7]=='/Game/ThirdDuringLoad','sent once the level is in')
R.assets({'/Game/After'})
assert(#asks==8,'and at once again after it')
assert(R.native.load_asset==nil and R.native.on_asset==nil,'one way to an asset: no second name')
print('PASS assets: said once, asked once, resident or nil, nothing asked while a level loads')
