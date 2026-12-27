-- RulesKit's rules: declared once, values checked, the host's edits in force from the next match (live
-- ones at once), sent to guests, a guest's own rules apart, sections for files and codes.
local game=dofile('review-tests/reflection/game.lua')
local events,watched,published,memory={},{},{},{}
local session={role='host',gm=game.stub('/Game/Blueprints/Core/B_GameMode.B_GameMode_C',{IsLiveRuleEditingAllowed=false})}
local R={log=function() end,on=function(e,fn) events[e]=fn end,save_settings=function() end,valid=function(v) return v end}
local C={owns=function(s) return (s or session).role~='client' end,guest=function(s) return (s or session).role=='client' end,session=function() return session end,
 mods={config={},host_mode=function() return session.role=='client' and 'test' or nil end},
 memory={on=function() return true end,register=function(id,o) memory[id]=o end},
 net={publish=function(t,v) published[t]=v end,watch=function(t,fn) watched[t]=fn end},
 on_session=function(fn) events.session=fn end}
C.state=C.state or function() end
local B={};dofile('candidate/runtime-source/RulesKit/rulebook.lua')(R,C,B)
B.declare('Mod',{
 {key='on',label='On',kind='bool',initial=false},
 {key='n',label='N',kind='number',min=0,max=10,step=1,integer=true,initial=3},
 {key='fast',label='Fast',kind='number',min=0,max=5,step=.5,initial=1,live=true},
 {key='lives',label='Lives',kind='number',min=1,max=10,step=1,integer=true,initial=4,infinite=true},
 {key='order',label='Order',kind='text',initial='a,b',valid=function(v) return v=='a,b' or v=='b,a' end},
 {key='team',label='Team',kind='bool',initial=false,setup=true}})
assert(memory.Mod,'Kept per mode in Core\'s memory')
assert(not pcall(B.declare,'Mod',{}),'Declared once')
assert(not pcall(B.set,'Mod','n',11) and not pcall(B.set,'Mod','n',2.5) and not pcall(B.set,'Mod','order','c'),'Values checked')
B.set('Mod','n',7);assert(B.shown('Mod','n')==7 and B.get('Mod','n')==3,'An edit waits for the next match')
B.set('Mod','fast',2);assert(B.get('Mod','fast')==2,'A live rule applies at once')
B.set('Mod','lives','infinite');assert(B.shown('Mod','lives')=='infinite')
events.match_start();assert(B.get('Mod','n')==7,'The match starts with the edits')
assert(published['ruleskit.rules'].Mod.n==7,'Guests get the rules in force')
session.gm.IsLiveRuleEditingAllowed=true;B.set('Mod','n',5);assert(B.get('Mod','n')==5,'Live rule editing: at once')
local section=B.sections().Mod;assert(section.n==5 and section.on==nil,'A section holds the changed values')
B.load_sections({Mod={n=2,bogus=1,on='x'}});assert(B.shown('Mod','n')==2 and B.shown('Mod','on')==false,'Loading keeps acceptable values only')
B.load_sections({});assert(B.shown('Mod','n')==3,'Nothing loaded: defaults')
-- A setup rule (a Custom Match row, user 11-21) is not passed around, keeps its value, and no reset touches it.
B.set('Mod','team',true);assert(B.sections().Mod.team==nil,'A setup rule stays out of sections')
B.load_sections({Mod={n=6,team=false}},'test');assert(B.shown('Mod','team')==true and B.shown('Mod','n')==6,'Loading keeps the setup rule')
B.load_sections({},'test');assert(B.shown('Mod','team')==true,'... also loading the defaults')
B.reset();assert(B.shown('Mod','team')==true and B.shown('Mod','n')==3,'Reset all leaves the setup rule')
B.set('Mod','team',false)
-- A guest: the host's rules, or their own in "My rules".
session={role='client'}
watched['ruleskit.rules']({Mod={n=9,on=true},Other={x=1}})
assert(B.get('Mod','n')==9 and B.shown('Mod','n')==9 and not B.editable(),'A guest sees and plays the host\'s rules')
assert(not pcall(B.set,'Mod','n',1),'A guest changes nothing of the match')
assert(B.base('Mod','n')==3,'The match\'s rules are compared with the defaults')
B.mine(true);assert(B.editable() and B.shown('Mod','n')==9 and B.base('Mod','n')==9,'Their own rules start as the host\'s and are compared with them')
B.set('Mod','n',4);assert(B.shown('Mod','n')==4 and B.get('Mod','n')==9 and B.sections().Mod.n==4,'Their own rules stay theirs')
assert(B.sections().Mod.on==true,'... and hold the host\'s for the rest: an offer of one change takes back no other')
B.set('Mod','on',false);assert(B.shown('Mod','on')==false and B.sections().Mod.on==nil,'A rule taken back to its default differs from the host\'s')
B.reset('skill:5');assert(B.shown('Mod','n')==4 and B.shown('Mod','on')==false,'A page\'s reset leaves other pages\' rules')
watched['ruleskit.rules']({Mod={n=9,on=true,fast=3}});assert(B.shown('Mod','fast')==3 and B.shown('Mod','n')==4,'What the guest left alone follows the host')
B.reset();assert(B.shown('Mod','n')==9 and B.shown('Mod','on')==true and B.get('Mod','n')==9,'Reset all: their own rules are the host\'s again, the match\'s untouched')
B.load_sections({Mod={n=2}},'test');assert(B.shown('Mod','n')==2 and B.shown('Mod','on')==false and B.shown('Mod','fast')==1,'A code read into their own rules is the whole of them')
B.reset()
B.mine(false);B.reset();assert(B.get('Mod','n')==9,'A guest\'s reset in the match\'s view changes nothing')
print('PASS RulesKit rules: declare, check, next match and live, guests, own rules, sections, resets')
