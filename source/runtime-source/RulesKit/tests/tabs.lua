-- RulesKit's tabs in the game's Game Rules: built once per screen (also through a cached screen's new
-- wrapper), opened from a menu or a match and back, focus on the tab opened, arrows past seven tabs.
local game=dofile('review-tests/reflection/game.lua')
local T=dofile('candidate/runtime-source/UIKit/tests/lib/menus.lua')()
local R,U,I,post,pre,child,states,session,manager,screen,rules=T.R,T.U,T.I,T.post,T.pre,T.child,T.states,T.session,T.manager,T.screen,T.rules
local changed
local K={editable=function() return true end,on_change=function(fn) changed=fn end}
dofile('candidate/runtime-source/RulesKit/tabs.lua')(R,{},U,I,K)
local built=0
local first=K.tab(function(parent) built=built+1; child(parent) end,{label='first'})
K.tab(function(parent) built=built+1; child(parent) end,{label='second'})
local insideChange=false
function manager:ChangeMenu(target)
    assert(not insideChange,'Menu construction must not reenter a ChangeMenu hook')
    insideChange=true
    if pre[I.path('B_MenuUIManager','ChangeMenu',I.managers)](self,target) then
        insideChange=false;return
    end
    -- Construct occurs before CurrentMenuState and the cache become usable.
    post[rules..':Construct'](screen)
    self.CurrentMenuState=target
    self.MenuStateWidgets={ForEach=function(_,fn) fn({get=function() return 30 end},{get=function() return screen end}) end}
    post[I.path('B_MenuUIManager','ChangeMenu',I.managers)](self)
    insideChange=false
end
-- (the manager and the in-game manager, now with the functions this test gives them)
game.stub('/Game/Blueprints/UserInterface/B_MenuUIManager.B_MenuUIManager_C',manager)
K.open(screen,first)
assert(built==0 and manager.CurrentMenuState==9,'Opening rules waits for the next frame')
T.drain()
assert(built==2 and #screen.Buttons==3 and #screen.RuleTabs==3)
assert(screen.RulesSwitcher.active==states[1].rule_tabs[first].page)
assert(states[1].rule_tabs[first].rows.children[1].focused,'The explicit rules destination owns focus after the native menu transition completes')
post[rules..':Construct'](game.stub({rules,'/Script/UMG.PanelWidget'},setmetatable({id=1},{__index=screen})))
assert(built==2,'cached Construct through a new wrapper must not duplicate tabs')
-- The game makes its tab lists anew from its own tabs each time the screen is shown (PreConstruct; live VM2 23.11
-- a mod tab chosen once stayed lit beside every tab chosen after): ours join them again, in order, once.
I.array(screen.Buttons,{screen.Buttons[1]});I.array(screen.RuleTabs,{screen.RuleTabs[1]})
post[rules..':Construct'](screen)
assert(#screen.Buttons==3 and #screen.RuleTabs==3 and built==2,'shown again: the mod tabs are in the lists again, not built again')
assert(screen.Buttons[2]==states[1].rule_tabs[first].button and screen.RuleTabs[2]==states[1].rule_tabs[first].page,'in their order, each button with its page')
post[rules..':Construct'](screen);assert(#screen.Buttons==3,'and only once')
local focused
post[rules..':GetInitialFocusWidget'](screen,{set=function(_,widget) focused=widget end})
assert(focused==states[1].rule_tabs[first].rows.children[1])
local closed=0
function session.gi.IngameUIManager:CloseSubordinateMenu() closed=closed+1 end
game.stub('/Game/Blueprints/UserInterface/B_IngameUIManager.B_IngameUIManager_C',session.gi.IngameUIManager)
manager:ChangeMenu(99) -- Guest native Back chooses Custom Match, not the originating lobby.
assert(manager.CurrentMenuState==30 and closed==0,'Consume the native request before constructing the wrong destination')
T.drain()
assert(manager.CurrentMenuState==9 and closed==1,'The next frame returns to the origin and closes the owned subordinate menu')
assert(T.pending()==1,'Input restores after the completed close')
T.drain()
K.open(screen,first);T.drain()
manager:ChangeMenu(9) -- Creative Back already names the original menu, but still needs close/input restoration.
assert(manager.CurrentMenuState==9 and closed==1,'Native Back must complete directly without a Lua-issued second transition')
assert(T.pending()==1,'Same-destination Back restores input after native cleanup, without queuing another ChangeMenu')
T.drain()
for _,cleanup in ipairs(I.destructors) do cleanup(states[1]) end
states[1]=nil;post[rules..':Construct'](screen)
assert(#screen.Buttons==3 and #screen.RuleTabs==3 and built==4,'cached reconstruction must restore native tab arrays before adding ours')
I.change_menu(manager,9)
for _, reset in ipairs(I.resets) do reset() end
manager.CurrentMenuState=99;T.drain();assert(manager.CurrentMenuState==99,'travel cancels unfinished navigation')
-- (user 11-05) More tabs than the row holds: seven show, two arrows move the window.
for i=3,8 do K.tab(function(parent) child(parent) end,{label='more'..i}) end
post[rules..':Construct'](screen)
assert(#screen.Buttons==9,'nine tabs')
local arrows=I.state(screen).tab_arrows
assert(arrows and #arrows==2,'arrows appear past seven tabs')
local function shown() local n=0;for _,b in ipairs(screen.Buttons) do if b.visibility==0 then n=n+1 end end;return n end
assert(shown()==7 and screen.Buttons[1].visibility==0 and screen.Buttons[9].visibility==1,'the first seven show')
arrows[2].click();arrows[2].click();arrows[2].click()
assert(shown()==7 and screen.Buttons[1].visibility==1 and screen.Buttons[9].visibility==0,'> moves to the last ones, not past them')
arrows[1].click();assert(screen.Buttons[2].visibility==0 and screen.Buttons[9].visibility==1,'< moves back')
-- (you 27.11) < at the row's left end, > at its right end, also after a tab added later.
local function ends() local row=arrows[1].parent.children; return row[1]==arrows[1] and row[#row]==arrows[2] end
assert(ends(),'the arrows stand at the two ends of the row')
-- A change of the rules repaints the tabs built (live VM2 11-21: Reset all left a tab showing the old values).
local repaints=0
K.tab(function(parent) child(parent);return function() repaints=repaints+1 end end,{label='painted'})
post[rules..':Construct'](screen)
assert(ends(),'a tab added later goes between the arrows')
local window=I.state(screen).tab_first
K.open(screen,first);T.drain()
assert(I.state(screen).tab_first==window,'the window stays when the tab opened is in it')
local last;for declaration in pairs(I.state(screen).rule_tabs) do if declaration.label=='painted' then last=declaration end end
K.open(screen,last);T.drain()
local tab=I.state(screen).rule_tabs[last]
assert(tab.button.visibility==0,'a tab opened from outside the window comes into it')
local before=repaints;changed('Mod','key')
assert(repaints==before+1,'a change repaints the tab')
print('RulesKit tabs: cached-menu and shared-tab engine-order checks passed')
