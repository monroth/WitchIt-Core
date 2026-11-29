-- Menu rows of the mods on the game's own screens (U.menu_entry), and a change of menu outside any hook
-- (I.change_menu).
return function(R, C, U, I)
    local cancelTransition
    -- The row each native panel carries, by panel address and caption. A cached screen
    -- keeps its rows after Lua forgets the screen, so this table outlives every world.
    local rows={}
    -- ChangeMenu may run InitializeGameModes; never nest it inside a hook.
    function I.change_menu(manager, target, done)
        if cancelTransition then cancelTransition() end
        cancelTransition=R.next_frame(function()
            cancelTransition=nil
            if not R.valid(manager) then R.log('UIKit','Menu %s not opened: the menu manager is gone',tostring(target)); return end
            R.log('UIKit','Opening menu %s (was %s)',tostring(target),tostring(manager.CurrentMenuState))
            manager:ChangeMenu(target,true)
            if done then done() end
        end)
    end
    local function class_path(id)
        if id:sub(1, 1) == '/' then return id:gsub(':.*$', '') end
        local folder = id == 'WB_MainMenu' and '/Game/UserInterface/' or I.play
        return folder..id..'.'..id..'_C'
    end
    local function navigation(widget,direction,target)
        widget:SetNavigationRuleExplicit(direction,target)
        local inner=widget.ButtonRef
        if R.valid(inner) then inner:SetNavigationRuleExplicit(direction,target) end
    end
    -- A menu row right under the anchor row of a native screen; on_click receives the clicked
    -- button. The native rows after the anchor move after it with the same slot values, so the
    -- menu's own layout places everything, whatever the game shows or hides later.
    -- room names a hidden native widget whose blank space the row takes, for a menu
    -- with no spare height (Creative, PROBE16). when, if given, says whether this session has
    -- the row; caption, if given, gives its current label.
    function U.menu_entry(screen_id, anchor, text, on_click, room, when, caption)
        local path = class_path(screen_id)
        local function click(button)
            R.log('UIKit','Menu entry "%s" clicked on %s',text,screen_id)
            on_click(button)
            if caption then I.caption(button,caption()) end
        end
        -- Its caption, the room it takes and keyboard steps to the rows shown around it.
        local function refresh(screen)
            local button=I.state(screen).menus[text]
            if not button then return end
            if caption then I.caption(button,caption()) end
            local blank=room and screen[room]
            if blank and blank:GetVisibility()==2 then blank:SetVisibility(1) end
            local template,row=screen[anchor],button:GetParent()
            navigation(template,3,button);navigation(button,2,template)
            local found=false
            for _,child in ipairs(I.values(template:GetParent():GetAllChildren())) do
                if found and child:GetVisibility()~=1 then navigation(button,3,child);navigation(child,2,button);break end
                if I.id(child)==I.id(row) then found=true end
            end
        end
        local function construct(screen)
            C.state('UIKit','Menu entry '..text,when and not when() and 'not added to '..screen_id..' - not for this session' or 'added to '..screen_id)
            if when and not when() then return end
            local state=I.state(screen)
            -- A cached screen returns with a new wrapper.
            state.screen=screen
            if state.menus[text] then refresh(screen);return end
            local template=screen[anchor]
            local parent=template:GetParent()
            local key=I.id(parent)..text
            for _,row in ipairs(I.values(parent:GetAllChildren())) do
                if I.id(row)==rows[key] then
                    local button=row:GetChildAt(0)
                    I.own(parent,row);I.own(row,button)
                    I.action(button,{click=click,label=text,where=I.string(screen:GetClass():GetFName())})
                    state.menus[text]=button
                    refresh(screen);return
                end
            end
            local row=I.native(parent,'SizeBox')
            rows[key]=I.id(row)
            local button=U.button(row,{class=template:GetClass(),label=text,on_click=click})
            I.slot_apply(row.Slot,I.slot_values(template.Slot))
            state.menus[text]=button
            U.place_after(row,template)
            refresh(screen)
        end
        -- Rows move before the screen's Construct: the game then sets its rows' texts (Creative's
        -- UpdateButtonTexts) on them where they stand (a row added again takes its designed text).
        R.pre(path..':Construct', construct)
        R.post(path..':Construct', refresh)
        -- Native visibility can change before focus returns: keyboard steps follow it.
        R.post(path..':GetInitialFocusWidget',function(screen) refresh(screen) end)
        for _, screen in ipairs(R.find_all(path)) do construct(screen) end
    end
    I.resets[#I.resets + 1] = function() if cancelTransition then cancelTransition();cancelTransition=nil end end
end
