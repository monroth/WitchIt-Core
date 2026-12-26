-- Core's allowed abilities: the host's lists are the game's own plus what mods asked; asking
-- nothing changes nothing; withdrawing gives the game's lists back; classes that load later count.
local game=dofile('review-tests/reflection/game.lua')
local SKILL='/Game/Blueprints/Skills/B_BaseSkill.B_BaseSkill_C'
local HOOK='/Game/Blueprints/Skills/Hunter/Hook/B_HookSkill.B_HookSkill_C'
local JUMP='/Game/Blueprints/Skills/Witch/JumpScare/B_JumpScareSkill.B_JumpScareSkill_C'
local PICKUP='/Game/Blueprints/Pickups/B_WitchPickup.B_WitchPickup_C'
-- (a class object; its defaults object is of what the class makes: a skill, or for a power-up a pickup)
local function object(path,super,makes) return game.stub('/Script/CoreUObject.Class',{path=path,GetAddress=function(self)return self.path end,GetFullName=function(self) return 'BlueprintGeneratedClass '..self.path end,GetCDO=function(self) self.cdo=self.cdo or game.stub(makes or SKILL,{}) return self.cdo end,GetSuperStruct=function() return super end}) end
local function array(items)
 local rows={}
 for i,v in ipairs(items) do rows[i]=v end
 function rows:ForEach(fn) for i=1,#self do local v=self[i];fn(i,{get=function()return v end}) end end
 function rows:Empty() for i=#self,1,-1 do self[i]=nil end end
 return rows
end
-- (the classes' chain: Nitro's parent has no InitializeRules of its own, the Hook skill above it has)
local base,jump=object(SKILL),object(JUMP)
local hookskill=object(HOOK,base)
local mid=object('/Game/B_Middle.B_Middle_C',hookskill)
local hook,chicken,train,nitro=object('Hook'),object('Chicken'),object('Train'),object('Nitro',mid)
local shield,taxi=object('Shield',jump),object('Taxi',nil,PICKUP)
local dirty={}
local function ufunction() return game.stub('/Script/CoreUObject.Function',{}) end
local objects={Nitro=nitro,Shield=shield,Taxi=taxi,[HOOK..':InitializeRules']=ufunction(),[JUMP..':InitializeRules']=ufunction(),
 ['/Script/Engine.Default__NetPushModelHelpers']=game.stub('/Script/Engine.NetPushModelHelpers',{MarkPropertyDirtyFromRepIndex=function(_,o,rep,name) dirty[#dirty+1]=name..'@'..rep end})}
StaticFindObject=function(p) return objects[p] end
FName=function(s) return s end
-- The game's tables of rules: type -> parameters (an object with its class's properties).
local function map(rows)
 local m={rows=rows}
 function m:ForEach(fn) for k,v in pairs(self.rows) do fn({get=function()return k end},{get=function()return v end}) end end
 function m:Add(k,v) self.rows[k]=v end
 return m
end
local function params(fields)
 local names={} for k in pairs(fields) do names[#names+1]=k end
 fields.GetClass=function() return {ForEachProperty=function(_,fn) for _,n in ipairs(names) do fn({GetFName=function() return {ToString=function() return n end} end}) end end} end
 return fields
end
-- (a property the game will not let be copied so - a delegate's, say - is told by name, review 11-22)
StaticConstructObject=function() return {} end
local skills=game.stub('/Game/Blueprints/Skills/B_SkillParametersSubsystem.B_SkillParametersSubsystem_C',{Skills=map{[2]=params{IsListed=true,Cooldown=5,OnChanged='delegate'},[11]=params{IsListed=true,ActivationManaCost=40,Cooldown=8}}})
local powerups=game.stub('/Game/Blueprints/Match/GameRules/PowerupRules/B_PowerupParametersSubsystem.B_PowerupParametersSubsystem_C',{PowerupParameters=map{[6]=params{IsEnabled=true,Amount=50}}})
local GSC,GMC='/Game/Blueprints/Core/B_GameState.B_GameState_C','/Game/Blueprints/Core/B_GameMode.B_GameMode_C'
objects[GSC],objects[GMC]=object(GSC),object(GMC)
local gs={AllowedHunterSkills=array{hook,chicken},AllowedWitchSkills=array{},UnlistedSkills=array{},updated=0,GetAddress=function()return 'gs1' end,IsA=function(_,c) return c==objects[GSC] end}
function gs:SkillsUpdated() self.updated=self.updated+1 end
function gs:FlushNetDormancy() self.woken=true end
function gs:ForceNetUpdate() self.sent=true end
game.stub(GSC,gs)
local gm=game.stub(GMC,{AllowedHunterPickups=array{},AllowedWitchPickups=array{},IsA=function(_,c) return c==objects[GMC] end})
local session={role='host',gs=gs,gm=gm}
local loaded={Hook=hook,Chicken=chicken,Train=train}
local waiting,events={},{}
FText=function(s) return 'text:'..s end
FindFirstOf=function(name) return ({B_SkillParametersSubsystem_C=skills,B_PowerupParametersSubsystem_C=powerups})[name] end
local posts,pres={},{}
local R={owner=function() return 'ExampleMod' end,valid=function(v)return v end,log=function()end,on=function(e,fn)events[e]=fn end,post=function(p,fn) posts[p]=posts[p] or {};table.insert(posts[p],fn) end,
 pre=function(p,fn) pres[p]=pres[p] or {};table.insert(pres[p],fn) end,picture=function(p) return 'picture:'..p end,
 asset=function(p)return loaded[p] end,on_asset=function(p,fn)waiting[p]=fn end}
local V=dofile('candidate/runtime-source/WitchItRuntime/Scripts/values.lua');R.values,R.text=V.values,V.text
local states={}
local off={}
local sent,watched={},{}
local C={state=function(owner,what,text) states[what]=text end,session=function()return session end,session_of=function(owner) return off[owner] and {mode='vanilla'} or session end,on_session=function() end,net={publish=function(topic,value) sent[#sent+1]={topic=topic,value=value} end,watch=function(topic,fn) watched[topic]=fn end},guest=function(s) return s.role=='client' end,mods={host_mode=function() end}}
dofile('candidate/runtime-source/Core/game.lua')(R,C)   -- (the subsystem paths)
C.subsystem=function(name) return ({skills=skills,powerups=powerups})[name] end
local A=dofile('candidate/runtime-source/Core/abilities.lua')(R,C)
local function names() local t={} for i,v in ipairs(gs.AllowedHunterSkills) do t[i]=v.path end return table.concat(t,',') end

A.apply();assert(names()=='Hook,Chicken' and gs.updated==0,'Nothing asked: nothing changes')
A.allow('fap',{AllowedHunterSkills={'Hook','Train'}})
assert(names()=='Hook,Chicken,Train' and gs.updated==1,'The game\'s own plus the asked, each once')
local early={}
A.on_register(function(spec,kind) early[#early+1]=spec.class..':'..kind end)
A.register({class='Nitro',team='hunter',name='Nitro Hook'})
local late={}
A.on_register(function(spec,kind) late[#late+1]=spec.class..':'..kind end)
assert(early[1]=='Nitro:'..A.type_of('Nitro') and late[1]==early[1],'Every listener hears of each ability once, registered before or after')
assert(waiting.Nitro,'A class not loaded yet is waited for')
loaded.Nitro=nitro;waiting.Nitro(nitro)
assert(names()=='Hook,Chicken,Train,Nitro' and nitro.cdo.SkillName=='text:Nitro Hook','A registered ability: allowed and named once loaded')
A.allow('fap',nil)
assert(names()=='Hook,Chicken,Nitro','Withdrawn: the game\'s lists and the registered ability')
session={role='client',gs=gs};gs.updated=0;A.apply();assert(gs.updated==1 and names()=='Hook,Chicken,Nitro','A guest\'s own game sets its lists too (the game does not send them; user 11-21)')
-- A guest still on its menu's game state while it joins (no lists there; live 11-22 Core stopped working): nothing yet.
local menu=game.stub('/Script/Engine.GameStateBase',{updated=0,IsA=function() return false end})   -- (no SkillsUpdated: calling it fails)
off.ExampleMod=true;session={role='host',gs=gs,gm=gm};A.apply();assert(not names():find('Nitro'),'A mod left out of this match (Match mods) offers none of its abilities (live VM2 24.11)');off.ExampleMod=nil;A.apply()
session={role='client',gs=menu};A.apply()
session={role='host',gs=gs,gm=gm,mode='B_ObjectiveGameMode_C',is_vanilla_session=true};gs.updated=0;A.apply();assert(gs.updated==0,'A vanilla session keeps the game\'s own lists: no player without mods gets a mod\'s class')

-- Types: handed out in the order abilities register, each its own (live 11-22 Sensor and Rewind once came to one
-- type), past the game's own 0-16. A
-- type is no ability's identity (kept rules name it by class path), so nothing else asks: an unregistered path has none.
local NT=A.type_of('Nitro')
assert(NT==17,'The first skill registered: the first free type')
local SENSOR,REWIND='/Game/ExampleMod/B_SensorSkill.B_SensorSkill_C','/Game/ExampleMod/B_RewindSkill.B_RewindSkill_C'
assert(not pcall(A.type_of,SENSOR),'An ability not registered has no type')
A.register({class=SENSOR,team='hunter'});A.register({class=REWIND,team='witch'})
assert(A.type_of(SENSOR)==18 and A.type_of(REWIND)==19 and A.type_of(SENSOR)==18,'Each its own, in order, the same when asked again')
assert(not pcall(A.register,{class=SENSOR,team='hunter'}),'Registered once')
assert(table.concat(A.own({team='hunter'}),',')=='islisted,cooldown' and table.concat(A.own({team='witch'}),',')=='islisted,cooldown,activationmanacost',
 'The rows its own type drives: listed, cooldown, a witch\'s mana cost (the rest its class reads from the parent\'s row)')
assert(skills.Skills.rows[NT].SkillClass==nitro and skills.Skills.rows[NT].IsListed==true and skills.Skills.rows[NT].Cooldown==5,'A registered skill has its own row, from its base')
local function initialize(path,skill) for _,fn in ipairs(posts[path..':InitializeRules']) do fn(skill) end end
skills.Skills.rows[2].IsListed=false
local nskill=game.stub(HOOK,{SkillIsListed=false,IsA=function(_,c) return c==nitro end})
initialize(HOOK,nskill)
assert(nskill.SkillIsListed==true,'The host unlists the Hook: the Nitro Hook stays listed (its own row; the inherited rules code is the nearest up its chain)')
local hskill=game.stub(HOOK,{SkillIsListed=false,IsA=function() return false end})
initialize(HOOK,hskill)
assert(hskill.SkillIsListed==false,'The Hook itself keeps the game\'s own')
A.register({class='Shield',team='witch',name='Mana Shield',base=11})
loaded.Shield=shield;waiting.Shield(shield)
skills.Skills.rows[A.type_of('Shield')].ActivationManaCost=25
local sskill=game.stub(JUMP,{SkillIsListed=false,ActivationManaCost=99,IsA=function(_,c) return c==shield end})
initialize(JUMP,sskill)
assert(sskill.SkillIsListed==true and sskill.ActivationManaCost==25 and dirty[#dirty]=='ActivationManaCost@2','A witch skill: listed and its mana cost from its own row, sent as the game sends it')
assert(#dirty==1,'A hunter skill has no mana cost to set')

-- A power-up: its own type in the power-up table (from the Heal's), its name, the witches' pick-up list; enabled or not.
session={role='host',gs=gs,gm=gm}
local heard=#late
A.register({class='Taxi',team='witch',kind='powerup',name='Thunder Taxi',description='Lightning.',icon='taxi.png'})
assert(#late==heard,'A power-up is not a skill: the skill listeners do not hear of it')
loaded.Taxi=taxi;waiting.Taxi(taxi)
local TT=A.type_of('Taxi')
assert(TT>=10 and TT<=15,'A power-up type within what the game sends whole (E_PowerupRuleType: 4 bits, the game\'s own 0-9)')
local row=powerups.PowerupParameters.rows[TT]
assert(row and row.IsEnabled==true and row.IsHunterPowerup==false and row.Name=='text:Thunder Taxi' and row.Tooltip=='text:Lightning.' and row.Amount==50 and row.Icon=='picture:taxi.png','Its own power-up row, from the Heal\'s')
assert(taxi.cdo.PowerupRuleType==TT and taxi.cdo.RelevantToTeam==0 and taxi.cdo.Name=='text:Thunder Taxi' and taxi.cdo.SkillName==nil,'Its class says its type, its team and its name')
assert(gm.AllowedWitchPickups[#gm.AllowedWitchPickups]==taxi and not names():find('Taxi'),'Allowed among the witches\' power-ups, not the skills')
A.enable('Taxi',false)
assert(row.IsEnabled==false,'Turned off: it no longer drops')
powerups.PowerupParameters.rows={[6]=powerups.PowerupParameters.rows[6]}
for _,fn in ipairs(posts[C.subsystem_paths.powerups..':InitializeDefaultPowerups']) do fn() end
assert(powerups.PowerupParameters.rows[TT].IsEnabled==false,'The game makes its table again (a rules change): the row is back, still off')
assert(not pcall(A.enable,'Nitro',true),'Only a power-up is enabled so')
-- Room: as many mods' skills as the type (a byte) has free numbers, told plainly at the one too many.
for i=1,234 do A.register({class='/Game/Many/Skill'..i,team='hunter'}) end
assert(A.type_of('/Game/Many/Skill234')==254,'The last free type')
local ok,why=pcall(A.register,{class='/Game/Many/Skill235',team='hunter'})
assert(not ok and tostring(why):find('no free skill type left'),'One too many: told which, at its registration')

-- The mods' skill rules between players (live 11-22: the game sends a rule's type cut to 5 bits, and every guest of a host
-- with rules for these abilities crashed): they leave the game's list on the host before it is sent and go by Core.
local ONREP='/Game/Blueprints/Core/B_GameState.B_GameState_C:OnRep_SkillRules'
local TYPE,PARAMS='SkillType_2_5808B66B468AC4EC8E4F7096273ED505','SkillParameters_6_41DDEB6C424E37EF4C61239795AF12B0'
local function name(s) return {ToString=function() return s end} end
local function rule(kind,...) local p={} for i,n in ipairs({...}) do p[i]={Name=name(n)} end return {[TYPE]=kind,[PARAMS]=array(p)} end
local RULES='/Game/Blueprints/Match/GameRules/B_GameRules.B_GameRules_C'
objects[RULES]=object(RULES)
objects['/Script/Engine.Default__GameplayStatics']=game.stub('/Script/Engine.GameplayStatics',{SpawnObject=function(_,class,outer)
 assert(class==objects[RULES] and outer==gs)
 return game.stub(RULES,{SkillRules=array{},AddSkillRule=function(self,r) self.SkillRules[#self.SkillRules+1]=r end})
end})
local authority=true
function gs:HasAuthority() return authority end
local function applied() for _,fn in ipairs(posts[ONREP]) do fn(gs) end end
session={role='host',gs=gs,gm=gm}
gs.SkillRules=array{rule(2,'Damage')}
applied()
assert(#gs.SkillRules==1 and #sent==0,'Only the game\'s own rules: its list stays as it is, nothing is sent')
local mine=skills.Skills.rows[NT]
mine.Cooldown,mine.IsListed=3,false
gs.SkillRules=array{rule(2,'Damage'),rule(NT,'Cooldown','IsListed','Gone'),rule(200,'Cooldown'),rule(13,'Spread')}
applied()
assert(#gs.SkillRules==2 and gs.SkillRules[1][TYPE]==2 and gs.SkillRules[2][TYPE]==13,'Every type the game does not have leaves its list (also one of no ability here)')
assert(#sent==1 and sent[1].topic=='core.skill_rules' and sent[1].value.Nitro.Cooldown==3 and sent[1].value.Nitro.IsListed==false and sent[1].value.Nitro.Gone==nil,
 'They go by Core, by class path, as they are in force')
assert(A.rules().Nitro.Cooldown==3,'Asked of Core on the host')
gs.SkillRules=array{};applied()
assert(#sent==2 and next(sent[2].value)==nil and next(A.rules())==nil,'Reset: the guests are told')
applied();assert(#sent==2,'Nothing of ours before and now: nothing is sent')
-- On a guest: its rows start from the host's, and its game applies its rules again.
authority=false
session={role='client',gs=gs}
local again=0
function gs:OnRep_SkillRules()
 again=again+1
 skills.Skills.rows={[2]=skills.Skills.rows[2],[11]=skills.Skills.rows[11]}
 for _,fn in ipairs(posts[C.subsystem_paths.skills..':InitializeDefaultSkills']) do fn() end
 applied()
end
watched['core.skill_rules']({Nitro={Cooldown=9,IsListed=false}})
assert(again==1 and skills.Skills.rows[NT].Cooldown==9 and skills.Skills.rows[NT].IsListed==false,'A guest\'s row is the host\'s')
assert(#sent==2,'A guest sends nothing')
events.world_end()
gs:OnRep_SkillRules()
assert(skills.Skills.rows[NT].Cooldown==5,'After the session: the defaults again')
session={role='host',gs=gs,gm=gm}
watched['core.skill_rules']({Nitro={Cooldown=9}})
assert(again==2,'The host hears its own: they are in force there already')

-- Whether a skill can activate: every mod's gate; any "no" wins, no "yes" of a mod exists to undo it (review A9).
local CAN='/Game/Blueprints/Skills/'
local function ask(path,skill) local r for _,fn in ipairs(posts[CAN..path..':CanActivate']) do local v=fn(skill); if v~=nil then r=v end end return r end
local skill1=game.stub(SKILL,{})
assert(ask('Hunter/B_BaseHunterSkill.B_BaseHunterSkill_C',skill1)==nil,'No gate: the game\'s own answer')
A.gate(function() end)
A.gate(function(s) if s.silenced then return false end end)
assert(ask('Hunter/B_BaseHunterSkill.B_BaseHunterSkill_C',skill1)==nil,'No gate says no: the game\'s own answer')
skill1.silenced=true
for _,path in ipairs({'B_BaseSkill.B_BaseSkill_C','Witch/B_BaseWitchSkill.B_BaseWitchSkill_C','Hunter/B_BaseHunterSkill.B_BaseHunterSkill_C',
  'Hunter/PowerBall/B_PowerBallSkill.B_PowerBallSkill_C','Hunter/Melee/B_MeleeSkill.B_MeleeSkill_C','Hunter/Potato/B_PotatoSkill.B_PotatoSkill_C'}) do
 assert(ask(path,skill1)==false,'One gate says no: no, wherever the game asks: '..path)
end
-- In garlic: the game's own answer without its garlic term - her garlic count is 0 for that question only.
local WCAN=CAN..'Witch/B_BaseWitchSkill.B_BaseWitchSkill_C:CanActivate'
assert(not pcall(A.in_garlic,'Nitro',function() end),'Only a registered witch skill')
local allowed=true
A.in_garlic(REWIND,function() return allowed end)
objects[REWIND]=object(REWIND)
local her=game.stub('/Game/Blueprints/Player/Pawns/B_PropPawnPhysics.B_PropPawnPhysics_C',{DispelDebuff=2})
local rewind=game.stub('/Game/Blueprints/Skills/Witch/B_BaseWitchSkill.B_BaseWitchSkill_C',{GetOwner=function() return her end,IsA=function(_,c) return c==objects[REWIND] end})
local other=game.stub('/Game/Blueprints/Skills/Witch/B_BaseWitchSkill.B_BaseWitchSkill_C',{GetOwner=function() return her end,IsA=function() return false end})
local function gameAsks(s)   -- (the game's CanActivate reads her count between the hooks)
 for _,fn in ipairs(pres[WCAN]) do fn(s) end
 local seen=her.DispelDebuff
 for _,fn in ipairs(posts[WCAN]) do fn(s) end
 return seen
end
skill1.silenced=false
assert(gameAsks(rewind)==0 and her.DispelDebuff==2,'Rewind with its rule on: the game asked without garlic; her count back right after')
assert(gameAsks(other)==2,'Another skill: in garlic as always')
allowed=false
assert(gameAsks(rewind)==2,'Its rule off: in garlic as always')
-- A skill object a mod shows in a HUD slot (the dead witch's decoys, MR++): ready by the mod's word, a gate's no still
-- wins - one answer, Core's (review 11-22: the mod answered CanActivate itself, after Core or before it by hook order).
local icon=game.stub('/Game/Blueprints/Skills/Witch/B_BaseWitchSkill.B_BaseWitchSkill_C',{GetAddress=function() return 'icon' end})
local cooled=false
A.shown(icon,function() return cooled end)
assert(ask('B_BaseSkill.B_BaseSkill_C',icon)==false and ask('Witch/B_BaseWitchSkill.B_BaseWitchSkill_C',icon)==false,'Cooling: grey')
cooled=true
assert(ask('B_BaseSkill.B_BaseSkill_C',icon)==true and ask('Witch/B_BaseWitchSkill.B_BaseWitchSkill_C',icon)==true,'Cooled: ready, wherever the game asks')
icon.silenced=true
assert(ask('Witch/B_BaseWitchSkill.B_BaseWitchSkill_C',icon)==false,'A gate\'s no still wins')
icon.silenced=false
A.shown(icon,nil)
assert(ask('B_BaseSkill.B_BaseSkill_C',icon)==nil,'Forgotten: the game\'s own answer')
-- The window to choose a skill (TODO 406): the game's two rows as the game has them; more rows scroll in a higher window,
-- its Back button keeping its place under them.
local LIST='/Game/UserInterface/Skills/WB_SkillListPopup.WB_SkillListPopup_C'
local BAR={NormalThumbImage={ResourceObject='purple'}}
FindAllOf=function(name) assert(name=='ScrollBox');return {game.stub('/Script/UMG.ScrollBox',{WidgetBarStyle={NormalThumbImage={}}}),game.stub('/Script/UMG.ScrollBox',{WidgetBarStyle=BAR})} end
local function opened(count)
 local function sized(class,size) return game.stub(class,{SetSize=function(self,v) self.size=v end,size=size}) end
 local window=sized('/Script/UMG.CanvasPanelSlot',{X=750,Y=600});function window:GetSize() return self.size end
 local overlay=game.stub('/Script/UMG.Overlay',{Slot=window})
 local border=game.stub('/Script/UMG.Border',{GetParent=function() return overlay end})
 local list=game.stub('/Script/UMG.ScrollBox',{Slot=sized('/Script/UMG.VerticalBoxSlot'),SetScrollWhenFocusChanges=function(self,v) self.follows=v end})
 local buttons=game.stub('/Script/UMG.HorizontalBox',{Slot=sized('/Script/UMG.VerticalBoxSlot')})
 local children={game.stub('/Script/UMG.TextBlock',{}),list,buttons}
 local column=game.stub('/Script/UMG.VerticalBox',{GetParent=function() return border end,GetChildrenCount=function() return #children end,GetChildAt=function(_,i) return children[i+1] end})
 function list:GetParent() return column end
 local popup=game.stub(LIST,{SkillListWrap=game.stub('/Script/UMG.WrapBox',{GetChildrenCount=function() return count end,GetParent=function() return list end})})
 for _,fn in ipairs(posts[LIST..':RefreshSkillList']) do fn(popup) end
 return window.size,list,buttons
end
local size,list,buttons=opened(8)
assert(size.Y==600 and not list.Slot.size and not buttons.Slot.size and not list.WidgetBarStyle,'Two rows: the game\'s own window')
size,list,buttons=opened(9)
assert(size.X==750 and size.Y==704,'Three rows: the window is as high as they need')
assert(list.Slot.size.SizeRule==1 and buttons.Slot.size.SizeRule==0,'The list has what the window leaves it, the Back button its own height')
size,list=opened(13)
assert(size.Y==740 and list.follows==2 and list.WidgetBarStyle==BAR,'Four rows: three and the top of the fourth, the rest scrolls, by the game\'s own bar and a gamepad\'s focus')
print('PASS Core abilities: mods\' rules kept out of the game\'s list, game lists kept, asks added once, late classes, registered names, withdraw, own rows of skills and power-ups, own listing and mana cost, enabled power-ups')
