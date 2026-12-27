local J=dofile('candidate/runtime-source/WitchItRuntime/Scripts/json.lua')
local game=dofile('review-tests/reflection/game.lua')
local CONTROLLER='/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C'
local PLAYERSTATE='/Game/Blueprints/Player/B_PlayerState.B_PlayerState_C'
local GAMESTATE='/Game/Blueprints/Core/B_GameState.B_GameState_C'
local WORLD='/Script/Engine.World'
local NETCONNECTION='/Script/Engine.NetConnection'
local make=dofile('candidate/runtime-source/Core/net.lua')
local function level(world) return world and world:GetFullName():match('([^%.:]+)$') or nil end   -- (as Core's C.level)
-- (as Core's C: its level and C.owns over a test's session)
local function core(session) return {level=level,session=session,owns=function(s) return (s or session()).role~='client' end} end
local function runtime()
 local r={json=J,base64=dofile('candidate/runtime-source/WitchItRuntime/Scripts/base64.lua'),lz=dofile('candidate/runtime-source/WitchItRuntime/Scripts/lz.lua'),hooks={},events={}}
 function r.post(path,fn) r.hooks[path]=fn end
 function r.on(event,fn) local was=r.events[event];r.events[event]=was and function(...) was(...);fn(...) end or fn end
 function r.log() end
 r.timers={}
 function r.after(ms,fn) local t={ms=ms,fn=fn};r.timers[#r.timers+1]=t;return function() t.cancelled=true end end
 return r
end
local hr,cr=runtime(),runtime()
local hostpc={PlayerState=game.stub(PLAYERSTATE,{PlayerId=7}),NetConnection=game.stub(NETCONNECTION,{CurrentNetSpeed=100000})}
local clientpc={}
function hostpc:GetAddress() return 7 end
function hostpc:HasAuthority() return true end
function hostpc:IsLocalPlayerController() return false end
function clientpc:GetAddress() return 8 end
function clientpc:HasAuthority() return false end
function clientpc:IsLocalPlayerController() return true end
local hc=core(function() return {role='host'} end)
local cc=core(function() return {role='client',pc=clientpc,is_vanilla_session=false} end)
local hn,ht=make(hr,hc)
local cn=make(cr,cc)
local prefix='/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C:'
function hostpc:ClientSetRevisionNumber(text) cr.hooks[prefix..'ClientSetRevisionNumber'](clientpc,text) end
function clientpc:ExecuteConsoleCommandFromClient(text) hr.hooks[prefix..'ExecuteConsoleCommandFromClient'](hostpc,text) end
game.stub(CONTROLLER,hostpc);game.stub(CONTROLLER,clientpc)
hn.publish('map',{name='first'})
hn.publish('map',{name='latest',payload=string.rep('x',5000)})
ht.add(hostpc);ht.replay(hostpc)
local seen
cn.watch('map',function(value) seen=value end)
assert(seen.name=='latest' and #seen.payload==5000,'Late join must see the latest complete value')
local sender
hn.on_request('vote',function(ps,value) sender=ps;assert(value.choice==2) end)
cn.request('vote',{choice=2});assert(sender==hostpc.PlayerState,'Sender comes from the native controller')
hn.watch('map',function(value) if value.name=='old' then hn.publish('map',{name='new'}) end end)
hn.publish('map',{name='old'});assert(seen.name=='new','Reentrant publication must not resend an older value')
ht.remove(hostpc);hn.publish('map',{name='gone'});assert(seen.name=='new')
cr.events.world_end()
local called=false;cn.watch('map',function() called=true end);assert(not called,'Travel clears cached world data')
hr.hooks[prefix..'ExecuteConsoleCommandFromClient'](hostpc,'WIR4:1:1:1:vote:AA==')
assert(J.decode(J.encode({1,2,3}))[3]==3)

-- Long messages are paced; short ones pass them; a newer value replaces one in flight.
local delivered=0
local deliver=hostpc.ClientSetRevisionNumber
function hostpc:ClientSetRevisionNumber(text) delivered=delivered+1;deliver(self,text) end
local function flush() while #hr.timers>0 do local t=table.remove(hr.timers,1);if not t.cancelled then t.fn() end end end
ht.add(hostpc)
local big
cn.watch('big',function(value) big=value end)
hn.publish('big',{n=1,payload=string.rep('a',100000)})
assert(delivered==12 and #hr.timers==1 and hr.timers[1].ms==112,'A long message starts with one burst paced to the rate')
hn.publish('map',{name='small'})
assert(seen.name=='small' and big==nil,'A short message passes a long one in flight')
hn.publish('big',{n=2,payload=string.rep('b',100000)})
flush()
assert(big.n==2 and #big.payload==100000,'The newest long value arrives whole')
local count=delivered
hn.publish('big',{n=3,payload=string.rep('c',100000)});ht.remove(hostpc);flush()
assert(delivered==count+12 and big.n==2,'A departed peer receives nothing more')
-- A guest whose Core reads packed values gets a long one packed: far fewer chunks, the same value.
ht.add(hostpc,true);hr.timers={};delivered=0
hn.publish('big',{n=30,payload=string.rep('wall 17;',20000)});flush()
assert(big.n==30 and #big.payload==160000 and delivered<12,'a long value goes packed: '..delivered)
delivered=0;hn.publish('map',{name='short again'});assert(seen.name=='short again' and delivered==1)
ht.remove(hostpc);hr.timers={}

-- Acknowledgements: at most 96 chunks on their way unacknowledged; a silent peer gets nothing
-- more until it acknowledges.
ht.add(hostpc)
local forward=clientpc.ExecuteConsoleCommandFromClient
local acks=0
function clientpc:ExecuteConsoleCommandFromClient(text) if text:sub(1,6)=='WIR4A:' then acks=acks+1 end end
delivered=0;hr.timers={}
hn.publish('big',{n=4,payload=string.rep('d',300000)})
local function step() local t=table.remove(hr.timers,1);if not t.cancelled then t.fn() end;return t end
local last
while delivered<96 do last=step() end
assert(delivered==96 and acks==4,'Acknowledged every 24 chunks')
while #hr.timers>0 do step() end
assert(delivered==96,'A full window waits for acknowledgements, however long')
-- Acknowledging peers keep it going without waits.
clientpc.ExecuteConsoleCommandFromClient=forward
ht.remove(hostpc);ht.add(hostpc);hr.timers={};delivered=0
hn.publish('big',{n=5,payload=string.rep('e',300000)})
while #hr.timers>0 do step() end
assert(big.n==5,'With acknowledgements the long value arrives')

-- (user 11-16) A guest of a vanilla session asks the host only after the host has sent it something
-- (a vanilla host never gets mod data); then the rules can be offered there too.
local vanilla=true
local vc=core(function() return {role='client',pc=clientpc,is_vanilla_session=vanilla} end)
local vr=runtime();local vn=make(vr,vc)
local asked=0
local send=clientpc.ExecuteConsoleCommandFromClient
function clientpc:ExecuteConsoleCommandFromClient(text) asked=asked+1 end
vn.request('offer',{x=1});assert(asked==0,'not before the host spoke')
vr.hooks[prefix..'ClientSetRevisionNumber'](clientpc,'WIR4:1:1:1:hello:'..vr.base64.encode(J.encode({a=1})))
vn.request('offer',{x=1});assert(asked>0,'after the host spoke')
vr.events.world_end();asked=0;vn.request('offer',{x=1});assert(asked==0,'a new world: not before the host speaks again')
clientpc.ExecuteConsoleCommandFromClient=send
-- A mod of each player's own talks with the host's same mod on a vanilla server too, where the host plays with mods; the
-- synced mods stay silent there all the same.
do
    local plays=false
    vc.mods={modded_host=function() return plays end}
    local asker
    hr.valid=function(v) return v end
    hostpc.PlayerState.GetOwner=function() return hostpc end
    hn.on_request('own.hello',function(ps,value) asker=ps;hn.tell(ps,'own.answer',{n=value.n+1,long=string.rep('x',20000)}) end)
    local answer
    vn.on_event('own.answer',function(value) answer=value end)
    local deliver_down,deliver_up=hostpc.ClientSetRevisionNumber,clientpc.ExecuteConsoleCommandFromClient
    function hostpc:ClientSetRevisionNumber(text) vr.hooks[prefix..'ClientSetRevisionNumber'](clientpc,text) end
    local up=0
    function clientpc:ExecuteConsoleCommandFromClient(text) up=up+1;hr.hooks[prefix..'ExecuteConsoleCommandFromClient'](hostpc,text) end
    hc.session=function() return {role='host',gs={}} end;vc.session=function() return {role='client',pc=clientpc,is_vanilla_session=true,gs={}} end
    assert(vn.ask('own.hello',{n=1})==false and up==0,'a host without mods gets nothing')
    plays=true;hr.timers={}
    assert(vn.ask('own.hello',{n=1}) and asker==hostpc.PlayerState)
    while #hr.timers>0 do local t=table.remove(hr.timers,1);if not t.cancelled then t.fn() end end
    assert(answer and answer.n==2 and #answer.long==20000,'that guest alone is answered')
    up=0;vn.request('offer',{x=1});assert(up==0,'the synced mods stay silent')
    hostpc.ClientSetRevisionNumber,clientpc.ExecuteConsoleCommandFromClient=deliver_down,deliver_up
end
-- (live 11-20) A value the host sends for its level waits on a guest still in the travel level, and is handed
-- over on arriving there: the travel level's end no longer takes it away.
local function world(name) return game.stub(WORLD,{GetFullName=function() return 'World /Game/Maps/'..name..'.'..name end}) end
local hostWorld,guestWorld=world('Graveyard'),world('TravelMap')
local lr,gr=runtime(),runtime()
lr.valid=function(v) return v end;gr.valid=function(v) return v end
local hostpc2,guestpc2={},{}
function hostpc2:GetAddress() return 17 end
function hostpc2:HasAuthority() return true end
function hostpc2:IsLocalPlayerController() return false end
function guestpc2:GetAddress() return 18 end
function guestpc2:HasAuthority() return false end
function guestpc2:IsLocalPlayerController() return true end
local ln,lt=make(lr,core(function() return {role='host',world=hostWorld} end))
local guestGs=game.stub(GAMESTATE,{})
local gn,gt=make(gr,core(function() return {role='client',pc=guestpc2,world=guestWorld,gs=guestGs,is_vanilla_session=false} end))
function hostpc2:ClientSetRevisionNumber(text) gr.hooks[prefix..'ClientSetRevisionNumber'](guestpc2,text) end
game.stub(CONTROLLER,hostpc2);game.stub(CONTROLLER,guestpc2)
local mode
gn.watch('core.mode',function(value) mode=value end)
lt.add(hostpc2);ln.publish('core.mode','monroth.fap')
assert(mode==nil,'not handed over in the travel level')
gr.events.world_end();guestWorld=nil
assert(mode==nil)
-- (live VM1 11-22) at the host's level but before its game state replicated: still kept (the watchers read the
-- match's clock and players from it)
guestWorld=world('Graveyard');guestGs=nil;gt.flush()
assert(mode==nil,'not handed over before the game state is there')
guestGs=game.stub(GAMESTATE,{});gt.flush()
assert(mode=='monroth.fap','handed over at the host\'s level with its game state')
mode=nil;gt.flush();assert(mode==nil,'handed over once')
ln.publish('core.mode','creative');assert(mode=='creative','in the host\'s level at once')

-- (review 11-22, A11) A request made offline - Creative alone, its Playtest - is answered here: this machine runs the
-- match (C.owns). It went the guest's way and was dropped without a word.
local offr=runtime()
local offn=make(offr,core(function() return {role='offline',pc=game.stub(CONTROLLER,{PlayerState=game.stub(PLAYERSTATE,{PlayerId=1})}),is_vanilla_session=true} end))
local answered
offn.on_request('nitro.charge',function(ps,value) answered={ps=ps,value=value} end)
offn.request('nitro.charge',{n=1})
assert(answered and answered.value.n==1 and answered.ps.PlayerId==1,'an offline request is answered by this machine')

-- (review 11-22, B4) Events: something that happened once. It reaches the guests there now and the host itself, each
-- one whole and in order; it is never kept, never given to a guest who joins later and never replaced by a later one.
local er,gr2=runtime(),runtime()
local eworld=world('Graveyard')
local ehost,eguest={},{}
function ehost:GetAddress() return 27 end
function ehost:HasAuthority() return true end
function ehost:IsLocalPlayerController() return false end
ehost.NetConnection=game.stub(NETCONNECTION,{CurrentNetSpeed=100000})
function eguest:GetAddress() return 28 end
function eguest:HasAuthority() return false end
function eguest:IsLocalPlayerController() return true end
local guestWorld3=eworld
local en,et=make(er,core(function() return {role='host',world=eworld} end))
local egn,egt=make(gr2,core(function() return {role='client',pc=eguest,world=guestWorld3,gs=game.stub(GAMESTATE,{}),is_vanilla_session=false} end))
function ehost:ClientSetRevisionNumber(text) gr2.hooks[prefix..'ClientSetRevisionNumber'](eguest,text) end
function eguest:ExecuteConsoleCommandFromClient(text) er.hooks[prefix..'ExecuteConsoleCommandFromClient'](ehost,text) end
game.stub(CONTROLLER,ehost);game.stub(CONTROLLER,eguest)
local onHost,onGuest={},{}
en.on_event('example.blink',function(value) onHost[#onHost+1]=value end)
egn.on_event('example.blink',function(value) onGuest[#onGuest+1]=value end)
en.event('example.blink',{n=1})
assert(#onHost==1 and onHost[1].n==1,'the host hears its own event as it sends it')
assert(#onGuest==0,'no guest is there yet')
et.add(ehost);et.replay(ehost)
assert(#onGuest==0,'an event is never given to a guest who joins later')
en.event('example.blink',{n=2});en.event('example.blink',{n=3})
assert(#onGuest==2 and onGuest[1].n==2 and onGuest[2].n==3,'each event arrives, in order')
-- (one that is long is paced like any long message, and neither a later event of its topic nor a short one cuts it)
er.timers={}
en.event('example.blink',{n=4,payload=string.rep('p',20000)})
en.event('example.blink',{n=5})
local function drain2() while #er.timers>0 do local t=table.remove(er.timers,1);if not t.cancelled then t.fn() end end end
drain2()
assert(#onGuest==4 and onGuest[3].n==5 and onGuest[4].n==4 and #onGuest[4].payload==20000,'a long event arrives whole, a short one passes it')
er.timers={}
en.event('example.blink',{n=6,payload=string.rep('q',20000)});en.event('example.blink',{n=7,payload=string.rep('r',20000)})
drain2()
assert(#onGuest==6 and onGuest[5].n==6 and onGuest[6].n==7,'a later event of a topic never replaces one on its way')
-- (a state topic of the same name is another thing: events never touch the kept values)
local stateSeen
egn.watch('example.blink',function(value) stateSeen=value end)
assert(stateSeen==nil,'an event is not kept as a value')
-- (an event for a level this guest is not in is over: it is not kept for arriving there)
guestWorld3=world('TravelMap')
en.event('example.blink',{n=8})
assert(#onGuest==6,'an event of another level is not shown')
guestWorld3=eworld;egt.flush()
assert(#onGuest==6,'nor handed over on arriving there')
-- A guest's connection: the most the host's own settings allow, never less than it has.
for _,case in ipairs({{20000,100000,100000,100000},{20000,60000,100000,60000},{20000,100000,15000,20000},{150000,100000,100000,150000},{20000,200000,200000,100000}}) do
    local c=game.stub(NETCONNECTION,{CurrentNetSpeed=case[1],Driver=game.stub('/Script/Engine.NetDriver',{MaxClientRate=case[2],MaxInternetClientRate=case[3]})})
    en.fast(c);assert(c.CurrentNetSpeed==case[4])
end
print('PASS network: latest values, requests (offline answered here), pacing, acknowledged window, events')
