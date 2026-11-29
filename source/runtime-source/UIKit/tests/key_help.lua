-- The key help lists the shortcuts that work where the player is: the runtime's place ids, the one list its
-- dispatcher and the Key Bindings' conflicts read (review R3, TODO 322). The place comes from Core's session: its
-- mode is Core's one answer (review 11-22, A6: on a vanilla Fill a Pot server it showed Fill a Pot+'s keys).
local function stand_in()
    return setmetatable({},{__index=function(_,key) if type(key)=='string' then return stand_in() end end,
        __call=function() return stand_in() end})
end
StaticConstructObject=function() return stand_in() end
FName=function(v) return v end
FText=function(v) return v end
FindAllOf=function() return {} end
local states,posts,input={},{},nil
local owner='UIKit'
local R={log=function() end,valid=function(v) return v end,on=function() end,next_frame=function(fn) fn() end,
    call=function(fn,...) return fn(...) end,settings=function(_,d) return d end,save_settings=function() end,
    asset = function() return stand_in() end, native={on_input=function(fn) input=fn end,key_down=function() return false end}}
R.owner=function() return owner end
R.mod_name=function(id) return ({FillAPotPlus='Fill a Pot+',ImposturousCustomMaps='Imposturous'})[id] or id end
function R.post(path,fn) posts[path]=fn end
dofile('candidate/runtime-source/WitchItRuntime/Scripts/keys.lua')(R,function() return {} end,function() end)
local game=dofile('review-tests/reflection/game.lua')
local session={role='client',mode='vanilla',is_creative=false,is_vanilla_session=true,
    pc=game.stub('/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C',{})}
local C={PIXEL_FONT='font',session=function() return session end,on_session=function() end}
function C.state(_,what,text) if what=='Key help' then states[#states+1]=text end end
C.modes=dofile('candidate/runtime-source/Core/modes.lua')(R,C)
owner='FillAPotPlus';C.modes.register('monroth.fap',{selected=function() return false end,plays=function() return true end})
owner='ImposturousCustomMaps';C.modes.register('anium.imp',{selected=function() return false end,plays=function() return true end})
owner='UIKit'
local I={object=function() return stand_in() end,native=function() return stand_in() end,cooked=function() return stand_in() end,KEY_ICON='icon'}
-- (every text of it goes on the mods' layer under the game's menus, U.overlay: the z asked of it)
local layers,listed={},{}
local U={text=function(_,o) listed[#listed+1]=o.text;return stand_in() end,overlay=function(_,z) layers[#layers+1]=z;return stand_in(),stand_in() end}
dofile('candidate/runtime-source/UIKit/labels.lua')(R,C,U,I)
-- The mods' shortcuts, each with its places.
local function key(id,chord,label,places) R.key(id,chord,function() end,{label=label,places=places,game=chord=='F5'}) end
key('a.respawn','R','Respawn',{'monroth.fap'})
key('b.test','T','Test panel',{'anium.imp'})
key('c.pause','F8','Pause timer',{'host'})
key('d.select1','1','Selection 1',{'creative'})
key('e.f5','F5','F5 play test',{'creative','playtest'})
key('f.pose','K','Prop to map',{'playtest'})
local function f6() input(117,0) end
local function shown() listed={};f6();f6();return table.concat(listed,',') end   -- (off and on again: its list now)
f6()
-- A vanilla server: none of a mode's keys, only what works in any match (the key help itself).
assert(shown()=='Key help' and states[#states]=='shown for match','a vanilla server shows no mode\'s shortcuts')
-- A mode of a mod: its keys.
session.mode,session.is_vanilla_session='monroth.fap',false
assert(shown()=='Respawn,Key help','the session\'s mode names its shortcuts')
-- R3 finding 2b: Pause ('A match you host') shows in the key help of a match the player hosts, a guest's not.
session.role='host'
assert(shown()=='Respawn,Pause timer,Key help','the host: the mode\'s keys and the host\'s')
session.mode='anium.imp'
assert(shown()=='Test panel,Pause timer,Key help' and states[#states]=='shown for match, host, anium.imp')
-- TODO 295: its key is no key of the game's (5 was Creative's Selection 5 and a match's sound key), and the
-- main menu switches it off: on over one map, it does not come back over the next by itself.
assert(R.hotkey('ui.help_line').default=='F6','Key help is F6')
posts['/Game/UserInterface/WB_MainMenu.WB_MainMenu_C:Construct']()
assert(states[#states]=='hidden - switched off','the main menu switches it off')
-- (in the main menu its key does nothing: it works in Creative, a Playtest and a match)
session.role,session.mode='offline','none';f6();assert(states[#states]=='hidden - switched off','its key is not the menu\'s')
session.role,session.mode='host','anium.imp';f6();assert(states[#states]=='shown for match, host, anium.imp','its key shows it again')
assert(layers[#layers]==20000,'the key help: on top of the mods\' layer')
-- TODO 319: a Playtest is its own place - the keys that work in it, not the editor's whole list.
session.is_creative,session.is_playtest=true,false
assert(shown()=='Selection 1,F5 play test,Key help','the editor: its keys')
session.is_playtest=true
assert(shown()=='F5 play test,Prop to map,Key help','a Playtest: its keys only, not the editor\'s')
session.is_creative,session.is_playtest=false,false
U.label({},{anchor={x=0,y=1},pos={X=0,Y=0},z=990});assert(layers[#layers]==990,'a label: on the layer at its z')
U.label({},{anchor={x=0,y=1},pos={X=0,Y=0}});assert(layers[#layers]==120,'by default 120')
print('PASS key help: the shortcuts of the places the player is at, from the runtime\'s one list')
