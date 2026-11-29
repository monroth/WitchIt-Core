-- Lines of text on the screen over the game: a label in a corner (U.label), a red line at the top
-- for a moment when something failed (U.error_line), and the key help: the shortcuts that work
-- here, a column at the top centre, switched by its key (F6: TODO 295, 5 was the game's Selection 5 in
-- Creative and a sound in a match); off at the start and off again on the main menu (user 22.11: on from
-- an earlier map, it came back over the next one).
return function(R, C, U, I)
    local font
    local function construct(kind, tree) return StaticConstructObject(I.object('/Script/UMG.'..kind), tree) end
    -- A text in a dark frame anchored to a point of the screen: anchor {x, y} (0..1), pos {X, Y},
    -- size (font), z (its place on the mods' layer, under the game's menus: U.overlay). Returns {widget, text,
    -- set(text), colour({R,G,B,A}), remove()}.
    function U.label(pc, opts)
        local w, root = U.overlay(pc, opts.z or 120)
        local tree = w.WidgetTree
        local frame, text = construct('Border', tree), construct('TextBlock', tree)
        font = font or R.asset(C.PIXEL_FONT)
        text:SetFont({FontObject = font, TypefaceFontName = FName('Font'), Size = opts.size or 13})
        text:SetColorAndOpacity({SpecifiedColor = {R = .9, G = .9, B = .95, A = 1}, ColorUseRule = 0})
        frame:SetBrushColor({R = .01, G = .012, B = .016, A = .85})
        frame:SetPadding({Left = 8, Top = 3, Right = 8, Bottom = 3})
        frame:SetContent(text)
        frame:SetVisibility(3)
        local slot = root:AddChildToCanvas(frame)
        local a = opts.anchor
        slot:SetAutoSize(true)
        slot:SetAnchors({Minimum = {X = a.x, Y = a.y}, Maximum = {X = a.x, Y = a.y}})
        slot:SetAlignment({X = a.x, Y = a.y})
        slot:SetPosition(opts.pos)
        w:SetVisibility(3)
        local L = {widget = w, text = text}
        function L.set(value) text:SetText(FText(value)) end
        function L.colour(c) text:SetColorAndOpacity({SpecifiedColor = c, ColorUseRule = 0}) end
        function L.remove() if R.valid(w) then w:RemoveFromParent() end end
        L.set(opts.text or '')
        return L
    end

    -- A red line at the top of the screen for a few seconds (the first line of msg).
    local errors, shown = nil, 0
    function U.error_line(msg, seconds, colour)
        local pc = R.valid(C.session().pc)
        local line = tostring(msg):gsub('\n.*', '')
        if not pc then R.log('UIKit', 'Error line not shown (no local player): %s', line); return end
        R.log('UIKit', 'Error line shown: %s', line)
        if #line > 160 then line = line:sub(1, 157)..'...' end
        if not (errors and R.valid(errors.widget)) then
            errors = U.label(pc, {anchor = {x = .5, y = 0}, pos = {X = 0, Y = 110}, size = 14, z = 970})
        end
        errors.colour(colour or {R = 1, G = .45, B = .4, A = 1})
        errors.set(line)
        errors.widget:SetVisibility(3)
        shown = shown + 1
        local this, label = shown, errors
        R.after((seconds or 6) * 1000, function()
            if shown == this and R.valid(label.widget) then label.widget:SetVisibility(1) end
        end)
    end

    -- Where the player is, for the shortcuts (the runtime's places, keys.lua), from Core's session - the one
    -- answer the dispatcher, the key help and the Key Bindings' conflicts read. (A Playtest plays the match's keys,
    -- not the editor's: its own place - live VM2 22.11, TODO 319. A match's mode is the session's, Core's one
    -- answer - review 11-22: on a vanilla Fill a Pot server the key help showed Fill a Pot+'s keys.)
    local function here()
        local s = C.session()
        if s.is_playtest then return {'playtest'} end
        if s.is_creative then return {'creative'} end
        if s.role == 'offline' then return {'menu'} end
        local at = {'match'}
        if s.role == 'host' and not s.is_vanilla_session then at[#at + 1] = 'host' end
        if C.modes.spec(s.mode) then at[#at + 1] = s.mode end
        return at
    end
    R.key_where(here, function(id) local spec = C.modes.spec(id); return spec and spec.name end)
    local on, help = false, nil
    -- A column at the top centre, one shortcut a line as the game's own key hints: its name, then its
    -- keys as the game's key pictures (user 11-20: in one line most did not fit).
    local function show()
        if help and R.valid(help) then help:RemoveFromParent() end
        help = nil
        local rows, pc = {}, R.valid(C.session().pc)
        for _, row in ipairs(on and R.hotkeys() or {}) do if row.current ~= 'Disabled' and R.key_here(row.id) then rows[#rows + 1] = row end end
        C.state('UIKit', 'Key help', not on and 'hidden - switched off' or #rows == 0 and 'hidden - no shortcut works here'
            or not pc and 'hidden - no local player' or 'shown for ' .. table.concat(here(), ', '))
        if not (on and #rows > 0 and pc) then return end
        -- (top of the mods' layer: over the tool windows and the game's palette, shown on purpose - 950 was
        -- still under them, live VM1 11-20; under the game's menus as every mod's thing, U.overlay)
        local w, root = U.overlay(pc, 20000)
        local frame, column = construct('Border', w.WidgetTree), construct('VerticalBox', w.WidgetTree)
        frame:SetBrushColor({R = .01, G = .012, B = .016, A = .6})
        frame:SetPadding({Left = 12, Top = 8, Right = 12, Bottom = 8})
        frame:SetContent(column)
        local slot = root:AddChildToCanvas(frame)
        slot:SetAutoSize(true)
        -- (top centre: the right edge holds the tool windows and the game's own hints, live VM1 11-20)
        slot:SetAnchors({Minimum = {X = .5, Y = 0}, Maximum = {X = .5, Y = 0}})
        slot:SetAlignment({X = .5, Y = 0})
        slot:SetPosition({X = 0, Y = 90})
        -- (columns of at most 8 lines side by side: one column ran off the bottom of the screen, live VM1 11-20)
        local columns, lines = construct('HorizontalBox', w.WidgetTree), 0
        frame:SetContent(columns)
        for _, row in ipairs(rows) do
            if lines % 8 == 0 then
                column = I.native(columns, 'VerticalBox')
                column.Slot:SetPadding({Left = lines > 0 and 24 or 0, Top = 0, Right = 0, Bottom = 0})
            end
            lines = lines + 1
            local line = I.native(column, 'HorizontalBox')
            line.Slot:SetHorizontalAlignment(2)   -- (right)
            local name = U.text(line, {text = row.label, wrap = false})
            name.Slot:SetVerticalAlignment(2)
            name.Slot:SetPadding({Left = 0, Top = 0, Right = 10, Bottom = 0})
            for _, key in ipairs(R.chord_keys(row.current) or {}) do
                local icon = I.cooked(line, 'WB_ControllerIcon', R.asset(I.KEY_ICON))
                icon:SetBoundKey({KeyName = FName(key)})
            end
        end
        w:SetVisibility(3)
        help = w
    end
    R.key('ui.help_line', 'F6', function() on = not on; show() end,
        {label = 'Key help', tip = 'Show or hide the shortcuts that work here, at the top of the screen', places = {'creative', 'playtest', 'match'}})
    R.post('/Game/UserInterface/WB_MainMenu.WB_MainMenu_C:Construct', function()
        if on then on = false; show() end
    end)
    C.on_session(function() R.next_frame(show) end)
    R.on('hotkeys', show)
    R.on('world_end', function() help, errors = nil, nil end)
end
