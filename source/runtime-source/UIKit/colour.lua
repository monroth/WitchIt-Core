-- Colour places: a colour of the game's edit screen that may be any colour. The mod whose colour it is
-- announces it (U.colour_place(place)) as it builds the panel it stands in; a small button by it opens the
-- colour window for that one colour, named for it, beside the panel it stands in and in that panel's look
-- (TODO 48, 50; user 11-20; here since user 26.12: every mod's colour has it, without Creative Tools too).
-- place = {widget (the colour's own square), title, get() -> {R, G, B} (its strength in its size),
-- set({R, G, B}), strength = nil or {max, label, scale, fmt, step}: how strong it may be, as typed}.
-- U.colour_changed(widget): the colour of a place changed in the game: the window showing it follows.
-- U.close_colour(), U.over_colour() (the mouse is on the window): the level's editor (WorldKit) closes it with
-- another selection and keeps a press on it from being a click in the level.
-- U.on_colour_place(fn), U.on_colour_change(fn): for a mod with a colour window of its own: it gets the places
-- instead of this one.
local dir = debug.getinfo(1, 'S').source:match('^@(.+[\\/])')
return function(R, C, U, I)
    local listeners, changes = {}, {}
    function U.on_colour_place(fn) listeners[#listeners + 1] = fn end
    function U.on_colour_change(fn) changes[#changes + 1] = fn end

    local function class(name) return I.object('/Script/UMG.' .. name) end
    -- (up through the widgets a widget is made of, to the screen)
    local function up(w)
        local p = R.valid(w:GetParent())
        if p then return p end
        local tree = R.valid(w:GetOuter())
        local owner = tree and R.valid(tree:GetOuter())
        if owner and owner:IsA(class('UserWidget')) then return owner end
    end
    -- Shown: it and every widget around it visible.
    local function visible(w)
        for _ = 1, 80 do
            if not w then return true end
            if not w:IsVisible() then return false end
            w = up(w)
        end
        return true
    end
    -- The game's edit panel a colour stands in: what lies on the edit UI's canvas around it (the first
    -- canvas up from the colour; live 11-20: UiSwitcher on CanvasPanel_31, its frame EditBorder - by a name
    -- "OuterBorder" nothing was found) and the frame nearest that, whose look the colour window takes.
    local function frame_of(w)
        local p, prev, look = w, nil, nil
        while p do
            if p:IsA(class('CanvasPanel')) then return prev, look end
            -- (only a border that draws: live 11-20 EditBorder and OuterBorder draw nothing, Border_0 draws the
            -- game's frame picture T_UIFrame)
            if p:IsA(class('Border')) and p.Background.DrawAs ~= 0 then look = p end
            prev, p = p, up(p)
        end
    end

    -- The colour's controls: the picker, and how strong it is where it may be stronger than a plain colour
    -- (then the picker's brightness is its share of the most). Returns what shows the game's colour again.
    local function fill(box, place)
        local now = place.get()
        if not now then return end
        local st = place.strength
        -- (a colour of the game -> hue, saturation, brightness; with a strength: its shade, its size apart)
        local function read(c)
            local top = st and math.max(c.R, c.G, c.B, 1e-6) or 1
            local h, s, v = U.hsv(math.max(c.R, 0) / top, math.max(c.G, 0) / top, math.max(c.B, 0) / top)
            if st then v = math.max(0, math.min(st.max, math.sqrt(c.R * c.R + c.G * c.G + c.B * c.B))) / st.max end
            return h, s, v
        end
        local h, s, v = read(now)
        local last = now   -- (the colour as the window last saw or set it)
        local power, show_power   -- (how strong it is, as its row shows it)
        local function shown() return tonumber(string.format(st.fmt, v * st.max * st.scale)) end
        local function apply()
            local r, g, b = U.rgb(h % 360, math.max(0, math.min(1, s)), st and 1 or v)
            if st then
                local k = math.max(0, power / st.scale) / math.max(math.sqrt(r * r + g * g + b * b), 1e-6)
                r, g, b = r * k, g * k, b * k
            end
            last = {R = r, G = g, B = b}
            place.set({R = r, G = g, B = b})
        end
        local _, show = U.colour(box, {h = h, s = s, v = v, on_change = function(nh, ns, nv)
            -- (another hue keeps the strength, a typed one past the picker's most too)
            local stronger = st and nv ~= v
            h, s, v = nh, ns, nv
            if stronger then power = shown(); show_power(power) end
            apply()
        end})
        if st then
            power = shown()
            -- (typed past the slider's end too: the game takes it)
            local row
            row, show_power = U.slider(box, {label = st.label, min = 0, max = st.max * st.scale, input_max = math.huge, step = st.step,
                value = power,
                on_change = function(n) power = n; v = math.max(0, math.min(1, n / st.scale / st.max)); show(h, s, v); apply() end})
            I.picker.row(row)
        end
        return function()
            local c = place.get()
            if not c or math.abs(c.R - last.R) + math.abs(c.G - last.G) + math.abs(c.B - last.B) < 1e-4 then return end
            last = c
            h, s, v = read(c)
            show(h, s, v)
            if st then power = shown(); show_power(power) end
        end
    end

    -- The window (user 11-20: as the game's own, an extension of its panel to the right, not a window of the mods'):
    -- a frame of the same look as the edit panel's, on the same canvas, right of it at its top, so it shows, hides and
    -- goes with the game's edit UI. One at a time: {frame, place, sync}.
    local opened
    local function shown() return opened ~= nil and R.valid(opened.frame) ~= nil end
    function U.close_colour()
        if shown() then opened.frame:RemoveFromParent() end
        opened = nil
    end
    function U.over_colour() return shown() and U.under(opened.frame, true) end
    -- Its colour no longer shown (the game's panel folded, its mode or tab switched, the panel built anew) closes
    -- it: checked when the game changes its edit UI (the next frame, laid out), never each frame (user 11-20).
    local function follow_panel()
        if shown() and not (R.valid(opened.place.widget) and visible(opened.place.widget)) then U.close_colour() end
    end
    for _, fn in ipairs({'Minimize', 'Maximize', 'UpdateByPlayMode', 'UpdateNonCollapsedUI'}) do
        R.post('/Game/Blueprints/Gamemodes/CreativeMode/PlacementAndEditUI/WB_PlaceAndEditUI.WB_PlaceAndEditUI_C:' .. fn,
            function() R.next_frame(follow_panel) end)
    end
    function U.colour_changed(widget)
        for _, fn in ipairs(changes) do R.call(fn, widget) end
        -- (by address: each time the engine hands a new object for the same widget)
        if shown() and opened.sync and R.valid(opened.place.widget) and R.valid(widget)
            and opened.place.widget:GetAddress() == widget:GetAddress() then opened.sync() end
    end
    local function open(place)
        local edit, look = frame_of(place.widget)
        local canvas = edit and look and R.valid(edit:GetParent())
        if not canvas then
            -- (not found: what the colour stands in, to the log; live 11-20 the drop opened nothing)
            local names, p = {}, place.widget
            while p and #names < 40 do names[#names + 1] = I.string(p:GetFName()) .. ':' .. I.string(p:GetClass():GetFName()); p = up(p) end
            R.log('UIKit', 'Colour window: no edit frame around %s', table.concat(names, ' < '))
            return
        end
        local tree = canvas:GetOuter()
        local frame = StaticConstructObject(class('Border'), tree)
        frame:SetBrush(look.Background); frame:SetBrushColor(look.BrushColor)
        local slot, beside = canvas:AddChildToCanvas(frame), edit.Slot
        slot:SetAnchors(beside:GetAnchors()); slot:SetAlignment(beside:GetAlignment()); slot:SetAutoSize(true)
        edit:ForceLayoutPrepass()
        local at = beside:GetPosition()
        slot:SetPosition({X = at.X + (beside:GetAutoSize() and edit:GetDesiredSize().X or beside:GetSize().X) + 8, Y = at.Y})
        -- (room around the content as in the game's panels - the frame's own padding held it tight - and one
        -- width, the picker's, user 11-20)
        frame:SetPadding({Left = 24, Top = 16, Right = 24, Bottom = 24})
        local width, box = StaticConstructObject(class('SizeBox'), tree), StaticConstructObject(class('VerticalBox'), tree)
        frame:SetContent(width); width:SetContent(box)
        width:SetWidthOverride(I.picker.WIDTH)
        opened = {frame = frame, place = place}
        U.text(box, {text = place.title, heading = true, wrap = false})
        opened.sync = fill(box, place)
        width:SetWidthOverride(I.picker.WIDTH)   -- (the picker's widest row, measured as it was built)
    end

    local buttons = {}   -- a colour's row (address) -> our button in it
    function U.colour_place(place)
        if #listeners > 0 then
            for _, fn in ipairs(listeners) do R.call(fn, place) end
            return
        end
        -- (the game's colour square sits in a SizeBox, which holds one child: the button goes into the row
        -- around it, live 11-20: put into the SizeBox it never showed)
        local row = place.widget:GetParent()
        while R.valid(row) and not row:IsA(class('HorizontalBox')) do row = row:GetParent() end
        if not R.valid(row) or R.valid(buttons[row:GetAddress()]) then return end   -- (once per row)
        buttons[row:GetAddress()] = U.icon(row, {image = R.picture(dir .. 'pictures/colours.png'), size = 22, tooltip = 'Any colour',
            on_click = function()
                -- (its own button again: it closes; another colour: it opens for that one)
                local again = shown() and opened.place == place
                U.close_colour()
                if not again then open(place) end
            end})
    end
end
