-- The mods' tabs in the game's Game Rules screen, one per mod that asks, named after it and in the order of
-- the names; more tabs than the row holds show a window of them, moved by two arrows. A tab can be changed
-- while the rules can (K.editable: the host, or a guest's own rules); a tab about the viewer's own choices
-- (opts.guest) always.
--   K.tab(build, opts)     build(rows, scroll) fills the tab; it may return a function that repaints the tab
--                          each time it opens. opts.label: its name (the mod's by default), opts.guest.
--                          opts.alone: a page of its own, no tab - the screen shows it alone, titled opts.label,
--                          without the tabs and the rules' buttons (Match mods: no rule of a match, user 27.11/29.11).
--   K.open(origin, tab)    opens the Game Rules screen on that tab from a menu or a match (origin: a widget of
--                          where it opens from); leaving it goes back there.
return function(R, C, U, I, B)
    local class = I.play..'GameRules/WB_GameRulesTabs.WB_GameRulesTabs_C'
    local declarations = {}
    -- The Game Rules screen a mod opened (one state, audit D13): nav = {phase, record}; phase 'opening'
    -- (asked, the menu not there yet), 'open' (open from another menu: leaving it goes back there),
    -- 'closing' (the game's own Back goes back; the input comes back when it is there). nil: none.
    local nav
    local function tabs(screen)
        local state = I.state(screen)
        state.rule_tabs = state.rule_tabs or {}
        return state.rule_tabs
    end
    -- More tabs than the row holds: it shows a window of them and two arrows move it. A tab is as wide as its
    -- name and the row sets the screen's width (live VM2 27.11: 1611 then 1648 after one step), so the row is
    -- always as wide as its widest window. The arrows stand at its two ends (you 27.11): < first, > last, the
    -- room a narrower window leaves before >.
    local VISIBLE_TABS=7
    local function paint_tabs(screen,shown)
        local state=I.state(screen)
        local buttons=I.values(screen.Buttons)
        if #buttons<=VISIBLE_TABS then return end
        local bar=screen.TabButton_Mods:GetParent()
        if not state.tab_arrows then
            state.tab_first=1
            local function step(by)
                return function()
                    state.tab_first=math.max(1,math.min(state.tab_first+by,#I.values(screen.Buttons)-VISIBLE_TABS+1))
                    paint_tabs(screen)
                end
            end
            state.tab_arrows={U.button(bar,{label='<',on_click=step(-1)}),U.button(bar,{label='>',on_click=step(1)})}
            state.tab_pad=I.slot_values(state.tab_arrows[2].Slot).padding
        end
        -- (a tab opened by a button elsewhere comes into the window; live VM2 27.11 Match mods opened out of it)
        for index,button in ipairs(buttons) do
            if shown and I.id(button)==I.id(shown) then state.tab_first=math.max(math.min(state.tab_first,index),index-VISIBLE_TABS+1) end
        end
        for _,button in ipairs(buttons) do button:SetVisibility(0) end
        bar:ForceLayoutPrepass()
        local widths={}
        for index,button in ipairs(buttons) do widths[index]=button:GetDesiredSize().X end
        local function span(first)
            local sum=0
            for index=first,first+VISIBLE_TABS-1 do sum=sum+widths[index] end
            return sum
        end
        local widest=0
        for first=1,#buttons-VISIBLE_TABS+1 do widest=math.max(widest,span(first)) end
        for index,button in ipairs(buttons) do
            button:SetVisibility(index>=state.tab_first and index<state.tab_first+VISIBLE_TABS and 0 or 1)
        end
        local left,right=state.tab_arrows[1],state.tab_arrows[2]
        if I.id(bar:GetChildAt(0))~=I.id(left) then I.move_after(bar:GetChildAt(0),nil,left,true) end
        if I.id(bar:GetChildAt(bar:GetChildrenCount()-1))~=I.id(right) then right:RemoveFromParent(); bar:AddChild(right) end
        local pad=state.tab_pad
        right.Slot:SetPadding({Left=pad.Left+widest-span(state.tab_first),Top=pad.Top,Right=pad.Right,Bottom=pad.Bottom})
    end
    local function show(tab, declaration)
        if tab.refresh then tab.refresh() end
        tab.rows:SetIsEnabled(declaration.guest or B.editable())
    end
    -- A change of the rules (a reset, a loaded rules file, the host's rules arriving) shows in the tabs built.
    B.on_change(function()
        for _, state in pairs(I.screens) do
            for declaration, tab in pairs(state.rule_tabs or {}) do if R.valid(tab.rows) then show(tab, declaration) end end
        end
    end)
    -- A tab in the screen's own lists of tab buttons and pages, which style the buttons (the one of the page
    -- shown is lit) - each time the screen is shown: the game makes the lists anew from its own tabs then
    -- (PreConstruct; live VM2 23.11 a mod tab chosen once stayed lit beside every other tab chosen after).
    local function enlist(screen, tab)
        local buttons, pages = I.values(screen.Buttons), I.values(screen.RuleTabs)
        for _, button in ipairs(buttons) do if I.id(button) == I.id(tab.button) then return end end
        buttons[#buttons + 1], pages[#pages + 1] = tab.button, tab.page
        I.array(screen.Buttons, buttons)
        I.array(screen.RuleTabs, pages)
    end
    local function add_tab(screen, declaration)
        local state = I.state(screen)
        local built = tabs(screen)[declaration]
        if built then
            enlist(screen, built)
            show(built, declaration)
            return
        end
        if not state.rule_arrays then state.rule_arrays={buttons=I.values(screen.Buttons),pages=I.values(screen.RuleTabs)} end
        local scroll = U.scroll(screen.RulesSwitcher, {})
        local rows = U.section(scroll, {})
        local button = U.button(screen.TabButton_Mods:GetParent(), {label = declaration.label,
            on_click = function()
                screen:SetActiveTab(scroll)
                show(tabs(screen)[declaration], declaration)
            end})
        I.slot_apply(button.Slot, I.slot_values(screen.TabButton_Mods.Slot))
        local tab = {page = scroll, rows = rows, button = button}
        tabs(screen)[declaration] = tab
        enlist(screen, tab)
        tab.refresh = declaration.build(rows,scroll)
        show(tab, declaration)
        screen:UpdateTabButtonStyles()
        paint_tabs(screen)
    end
    local function construct(screen)
        for _, declaration in ipairs(declarations) do add_tab(screen, declaration) end
        screen:UpdateTabButtonStyles()
        paint_tabs(screen)
    end
    function B.tab(build, opts)
        local declaration = {label = opts and opts.label or R.mod_name(R.owner('RulesKit')), build = build, guest = opts and opts.guest,
            alone = opts and opts.alone}
        if declaration.alone then return declaration end
        local at = #declarations + 1
        for i, other in ipairs(declarations) do if declaration.label < other.label then at = i; break end end
        table.insert(declarations, at, declaration)
        for _, screen in ipairs(R.find_all(class)) do add_tab(screen, declaration) end
        return declaration
    end
    -- A page alone (opts.alone): the screen's tabs, its rules' buttons (Reset all, Save/Load) hidden and its title
    -- the page's name while it shows; all back as they were when it is left (the screen is the game's, kept for its
    -- next opening). The widgets are found by what they say, as the game names none of them for us.
    local function texts(screen)
        local found, panel, user = {}, I.object('/Script/UMG.PanelWidget'), I.object('/Script/UMG.UserWidget')
        local text = I.object('/Script/UMG.TextBlock')
        local function walk(widget)
            if widget:IsA(text) then found[#found + 1] = {widget = widget, text = I.string(widget:GetText())}
            elseif widget:IsA(user) then
                -- (the game's buttons say it in their Text; another user widget has no such field: read only theirs -
                -- live host 29.11 a widget without it failed RulesKit)
                if I.string(widget:GetClass():GetFName()) == 'WB_Button_C' then found[#found + 1] = {widget = widget, text = I.string(widget.Text)} end
            elseif widget:IsA(panel) then for _, child in ipairs(I.values(widget:GetAllChildren())) do walk(child) end end
        end
        walk(screen.WidgetTree.RootWidget)
        return found
    end
    local function unalone(screen)
        local state = I.state(screen)
        local was = state.alone
        if not was then return end
        state.alone = nil
        for _, entry in ipairs(was.hidden) do if R.valid(entry.widget) then entry.widget:SetVisibility(entry.visibility) end end
        if was.title and R.valid(was.title.widget) then was.title.widget:SetText(FText(was.title.text)) end
    end
    local function alone(screen, declaration)
        local state = I.state(screen)
        unalone(screen)
        state.alone_pages = state.alone_pages or {}
        local tab = state.alone_pages[declaration]
        if not (tab and R.valid(tab.page)) then
            local scroll = U.scroll(screen.RulesSwitcher, {})
            local rows = U.section(scroll, {})
            tab = {page = scroll, rows = rows, button = nil}
            tab.refresh = declaration.build(rows, scroll)
            state.alone_pages[declaration] = tab
        end
        local was = {hidden = {}}
        local function hide(widget)
            if R.valid(widget) then was.hidden[#was.hidden + 1] = {widget = widget, visibility = widget:GetVisibility()}; widget:SetVisibility(1) end
        end
        hide(screen.TabButton_Mods:GetParent())
        for _, found in ipairs(texts(screen)) do
            if found.text == 'Reset all to default' or found.text:find('^Save/Load') then hide(found.widget) end
            if found.text:find('Match Rules', 1, true) and found.widget:IsA(I.object('/Script/UMG.TextBlock')) and not was.title then
                was.title = {widget = found.widget, text = found.text}
                found.widget:SetText(FText(declaration.label))
            end
        end
        state.alone = was
        if tab.refresh then tab.refresh() end
        screen.RulesSwitcher:SetActiveWidget(tab.page)
        I.focus(I.initial(tab.rows) or screen, screen)
    end
    local function finish(manager)
        if not (nav and nav.phase == 'opening') or manager.CurrentMenuState ~= nav.record.target then return end
        local pending = nav.record
        local screen = I.menu_screen(manager, pending.target)
        if not screen then return end
        construct(screen)
        local page = pending.page
        if page and page.alone then alone(screen, page) else unalone(screen) end
        for declaration, tab in pairs(tabs(screen)) do
            if declaration == page then
                screen:SetActiveTab(tab.page)
                paint_tabs(screen,tab.button)
                I.focus(I.initial(tab.rows) or tab.button,screen)
            end
        end
        nav = pending.own and {phase = 'open', record = pending} or nil
    end
    function B.open(origin, page)
        local saved = I.snapshot(origin)
        local pc, gi = saved.pc, saved.gi
        local manager, target, family = gi.MenuUIManager, nil, {}
        manager.MenuStateClasses:ForEach(function(key, value)
            local widget_class = value:get()
            if R.valid(widget_class) then
                local name = I.string(widget_class:GetFName())
                if widget_class:GetFullName():find('/Game/UserInterface/Play/GameRules/', 1, true) then family[key:get()] = true end
                if name == 'WB_GameRulesTabs_C' then target = key:get() end
            end
        end)
        R.log('RulesKit','Opening the Game Rules screen (page %s, menu %s)',tostring(page and page.label),tostring(target))
        assert(target, 'Native Game Rules menu is unavailable')
        local pending = nav and nav.phase == 'open' and nav.record or {target=target, previous=manager.CurrentMenuState,
            saved=saved, family=family, manager=manager, ingame=gi.IngameUIManager, own=manager.CurrentMenuState ~= target}
        nav = {phase = 'opening', record = pending}
        pending.page = page
        if manager.CurrentMenuState ~= target then
            -- From a match the menus show as a subordinate menu over play, as the game's own pause menu buttons open
            -- them: OpenSubordinateMenu(true) hides the in-game screens (the pause menu) until CloseSubordinateMenu.
            -- One the game opened already (its pause menu's Next Match Settings) is the game's to close: opening it
            -- again and closing it under the game's own menu on the way back froze the game (TODO 331, host 29.11 and
            -- VM2: Next Match Settings -> rules -> Back). Whether it is open is the manager's own flag: the master
            -- screen is visible under the pause menu too, and so taken for it the rules opened under the pause menu
            -- and closing both lost control (TODO 379, user 12-14).
            local in_match = not pc:IsA(I.object('/Game/Blueprints/Player/B_MenuPlayerController.B_MenuPlayerController_C'))
            pending.subordinate = in_match and not gi.IngameUIManager.IsSupordinateMenuOpen
            R.log('RulesKit','Game Rules opened %s',not in_match and 'from the menus' or pending.subordinate and 'from the match (subordinate menu)'
                or 'from a menu the game shows over the match (its subordinate menu kept)')
            if pending.subordinate then gi.IngameUIManager:OpenSubordinateMenu(true) end
            I.change_menu(manager,target,function() finish(manager) end)
        else finish(manager) end
    end
    local function active(screen)
        local state = I.screens[I.id(screen)]
        if not (state and state.rule_tabs) then return end
        local address = I.id(screen.RulesSwitcher:GetActiveWidget())
        for _, tab in pairs(state.rule_tabs) do
            if I.id(tab.page) == address then
                return I.initial(tab.rows, true) or I.initial(tab.rows) or tab.button
            end
        end
    end
    R.post(class..':Construct', construct)
    R.post(class..':GetInitialFocusWidget', function(screen, out)
        local widget = active(screen)
        if widget then out:set(widget) end
    end)
    R.post(class..':HandleRefocus', function(screen)
        local widget = active(screen)
        if widget and not widget:HasFocusedDescendants() then I.focus(widget, screen) end
    end)
    R.pre(I.path('B_MenuUIManager', 'ChangeMenu', I.managers), function(manager, target)
        if nav and nav.phase == 'open' and not nav.record.family[target] then
            local record = nav.record
            nav = nil
            -- Native Back owns this transition and its synchronous asset loads.
            -- Keep its return context until the native cleanup has completed.
            if target == record.previous then nav = {phase = 'closing', record = record}; return end
            I.change_menu(manager,record.previous,function()
                if record.subordinate then record.ingame:CloseSubordinateMenu() end
                I.restore_after_close(record.saved)
            end)
            return true
        end
    end)
    R.post(I.path('B_MenuUIManager', 'ChangeMenu', I.managers), function(manager)
        finish(manager)
        -- (a page shown alone gives the screen back as it was once the screen is left)
        if not (nav and (nav.phase == 'open' or nav.phase == 'opening')) then
            for _, screen in ipairs(R.find_all(class)) do unalone(screen) end
        end
        -- (closing waits until the menu is back where it was: the native Back may get there in more
        -- than one change; a new opening replaces it)
        if nav and nav.phase == 'closing' and manager.CurrentMenuState == nav.record.previous then
            local record = nav.record
            nav = nil
            I.restore_after_close(record.saved)
        end
    end)
    I.destructors[#I.destructors+1]=function(state)
        if state.rule_arrays then
            I.array(state.screen.Buttons,state.rule_arrays.buttons)
            I.array(state.screen.RuleTabs,state.rule_arrays.pages)
        end
    end
    I.resets[#I.resets + 1] = function() nav = nil end
end
