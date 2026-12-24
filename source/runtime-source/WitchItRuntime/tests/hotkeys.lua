local base='candidate/runtime-source/WitchItRuntime/Scripts/'
local settings={keys={['mrpp.rules']='F10',['fap.pause']='Ctrl+Hyphen',['bwp.undo']='Disabled'}}
local input,saves=nil,0
local R={json=dofile(base..'json.lua'),native={}}
function R.call(fn,...) return fn(...) end
function R.settings(_,defaults) for k,v in pairs(defaults) do if settings[k]==nil then settings[k]=v end end;return settings end   -- (as the runtime: defaults fill what a saved file lacks)
function R.save_settings()saves=saves+1 end
function R.native.on_input(fn)input=fn end
FName=function(s) return s end
-- The keyboard: which virtual keys are down (Ctrl: either side); a text field may have the keyboard.
local down={}
function R.native.key_down(code) return down[code]==true end
local game=dofile('review-tests/reflection/game.lua')
local player=game.stub('/Script/Engine.PlayerController',{IsInputKeyDown=function(_,key) return down[key.KeyName]==true end})
local field=game.stub('/Script/UMG.EditableTextBox',{focus=false,HasKeyboardFocus=function(self) return self.focus end})
FindAllOf=function(class) if class=='EditableTextBox' then return {field} end end
local changes=0
local function install()dofile(base..'keys.lua')(R,function()return player end,function(e) if e=='hotkeys' then changes=changes+1 end end)end
install()
-- Where the player is (UIKit tells it from Core's session): Creative here; the Imposturous mode is a mode of a mod.
local at={'creative'}
R.key_where(function() return at end,function(id) return ({['anium.imp']='Imposturous',['monroth.fap']='Fill a Pot+'})[id] end)
local called=0
dofile('candidate/runtime-source/Core/tests/lib/mods.lua')(R)
-- Each key is made by its mod: the list names the mod from its manifest.
R.test_owner='FillAPotPlus';R.key('fap.pause','F8',function()called=called+1 end,{label='Pause or resume the round timer',places={'creative'}})
R.test_owner='MatchRulesPlusPlus';R.key('mrpp.rules','F7',function()end,{label='Open Match Rules ++',places={'creative'}})
R.test_owner='EditorTweaks';R.key('bwp.undo','PageUp',function()error('disabled')end,{label='Hide tool: undo last hide',places={'creative'}})
input(189,2);assert(called==1,'A saved chord wins over the default')
input(33,0) -- PageUp is disabled
assert(settings.keys['mrpp.rules']=='F10' and settings.keys['bwp.undo']=='Disabled')
assert(R.set_hotkey('fap.pause','F11') and saves==1)
install();assert(settings.keys['fap.pause']=='F11' and saves==1,'Startup never rewrites saved hotkeys')
R.key_where(function() return at end,function(id) return ({['anium.imp']='Imposturous',['monroth.fap']='Fill a Pot+'})[id] end)
R.key('fap.pause','F8',function()called=called+1 end,{label='Pause or resume the round timer',places={'creative'}})
-- The spare slot: a second chord for the same action, saved apart.
assert(R.set_hotkey('fap.pause','Ctrl+F9',2) and settings.spare['fap.pause']=='Ctrl+F9' and changes>0,'a change is told')
input(120,2);assert(called==2,'the spare chord works too')
local rows={};for _,r in ipairs(R.hotkeys()) do rows[r.id]=r end
assert(rows['fap.pause'].current=='F11' and rows['fap.pause'].spare=='Ctrl+F9')
assert(R.set_hotkey('fap.pause','Disabled',2) and settings.spare['fap.pause']==nil)
-- The same chord where the two never meet (other places) is allowed.
local edited=0
R.key('cto.group','G',function() edited=edited+1 end,{label='Group',places={'creative'}})
R.key('imp.test','G',function() end,{label='Test panel',places={'anium.imp'}})
assert(R.set_hotkey('imp.test','G'),'another place may use the same key')
-- Places are ids, one list for the conflicts, the dispatcher and the key help (review R3, TODO 322): a shortcut of
-- Creative and Playtest meets each; Creative and Playtest alone never meet.
R.key('t.both','J',function() end,{label='Both',places={'creative','playtest'}})
R.key('t.editor','J',function() end,{label='Editor',places={'creative'}})
R.key('t.play','Shift+J',function() end,{label='Play',places={'playtest'}})
R.key('t.play2','Shift+J',function() end,{label='Play 2',places={'creative'}})
local c=R.hotkey_conflicts()
assert(c['t.both'] and c['t.editor'],'Creative and Playtest meets Creative')
assert(not c['t.play'] and not c['t.play2'],'Creative and Playtest alone never meet')
assert(R.set_hotkey('t.play2','K') and R.set_hotkey('t.play','K'))
assert(not R.hotkey_conflicts()['t.play'],'K in the editor and K in a Playtest: no conflict')
assert(R.set_hotkey('t.editor','Shift+K'))
assert(R.set_hotkey('t.both','K') and R.hotkey_conflicts()['t.play'] and R.hotkey_conflicts()['t.play2'],'K in both meets each')
for _,id in ipairs({'t.both','t.editor','t.play','t.play2'}) do assert(R.set_hotkey(id,'Disabled')) end
-- A match's refinements: the match you host and a mode meet every match and each other; two modes never meet.
R.key('t.match','Shift+Y',function() end,{label='Match',places={'match'}})
R.key('t.host','Shift+Y',function() end,{label='Host',places={'host'}})
R.key('t.imp','Shift+Y',function() end,{label='Imp',places={'anium.imp'}})
R.key('t.fap','Shift+Y',function() end,{label='Fap',places={'monroth.fap'}})
c=R.hotkey_conflicts()
assert(c['t.match'] and c['t.host'] and c['t.imp'] and c['t.fap'],'a match meets its host and its modes')
assert(R.set_hotkey('t.match','Disabled') and R.set_hotkey('t.host','Disabled'))
assert(not R.hotkey_conflicts()['t.imp'] and not R.hotkey_conflicts()['t.fap'],'two modes are never at once')
for _,id in ipairs({'t.imp','t.fap'}) do assert(R.set_hotkey(id,'Disabled')) end
-- What the Key Bindings list says: the places' names; an unknown place or none is refused at once (a typo was a
-- place of its own).
assert(R.hotkey('t.both').context=='Creative, Playtest' and R.hotkey('t.host').context=='A match you host' and R.hotkey('t.imp').context=='Imposturous')
assert(not pcall(R.key,'t.typo','F9',function() end,{label='Typo',places={'playtests'}}),'an unknown place is refused')
assert(not pcall(R.key,'t.none','F9',function() end,{label='None'}),'a shortcut names its places')
-- The dispatcher runs a shortcut only where it works (R3 finding 2a: Pause physics on G ran in Creative beside
-- Group and said it works in a playtest).
local grouped,paused=0,0
R.key('t.group','N',function() grouped=grouped+1 end,{label='Group',places={'creative'}})
R.key('t.physics','N',function() paused=paused+1 end,{label='Pause physics',places={'playtest'}})
input(78,0);assert(grouped==1 and paused==0,'in Creative: the editor\'s key only')
at={'playtest'};input(78,0);assert(grouped==1 and paused==1,'in a Playtest: the Playtest\'s')
-- (Anium 12-09: "k nor h works with shift in playtest" - Shift is the game's there, held while playing)
input(78,1);assert(paused==2,'in a Playtest a key with Shift held and no Shift chord of it: the key alone')
at={'creative'};input(78,1);assert(grouped==1,'in Creative Shift+key stays its own chord');at={'playtest'}
assert(R.key_here('t.physics') and not R.key_here('t.group'))
at={'match','host','anium.imp'};input(78,0);assert(grouped==1 and paused==2,'in a match: neither')
assert(R.key_here('imp.test') and R.key_here('t.host') and not R.key_here('t.fap'),'a host of an Imposturous match: its keys and the host\'s')
at={'creative'}
-- A letter does nothing while a text field has the keyboard, and acts otherwise, in a menu too.
field.focus=true;input(71,0);assert(edited==0,'a letter typed into a text field does nothing')
field.focus=false;input(71,0);assert(edited==1,'a letter with no text field typing does the action')
down[71]=true;assert(R.key_held('cto.group'));down[71]=nil;assert(not R.key_held('cto.group'))
-- Held in a text field it types too: nothing is held (Anium 20.12: "m" showed Measure); the field is looked for once a press.
field.focus=true;down[71]=true;assert(not R.key_held('cto.group'),'a letter being typed is not held')
field.focus=false;assert(not R.key_held('cto.group'),'the same press goes on typing')
down[71]=nil;assert(not R.key_held('cto.group'));down[71]=true;assert(R.key_held('cto.group'),'the next press holds');down[71]=nil
-- A key press as a chord: what the Key Bindings list writes, and what the shortcuts read back.
assert(R.chord(71,2)=='Ctrl+G' and R.chord(57,0)=='9' and R.chord(33,1)=='Shift+PageUp' and R.chord(189,0)=='Hyphen')
assert(R.chord(250,0)==nil,'a nameless key is no chord')
-- The mouse's side buttons are keys too (button 4 and 5).
local thumb=0;R.key('cto.thumb','ThumbMouseButton',function() thumb=thumb+1 end,{label='Thumb',places={'creative'}})
input(5,0);assert(thumb==1 and R.chord(6,0)=='ThumbMouseButton2' and R.chord_keys('ThumbMouseButton')[1]=='ThumbMouseButton','mouse button 4 works as a key')
-- A modifier alone is a chord of its own: either side's key, whatever the mask says.
assert(R.chord(162,2)=='Ctrl' and R.chord(165,4)=='Alt')
assert(R.set_hotkey('imp.test','Alt'));local tested=0
R.key('imp.ctrl','Ctrl',function() tested=tested+1 end,{label='Ctrl test',places={'creative'}})
input(163,2);input(17,2);assert(tested==2,'Ctrl alone (either side) does its action')
local keys=R.chord_keys('Ctrl+Alt+G');assert(keys[1]=='LeftControl' and keys[2]=='LeftAlt' and keys[3]=='G','pictures: modifiers, then the key')
assert(R.chord_keys('Alt')[1]=='LeftAlt' and #R.chord_keys('Alt')==1 and R.chord_keys('Disabled')==nil)
down[17]=true;assert(R.key_held('imp.ctrl'),'either side counts as held');down[17]=nil
for _,code in ipairs({71,57,33,189,113,32}) do assert(R.set_hotkey('cto.group',R.chord(code,2)),'every chord reads back') end
-- Two shortcuts on one key (a frame key and its add key, both Shift): held together, a conflict shown.
R.key('cto.frame','Shift',function() end,{label='Frame',places={'creative'}});R.key('cto.add','Shift',function() end,{label='Add',places={'creative'}})
assert(R.hotkey_conflicts()['cto.frame'][1] and R.hotkey_conflicts()['cto.add'][1])
assert(R.set_hotkey('cto.add','V') and not R.hotkey_conflicts()['cto.add'],'no conflict once apart')
assert(R.set_hotkey('cto.add','Shift'),'a shared key is allowed')
down[16]=true;assert(R.key_held('cto.frame') and R.key_held('cto.add'));down[16]=nil
-- The game's own key made rebindable shares its default with any shortcut; moved, it conflicts as any.
R.set_hotkey('cto.add','V')
R.key('editor.group','Shift',function() end,{label='Editor: group',game=true,places={'creative'}})
assert(not R.hotkey_conflicts()['cto.frame'] and not R.hotkey_conflicts()['editor.group'],'the game\'s key on its default is shared')
assert(R.set_hotkey('editor.group','V') and R.hotkey_conflicts()['editor.group'] and R.hotkey_conflicts()['cto.add'],'moved onto a shortcut: a conflict')
-- Only the player's changes are saved: a new default reaches whoever kept the old one; a key the player chose
-- stays theirs.
local function current(id) return R.hotkey(id).current end
R.key('t.keep','F6',function() end,{label='Kept',places={'creative'}})
assert(settings.keys['t.keep']==nil,'a default is not written')
assert(R.set_hotkey('t.keep','K') and settings.keys['t.keep']=='K','a change is saved')
R.key('t.keep','F9',function() end,{label='Kept',places={'creative'}})
assert(current('t.keep')=='K','the default changed since: the player\'s own key stays')
assert(R.set_hotkey('t.keep','F9') and settings.keys['t.keep']==nil,'back on the default: nothing saved')
assert(settings.against==nil and settings.hotkeys==nil,'no other record')
-- A saved key equal to today's default is no change either.
settings.keys['t.same']='G';R.key('t.same','G',function() end,{label='Same',places={'creative'}})
assert(settings.keys['t.same']==nil and current('t.same')=='G')
-- Settings written before 23.11 (one-time, on load): a key with the default it was chosen against, or not one of
-- the four old defaults moved off the game's Selection keys (TODO 295), is the player's; the old fields go.
settings={hotkeys={['ui.help_line']='5',['anium.tools_panel']='9',['anium.explorer']='K',['mapmarkers.labels']='0',['t.mine']='J'},
    against={['mapmarkers.labels']='L'}}
saves=0;install()
assert(settings.hotkeys==nil and settings.against==nil and saves==1,'the old fields go, written once')
assert(settings.keys['anium.explorer']=='K' and settings.keys['t.mine']=='J' and settings.keys['mapmarkers.labels']=='0','the player\'s keys move')
assert(settings.keys['ui.help_line']==nil and settings.keys['anium.tools_panel']==nil,'the old defaults do not')
install();assert(saves==1,'and only once')
print('PASS saved hotkeys win over defaults; places for dispatch, help and conflicts; saving rules')
