-- The mods' things over the game (tool windows, their corner buttons) lie on one layer of the screen, and the
-- game's own menus are over them: while the game shows a menu over play - its pause menu and the questions
-- and pages it opens, the layout list, the wardrobe, team selection, a message - the layer is hidden; it comes
-- back as the last of them closes (user 22.11: the mods' windows stood over the pause menu and its "save?"
-- question, the gizmo panel over Exit To Main Menu). One place for every mod: U.overlay(pc, z).
-- (All the game's menus live in its master screen at the bottom of the viewport, so no order of ours can put
-- them on top of the mods' layer: hiding it is the one way.)
return function(R, C, U, I)
    local library = '/Script/UMG.Default__WidgetBlueprintLibrary'
    local LAYER = 880   -- (the layer's place on the viewport: over the game's HUD and its master screen)
    -- The game's record of an open in-game screen (S_OpenWidgetInfo): its depth. Its play screens are at 0 (the
    -- HUD, Creative's edit bar, palette and help), its menus at 1 and up (pause menu 1-2, layout list 3, a question 6).
    local DEPTH = 'ZOrder_9_DDCF9F12404EF3AB8CA66A843D23A1CC'
    local layer, layer_root
    local menu_layer, menu_layer_root   -- (optional layer for in-match panels that stay usable over Pause/Tab menus, hiding only under modal dialogs)
    -- A game widget used as a blank host: its own texts are removed, ours go on its canvas. It and its
    -- canvas let the mouse through; only controls put on it take clicks.
    function I.blank(pc)
        local widget = I.object(library):Create(pc, R.asset(C.HOST_WIDGET), pc)
        local root = widget.WidgetTree.RootWidget
        root:ClearChildren()
        widget:SetVisibility(4)
        root:SetVisibility(4)
        return widget, root
    end
    -- Does the game show a menu over play now? (read from the game's own managers: one owner of the fact)
    function I.game_menu()
        local gi = C.session().gi
        if not gi then return false end
        if gi.MenuUIManager.IsMessageDialogOpen then return true end
        local ingame = R.valid(gi.IngameUIManager)
        for _, screen in ipairs(ingame and R.values(ingame.OpenedWidgets) or {}) do
            if screen[DEPTH] >= 1 then return true end
        end
        return false
    end
    -- A modal message/question dialog (depth >= 6) hides even over_menu panels.
    function I.modal_dialog()
        local gi = C.session().gi
        if not gi then return false end
        if gi.MenuUIManager.IsMessageDialogOpen then return true end
        local ingame = R.valid(gi.IngameUIManager)
        for _, screen in ipairs(ingame and R.values(ingame.OpenedWidgets) or {}) do
            if screen[DEPTH] >= 6 then return true end
        end
        return false
    end
    local function follow()
        if R.valid(layer) then
            local menu = I.game_menu()
            layer:SetVisibility(menu and 1 or 4)
            C.state('UIKit', 'Mod windows', menu and 'hidden - a game menu is open' or 'shown')
        end
        if R.valid(menu_layer) then
            menu_layer:SetVisibility(I.modal_dialog() and 1 or 4)
        end
    end
    -- A blank host (widget, its canvas, its slot) on the mods' layer at z, over the whole screen; widgets
    -- on it go with the world. opts.over_menu: stays visible over Pause/Tab menus, hidden only under modal dialogs.
    function U.overlay(pc, z, opts)
        local over = opts and opts.over_menu == true
        local root
        if over then
            if not R.valid(menu_layer) then
                menu_layer, menu_layer_root = I.blank(pc)
                menu_layer:AddToViewport(LAYER + 1)
                follow()
            end
            root = menu_layer_root
        else
            if not R.valid(layer) then
                layer, layer_root = I.blank(pc)
                layer:AddToViewport(LAYER)
                follow()
            end
            root = layer_root
        end
        local widget, wroot = I.blank(pc)
        local slot = root:AddChildToCanvas(widget)
        slot:SetAnchors({Minimum = {X = 0, Y = 0}, Maximum = {X = 1, Y = 1}})
        slot:SetOffsets({Left = 0, Top = 0, Right = 0, Bottom = 0})
        slot:SetZOrder(z)
        return widget, wroot, slot
    end
    -- Every way the game opens or closes a menu over play.
    for _, route in ipairs({{'B_IngameUIManager', 'OpenScreen'}, {'B_IngameUIManager', 'CloseScreen'},
        {'B_IngameUIManager', 'CloseAllScreens'}, {'B_MenuUIManager', 'ShowDialog'}, {'B_MenuUIManager', 'CloseDialog'}}) do
        R.post(I.path(route[1], route[2], I.managers), follow)
    end
    I.resets[#I.resets + 1] = function() layer, layer_root, menu_layer, menu_layer_root = nil, nil, nil, nil end
end
