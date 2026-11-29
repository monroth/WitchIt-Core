-- UIKit's menu rows on the game's screens: placed under their anchor, kept through cached screens, the
-- room they take, rows a session has not, captions that follow a state; a change of menu cancelled by travel.
local T=dofile('candidate/runtime-source/UIKit/tests/lib/menus.lua')()
local post,pre,U,I,node,states,manager=T.post,T.pre,T.U,T.I,T.node,T.states,T.manager
local menu=node(40); menu.Settings=node(41); local column=node(42); column:AddChild(menu.Settings); column:AddChild(node(43))
column.children[2].Slot.Padding={Left=1,Top=2,Right=3,Bottom=4}
local function opened(path,x) pre[path..':Construct'](x);return post[path..':Construct'](x) end
U.menu_entry('WB_MainMenu','Settings','Mods',function() end)
local function construct(x) pre['/Game/UserInterface/WB_MainMenu.WB_MainMenu_C:Construct'](x);post['/Game/UserInterface/WB_MainMenu.WB_MainMenu_C:Construct'](x) end
construct(menu); construct(setmetatable({id=40},{__index=menu}))
local row=column.children[2];local button=states[40].menus.Mods
assert(#column.children==3 and row.children[1]==button and column.children[1]==menu.Settings and column.children[3].id==43,
    'the row stands right under its anchor; the native rows follow it')
assert(column.children[3].Slot.Padding.Bottom==4 and column.children[3].Slot.Padding.Left==1,'a moved native row keeps its slot values')
assert(not row.translation and not button.translation,'nothing is moved by a render offset')
local pause=node(50);pause.Settings=node(51);local pauseColumn=node(52)
pauseColumn:AddChild(pause.Settings)
local collapsed=node(53);collapsed.visibility=1;pauseColumn:AddChild(collapsed)
local resume=node(54);pauseColumn:AddChild(resume)
U.menu_entry('/Game/UserInterface/WB_IngameMenu.WB_IngameMenu_C','Settings','Match Rules +',function()end)
opened('/Game/UserInterface/WB_IngameMenu.WB_IngameMenu_C',pause)
assert(pauseColumn.children[2].children[1]==states[50].menus['Match Rules +'] and pauseColumn.children[3]==collapsed and pauseColumn.children[4]==resume,
    'collapsed native rows keep their place after the row; the game shows them where they belong')
local creative=node(60);creative.Settings=node(61);local creativeColumn=node(62)
creativeColumn:AddChild(creative.Settings)
creative.LayoutEditor=node(63);creative.LayoutEditor.visibility=2;creativeColumn:AddChild(creative.LayoutEditor)
U.menu_entry('/Game/UserInterface/CreativeMode/WB_CreativeIngameMenu.WB_CreativeIngameMenu_C','Settings','Match Rules +',function()end,'LayoutEditor')
opened('/Game/UserInterface/CreativeMode/WB_CreativeIngameMenu.WB_CreativeIngameMenu_C',creative)
assert(creative.LayoutEditor.visibility==1,'the row takes the hidden caption\'s blank space (PROBE16)')
creative.LayoutEditor.visibility=0
post['/Game/UserInterface/CreativeMode/WB_CreativeIngameMenu.WB_CreativeIngameMenu_C:GetInitialFocusWidget'](creative)
assert(creative.LayoutEditor.visibility==0,'a caption the game shows stays shown')
local absent=node(64);absent.Settings=node(65);local absentColumn=node(66);absentColumn:AddChild(absent.Settings)
U.menu_entry('/Game/UserInterface/WB_Test.WB_Test_C','Settings','Host only',function()end,nil,function() return false end)
opened('/Game/UserInterface/WB_Test.WB_Test_C',absent)
assert(#absentColumn.children==1,'a session without the row never adds it')
local toggled=false
local timer=node(67);timer.Settings=node(68);local timerColumn=node(69);timerColumn:AddChild(timer.Settings)
U.menu_entry('/Game/UserInterface/WB_Timer.WB_Timer_C','Settings','Pause',function() toggled=not toggled end,nil,nil,function() return toggled and 'Resume' or 'Pause' end)
opened('/Game/UserInterface/WB_Timer.WB_Timer_C',timer)
local timerButton=I.state(timer).menus['Pause']
timerButton.click(timerButton)
assert(toggled and timerButton.LabelText=='Resume','the row shows its current state')
I.change_menu(manager,9)
for _, reset in ipairs(I.resets) do reset() end
manager.CurrentMenuState=99;T.drain();assert(manager.CurrentMenuState==99,'travel cancels unfinished navigation')
print('UIKit menu rows and cached-menu engine-order checks passed')
