-- UIKit's menus for a test: the game's menu manager with a Game Rules screen, and UIKit's real
-- navigation.lua over stand-ins of its parts (I). UIKit's menu rows test and RulesKit's tabs test use it.
-- Returns T: R, U, I, post, pre (hooks by path), drain() (runs the next frame), pending() (work waiting
-- for it), node, child, array, states (screen states), session, manager, screen, rules (the screen's class).
local game=dofile('review-tests/reflection/game.lua')
-- What a node stands for: the game's menu screens (a Blueprint widget), their buttons and panels, and the slots they sit in.
local WIDGETS={'/Script/UMG.UserWidget','/Script/UMG.PanelWidget','/Script/UMG.Button'}
local SLOTS={'/Script/UMG.VerticalBoxSlot','/Script/UMG.HorizontalBoxSlot'}
return function()
    local post, pre, queue, serial = {}, {}, {}, 100
    local live={}
    local R={log=function() end,post=function(path,fn) post[path]=fn end,pre=function(path,fn) pre[path]=fn end,
        valid=function(x) return x~=nil end,find_all=function(path) return live[path] or {} end}
    dofile('candidate/runtime-source/Core/tests/lib/mods.lua')(R)
    R.next_frame=function(fn) local item={fn=fn};queue[#queue+1]=item;return function()item.fn=nil end end
    local function drain()
        local work=queue;queue={}
        for _,item in ipairs(work) do if type(item)=='function' then item() elseif item.fn then item.fn() end end
    end
    local function array(items)
        items.ForEach=function(self,fn) for i,value in ipairs(self) do fn({get=function() return i end},{get=function() return value end}) end end
        return items
    end
    local function node(id)
        local self={id=id,children=array({})}
        function self:GetAddress() return self.id end
        function self:GetFName() return self.name or tostring(self.id) end
        function self:GetParent() return self.parent end
        function self:GetAllChildren() return self.children end
        function self:GetChildAt(index) return self.children[index+1] end
        function self:GetChildrenCount() return #self.children end
        function self:AddChild(child) self.children[#self.children+1]=child; child.parent=self end
        function self:SetIsEnabled(value) self.enabled=value end
        function self:RemoveFromParent()
            for i,child in ipairs(self.parent.children) do if child.id==self.id then table.remove(self.parent.children,i); break end end
        end
        function self:GetClass() return 'class' end
        function self:GetVisibility() return self.visibility or 0 end
        function self:SetVisibility(value) self.visibility=value end
        self.RenderTransform={Translation={X=0,Y=0}}
        self.Slot=game.stub(SLOTS,{Padding={Left=0,Top=0,Right=0,Bottom=0},SetPadding=function(slot,value) slot.Padding=value end})
        function self:ForceLayoutPrepass() end
        function self:GetDesiredSize() return {X=100,Y=40} end
        function self:GetCachedGeometry() return {size={X=100,Y=self.allocated or 40}} end
        function self:SetRenderTranslation(value) self.translation=value end
        function self:SetNavigationRuleExplicit() end
        function self:HasFocusedDescendants() return false end
        function self:GetOwningPlayer() return {} end
        return game.stub(WIDGETS,self)
    end
    local states={}
    local session
    local function state(screen)
        if not states[screen.id] then states[screen.id]={screen=screen,actions={},menus={}} end
        return states[screen.id]
    end
    local I={resets={},destructors={},play='/Game/UserInterface/Play/',managers='/Game/Blueprints/UserInterface/',screens=states,
        id=function(w) return w:GetAddress() end,state=state,string=function(x) return x end,object=function(path) return path end,
        values=function(items) local copy={}; for i,v in ipairs(items) do copy[i]=v end; return copy end,
        array=function(target,values) for i=#target,1,-1 do target[i]=nil end; for i,v in ipairs(values) do target[i]=v end end,
        path=function(asset,event,folder) return (folder or '/Game/UserInterface/UIElements/')..asset..'.'..asset..'_C:'..event end,
        slot_values=function(slot) local p=slot.Padding;return {padding={Left=p.Left,Top=p.Top,Right=p.Right,Bottom=p.Bottom}} end,
        slot_apply=function(slot,value) slot:SetPadding(value.padding) end,
        initial=function(parent) return parent.children[1] end,focus=function(widget) widget.focused=true end,snapshot=function(origin)
            return {pc=origin and origin:GetOwningPlayer() or session.pc,gi=session.gi}
        end,
        restore_after_close=function(saved) queue[#queue+1]=function() assert(saved.pc==session.pc) end end}
    local function child(parent) serial=serial+1; local widget=node(serial); parent:AddChild(widget); return widget end
    I.native=function(parent,kind,name) local widget=child(parent);widget.name=name;return widget end
    I.caption=function(widget,value) widget.LabelText=value end
    function I.move_after(anchor, into, except, with)   -- (as widgets.lua's)
        local parent, after, found = anchor:GetParent(), {}, false
        for _, child in ipairs(I.values(parent:GetAllChildren())) do
            if with and I.id(child) == I.id(anchor) then found = true end
            if found and not (except and I.id(child) == I.id(except)) then after[#after + 1] = {widget = child, slot = I.slot_values(child.Slot)} end
            if I.id(child) == I.id(anchor) then found = true end
        end
        into = into or parent
        for _, moved in ipairs(after) do
            moved.widget:RemoveFromParent(); into:AddChild(moved.widget); I.slot_apply(moved.widget.Slot, moved.slot)
        end
        return after
    end
    I.menu_screen=function(manager,state)   -- (as widgets.lua's)
        local screen;manager.MenuStateWidgets:ForEach(function(k,v) if k:get()==state then screen=v:get() end end);return screen and R.valid(screen) and screen or nil
    end
    local U={scroll=child,section=child,button=function(parent,opts) local widget=child(parent);widget.click=opts.on_click; return widget end}
    function U.place_after(widget,anchor)   -- (as widgets.lua's: the widget right after its anchor)
        local list=anchor.parent.children
        for i,c in ipairs(list) do if c==widget then table.remove(list,i);break end end
        for i,c in ipairs(list) do if c==anchor then table.insert(list,i+1,widget);break end end
    end
    local rules='/Game/UserInterface/Play/GameRules/WB_GameRulesTabs.WB_GameRulesTabs_C'
    local screen=node(1); screen.RulesSwitcher=node(2); screen.Buttons=array({node(3)}); screen.RuleTabs=array({node(4)})
    local bar=node(5); bar:AddChild(screen.Buttons[1]); screen.TabButton_Mods=screen.Buttons[1]
    function screen:UpdateTabButtonStyles() self.styles=(self.styles or 0)+1 end
    function screen:SetActiveTab(page) self.RulesSwitcher.active=page end
    function screen.RulesSwitcher:GetActiveWidget() return self.active end
    game.stub('/Script/UMG.WidgetSwitcher',screen.RulesSwitcher)
    local manager={CurrentMenuState=9,MenuStateWidgets=array({}),MenuStateClasses={}}
    function manager.MenuStateClasses:ForEach(fn)
        fn({get=function() return 30 end},{get=function() return game.stub('/Script/CoreUObject.Class',{GetFName=function() return 'WB_GameRulesTabs_C' end,GetFullName=function() return rules end}) end})
    end
    game.stub('/Game/Blueprints/UserInterface/B_MenuUIManager.B_MenuUIManager_C',manager)
    session={gi=game.stub('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C',{MenuUIManager=manager,
        IngameUIManager=game.stub('/Game/Blueprints/UserInterface/B_IngameUIManager.B_IngameUIManager_C',
            {OpenSubordinateMenu=function(_,flag) assert(flag==true) end})}),
        pc=game.stub('/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C',{IsA=function() return false end})}
    dofile('candidate/runtime-source/UIKit/navigation.lua')(R,{state=function() end,session=function() error('widget navigation must not read session facts') end},U,I)
    function screen:GetOwningPlayer() return session.pc end
    game.stub({rules,'/Script/UMG.PanelWidget'},screen)   -- (the node helper's tree methods are a panel's)
    local object=I.object
    I.object=function(path)
        if path=='/Script/UMG.Default__SlateBlueprintLibrary' then return game.stub('/Script/UMG.SlateBlueprintLibrary',{GetLocalSize=function(_,geometry)return geometry.size end}) end
        if path=='/Script/Engine.Default__GameplayStatics' then return game.stub('/Script/Engine.GameplayStatics',{GetGameInstance=function(_,context) assert(context==screen);return session.gi end}) end
        return object(path)
    end
    return {R=R,U=U,I=I,post=post,pre=pre,drain=drain,pending=function() return #queue end,node=node,child=child,array=array,
        states=states,session=session,manager=manager,screen=screen,rules=rules}
end
