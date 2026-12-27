-- The mods' colour picker (U.colour), in the shape the player prefers (Settings > Mods > Colours: "Colour picker"):
-- a square (saturation across, brightness down) with a hue strip beside it; a wheel (hue round,
-- saturation from the centre) with a brightness strip; a hue ring with a triangle (the hue, white and
-- black at its corners) or with a square inside. Press and drag; the colour follows the mouse while
-- the button is held. Under it the game's sliders for H S V and R G B and a HEX field, each taking a
-- typed value; the recent colours under those.
-- (user 26.12: here, not in Creative Tools as since 11-20 - cauldrons and teleports have it without Creative Tools)
-- U.colour(parent, {h = 0..360, s = 0..1, v = 0..1, on_change(h, s, v)}) -> widget, set(h, s, v);
-- U.rgb(h, s, v), U.hsv(r, g, b); I.picker: its width as laid out.
local dir = debug.getinfo(1, 'S').source:match('^@(.+[\\/])')
return function(R, C, U, I)
    local P = {}
    I.picker = P
    local store = R.settings('UIKit', {recent_colours = {}})
    local LEFT, SIZE, STRIP, SWATCH = R.codes.LEFT_MOUSE, 180, 22, 26
    -- The picker's width: its longest label ("Brightness") fills the label column of its slider rows, measured
    -- once built - a fixed number left room before the labels, so the sliders lined up with nothing (user
    -- 11-20). P.WIDTH until a picker is built. The rows' columns - label, slider, field, reset - are the
    -- picker's own: the game's are for its wide pages, here they cut "100" in the field (live VM2 12-27).
    P.WIDTH = 405
    local COLUMNS = {.32, .4, .19, .09}
    function P.row(row)
        local grid = row.InputField:GetParent()
        for i, share in ipairs(COLUMNS) do grid:SetColumnFill(i - 1, share) end
        return row
    end
    local RING_IN, TRI = .78, .74   -- (the pictures': the ring's inner radius, the triangle's corners; 1 = the edge)
    local layout = '/Script/UMG.Default__WidgetLayoutLibrary'
    local SHAPES = {{label = 'Square', value = 'square'}, {label = 'Wheel', value = 'wheel'},
        {label = 'Ring and triangle', value = 'triangle'}, {label = 'Ring and square', value = 'ringsquare'}}
    local function shape() return store.colour_shape or 'square' end
    -- How many recent colours are kept (user 11-20: a setting).
    local function keep() return math.floor(tonumber(store.recent_count) or 8) end
    local function save() R.save_settings('UIKit') end
    R.options(function(rows)
        return {(U.combo(rows, {label = 'Colour picker', options = SHAPES, value = shape(),
            on_change = function(v) store.colour_shape = v; save() end})),
            (U.slider(rows, {label = 'Recent colours', tooltip = 'How many colours used before the colour picker keeps',
                min = 0, max = 32, step = 1, kind = 'int', value = keep(),
                on_commit = function(v) store.recent_count = v; save() end}))}
    end, 'Colours')
    local function picture(name) return R.picture(dir .. 'pictures/' .. name .. '.png') end
    function U.rgb(h, s, v)
        h = (h % 360) / 60
        local i, f = math.floor(h), h - math.floor(h)
        local p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
        local c = ({{v, t, p}, {q, v, p}, {p, v, t}, {p, q, v}, {t, p, v}, {v, p, q}})[i + 1]
        return c[1], c[2], c[3]
    end
    function U.hsv(r, g, b)
        local hi, lo = math.max(r, g, b), math.min(r, g, b)
        local d, h = hi - lo, 0
        if d > 1e-9 then
            if hi == r then h = 60 * (((g - b) / d) % 6) elseif hi == g then h = 60 * ((b - r) / d + 2) else h = 60 * ((r - g) / d + 4) end
        end
        return h, hi > 1e-9 and d / hi or 0, hi
    end
    local hsv = U.hsv
    -- A place of the given size: its pictures one over another, and a canvas for the pointer.
    local function place(parent, width, height, layers)
        local box = I.native(parent, 'SizeBox')
        box:SetWidthOverride(width); box:SetHeightOverride(height)
        local stack = I.native(box, 'Overlay')
        local images = {}
        for i, name in ipairs(layers) do
            local image = I.native(stack, 'Image')
            if name ~= '' then image:SetBrushFromTexture(picture(name), false) end
            image.Slot:SetHorizontalAlignment(0); image.Slot:SetVerticalAlignment(0)
            images[i] = image
        end
        local canvas = I.native(stack, 'CanvasPanel')
        local function pointer()
            local image = I.native(canvas, 'Image')
            image:SetBrushFromTexture(picture('ring'), false)
            image.Slot:SetSize({X = 16, Y = 16}); image.Slot:SetAlignment({X = .5, Y = .5})
            return image
        end
        -- (the second pointer: a ring's hue)
        local p = {box = box, stack = stack, images = images, pointer = pointer(), pointer2 = pointer(), width = width, height = height}
        p.pointer2:SetVisibility(1)
        return p
    end
    local function point(p, x, y, second)
        (second and p.pointer2 or p.pointer).Slot:SetPosition({X = x * p.width, Y = y * p.height})
    end
    -- Where the mouse is over a place: 0..1 across and down (clamped).
    local function at(p)
        local player = R.valid(C.session().pc)
        if not player then return nil end
        local mouse = I.object(layout):GetMousePositionOnViewport(player)
        local r = R.native.widget_rect(p.box)
        local x, y = (mouse.X - r.left) / math.max(1, r.right - r.left), (mouse.Y - r.top) / math.max(1, r.bottom - r.top)
        local function clamp(t) return math.max(0, math.min(1, t)) end
        return clamp(x), clamp(y)
    end
    -- The triangle's corners (1 = the picture's edge, y up): the hue, white, black.
    local CORNERS = {{TRI, 0}, {TRI * math.cos(2 * math.pi / 3), TRI * math.sin(2 * math.pi / 3)},
        {TRI * math.cos(4 * math.pi / 3), TRI * math.sin(4 * math.pi / 3)}}
    local INNER = TRI / math.sqrt(2)   -- (the ring's inner square: its half side)
    function U.colour(parent, opts)
        local h, s, v = opts.h or 0, opts.s or 1, opts.v or 1
        local kind = shape()
        local column = I.native(parent, 'VerticalBox')
        local row = I.native(column, 'HorizontalBox')
        local main, strip
        if kind == 'wheel' then
            main = place(row, SIZE, SIZE, {'wheel', ''})   -- (the second layer darkens it by the brightness)
            strip = place(row, STRIP, SIZE, {'', 'value'})
        elseif kind == 'triangle' then
            main = place(row, SIZE, SIZE, {'huering', 'tri', 'triwhite', 'triblack'})
        elseif kind == 'ringsquare' then
            main = place(row, SIZE, SIZE, {'huering'})
            -- (the square inside the ring: the square's layers in a box of its own, centred)
            local inner = I.native(main.stack, 'SizeBox')
            inner:SetWidthOverride(SIZE * INNER); inner:SetHeightOverride(SIZE * INNER)
            inner.Slot:SetHorizontalAlignment(2); inner.Slot:SetVerticalAlignment(2)
            local layers = I.native(inner, 'Overlay')
            for i, name in ipairs({'', 'saturation', 'value'}) do
                local image = I.native(layers, 'Image')
                if name ~= '' then image:SetBrushFromTexture(picture(name), false) end
                -- (filling the square: at their own size they lay small in its corner, user 11-20)
                image.Slot:SetHorizontalAlignment(0); image.Slot:SetVerticalAlignment(0)
                main.images[i + 1] = image
            end
            -- (the pointers' canvas stays on top)
            local canvas = main.pointer:GetParent(); canvas:RemoveFromParent(); main.stack:AddChild(canvas)
        else
            main = place(row, SIZE, SIZE, {'', 'saturation', 'value'})
            strip = place(row, STRIP, SIZE, {'hue'})
        end
        if strip then strip.box.Slot:SetPadding({Left = 8, Top = 0, Right = 0, Bottom = 0}) end
        local ringed = kind == 'triangle' or kind == 'ringsquare'
        local hex
        local numbers = {}
        local function paint()
            local hr, hg, hb = U.rgb(h, 1, 1)
            if kind == 'wheel' then
                main.images[2]:SetColorAndOpacity({R = 0, G = 0, B = 0, A = 1 - v})
                local r, g, b = U.rgb(h, s, 1)
                strip.images[1]:SetColorAndOpacity({R = r, G = g, B = b, A = 1})
                local a = math.rad(h)
                point(main, .5 + .5 * s * math.cos(a), .5 - .5 * s * math.sin(a))
                point(strip, .5, 1 - v)
            elseif kind == 'square' then
                main.images[1]:SetColorAndOpacity({R = hr, G = hg, B = hb, A = 1})
                point(main, s, 1 - v)
                point(strip, .5, h / 360)
            else
                main.images[2]:SetColorAndOpacity({R = hr, G = hg, B = hb, A = 1})
                local a, mid = math.rad(h), (1 + RING_IN) / 2
                main.pointer2:SetVisibility(4)
                point(main, .5 + .5 * mid * math.cos(a), .5 - .5 * mid * math.sin(a), true)
                if kind == 'triangle' then
                    local wh, ww, wb = s * v, (1 - s) * v, 1 - v
                    local x = wh * CORNERS[1][1] + ww * CORNERS[2][1] + wb * CORNERS[3][1]
                    local y = wh * CORNERS[1][2] + ww * CORNERS[2][2] + wb * CORNERS[3][2]
                    point(main, .5 + .5 * x, .5 - .5 * y)
                else
                    point(main, .5 + INNER * (s - .5), .5 + INNER * (.5 - v))
                end
            end
            local r, g, b = U.rgb(h, s, v)
            local R8, G8, B8 = math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5)
            hex(string.format('#%02X%02X%02X', R8, G8, B8))
            local shown = {H = math.floor(h + .5) % 360, S = math.floor(s * 100 + .5), V = math.floor(v * 100 + .5), R = R8, G = G8, B = B8}
            for key, set in pairs(numbers) do set(shown[key]) end
        end
        local remember, dragging, picking
        local function changed()
            paint()
            if opts.on_change then opts.on_change(h, s, v) end
            if not dragging and not picking then remember() end
        end
        -- The exact numbers, as the game's sliders (drag, or type the number): hue 0-359, saturation
        -- and brightness 0-100, red green blue 0-255.
        local SLIDERS = {{'H', 'Hue', 359}, {'S', 'Saturation', 100}, {'V', 'Brightness', 100},
            {'R', 'Red', 255}, {'G', 'Green', 255}, {'B', 'Blue', 255}}
        local rows = {}
        for _, f in ipairs(SLIDERS) do
            local key, label, max = f[1], f[2], f[3]
            local row, set
            row, set = U.slider(column, {label = label, min = 0, max = max, step = 1, kind = 'int', value = 0, on_change = function(n)
                n = tonumber(n)
                if not n then return end
                if key == 'H' or key == 'S' or key == 'V' then
                    local nh, ns, nv = h, s, v
                    if key == 'H' then nh = n elseif key == 'S' then ns = n / 100 else nv = n / 100 end
                    if math.abs(nh - h) + math.abs(ns - s) + math.abs(nv - v) < 1e-3 then return end
                    h, s, v = nh, ns, nv
                else
                    local r, g, b = U.rgb(h, s, v)
                    local c = {R = math.floor(r * 255 + .5), G = math.floor(g * 255 + .5), B = math.floor(b * 255 + .5)}
                    if c[key] == n then return end
                    c[key] = n
                    local nh, ns, nv = hsv(c.R / 255, c.G / 255, c.B / 255)
                    -- (a grey keeps the hue it had)
                    if ns < 1e-6 then nh = h end
                    h, s, v = nh, ns, nv
                end
                changed()
            end})
            numbers[key] = set
            rows[#rows + 1] = P.row(row)
        end
        column:ForceLayoutPrepass()
        local wide = 0
        for _, row in ipairs(rows) do wide = math.max(wide, row.DescriptiveLabelText:GetDesiredSize().X) end
        if wide > 0 then P.WIDTH = math.ceil(wide / COLUMNS[1]) end
        -- A typed colour (#RRGGBB).
        local _, set = U.input(column, {hint = '#RRGGBB', tooltip = 'Type a colour as #RRGGBB', on_change = function(text)
            local r, g, b = tostring(text):match('^#?(%x%x)(%x%x)(%x%x)$')
            if not r then return end
            local nh, ns, nv = hsv(tonumber(r, 16) / 255, tonumber(g, 16) / 255, tonumber(b, 16) / 255)
            if math.abs(nh - h) + math.abs(ns - s) + math.abs(nv - v) < 1e-3 then return end
            h, s, v = nh, ns, nv; changed()
        end})
        hex = set
        -- (squares filled with the colour in a frame, as the game's own colour square, in rows that wrap:
        -- the game's tab buttons tinted showed a dark middle and the row was cut, user 11-20)
        local recent = I.native(column, 'WrapBox')
        -- (it wraps at the picker's fixed width, set before it is laid out: wrapping at the HEX field's width
        -- fed back - the row widened the panel, the field followed, the next row was wider, user 11-20)
        recent.WrapSize = P.WIDTH; recent.bExplicitWrapSize = true
        local fill
        -- A picker keeps one place in the recent colours while it is open: its colour now, first (each small
        -- change made a colour of its own, and the row changed only when the window opened again, user 11-20).
        local mine
        -- (the same colour as seen: by its RGB - a black of any hue or saturation is one black, user 11-20)
        local function key(c) local r, g, b = U.rgb(c[1], c[2], c[3]); return string.format('%02X%02X%02X', math.floor(r * 255 + .5), math.floor(g * 255 + .5), math.floor(b * 255 + .5)) end
        remember = function()
            local list = store.recent_colours
            local here = key({h, s, v})
            for i = #list, 1, -1 do
                local c = list[i]
                if c == mine or key(c) == here then table.remove(list, i) end
            end
            mine = {h, s, v}
            table.insert(list, 1, mine)
            while #list > keep() do table.remove(list) end
            save()
            fill()
        end
        fill = function()
        recent:ClearChildren()
        local seen, kept = {}, {}
        for _, c in ipairs(store.recent_colours) do
            if not seen[key(c)] then seen[key(c)] = true; kept[#kept + 1] = c end
        end
        store.recent_colours = kept
        while #store.recent_colours > keep() do table.remove(store.recent_colours) end
        for _, c in ipairs(store.recent_colours) do
            local size = I.native(recent, 'SizeBox')
            size:SetWidthOverride(SWATCH); size:SetHeightOverride(SWATCH)
            size.Slot:SetPadding({Left = 0, Top = 0, Right = 4, Bottom = 4})
            size:SetToolTipText(FText('A colour used before'))
            local frame = I.native(size, 'Border')
            frame:SetBrushColor({R = .55, G = .53, B = .6, A = 1})
            frame:SetPadding({Left = 2, Top = 2, Right = 2, Bottom = 2})
            local fill = I.native(frame, 'Border')
            local r, g, b = U.rgb(c[1], c[2], c[3])
            fill:SetBrushColor({R = r, G = g, B = b, A = 1})
            U.on_press(size, function()
                if not R.valid(size:GetParent()) then return end   -- (a square of the row as it was before)
                -- (a colour taken from the row only moves to its front: it is not this picker's own place,
                -- which a later change replaces - each one picked ate the one picked before, user 11-20)
                local list = store.recent_colours
                for i = #list, 1, -1 do if list[i] == c then table.remove(list, i) end end
                table.insert(list, 1, c)
                save()
                h, s, v = c[1], c[2], c[3]
                picking = true; R.finally(changed, function() picking = false end)
                fill()
            end, {area = true})
        end
        end
        fill()
        -- The colour from where the mouse is (region: for a ring, the ring or what is inside, from the press).
        local function follow(which, region)
            local x, y = at(which)
            if not x then return end
            if which == main and ringed then
                local dx, dy = (x - .5) * 2, (.5 - y) * 2
                if region == 'ring' then
                    h = (math.deg(math.atan(dy, dx)) + 360) % 360
                elseif kind == 'triangle' then
                    -- the corners' weights at the mouse, kept inside the triangle
                    local A, B, Cc = CORNERS[1], CORNERS[2], CORNERS[3]
                    local d = (B[2] - Cc[2]) * (A[1] - Cc[1]) + (Cc[1] - B[1]) * (A[2] - Cc[2])
                    local wh = ((B[2] - Cc[2]) * (dx - Cc[1]) + (Cc[1] - B[1]) * (dy - Cc[2])) / d
                    local ww = ((Cc[2] - A[2]) * (dx - Cc[1]) + (A[1] - Cc[1]) * (dy - Cc[2])) / d
                    wh, ww = math.max(0, wh), math.max(0, ww)
                    local wb = math.max(0, 1 - wh - ww)
                    local sum = wh + ww + wb
                    wh, ww = wh / sum, ww / sum
                    v = math.min(1, wh + ww)
                    s = v > 1e-6 and wh / (wh + ww) or 0
                else
                    local function clamp(t) return math.max(0, math.min(1, t)) end
                    s = clamp(.5 + dx / (2 * INNER)); v = clamp(.5 + dy / (2 * INNER))
                end
            elseif which == main then
                if kind == 'wheel' then
                    local dx, dy = x - .5, .5 - y
                    h = (math.deg(math.atan(dy, dx)) + 360) % 360
                    s = math.min(1, math.sqrt(dx * dx + dy * dy) / .5)
                else s, v = x, 1 - y end   -- (the picture: white at the left, the full colour at the right; it was read mirrored, user 11-20)
            else
                if kind == 'wheel' then v = 1 - y else h = y * 360 end
            end
            changed()
        end
        local function regionAt()
            if not ringed then return nil end
            local x, y = at(main)
            if not x then return nil end
            local d = math.sqrt(((x - .5) * 2) ^ 2 + ((.5 - y) * 2) ^ 2)
            return d >= (RING_IN + TRI) / 2 and 'ring' or 'inside'
        end
        -- A press on the picture (by the mouse's place on it: a box the engine does not hit-test): the
        -- colour follows the mouse until the button is let go.
        for _, which in ipairs({main, strip}) do
            U.on_press(which.box, function()
                local region = which == main and regionAt() or nil
                -- (the drag ends in one place, whatever ends it: the button let go, the picker gone or a
                -- failing step - audit 11-20, two of those left it on and recent colours stopped)
                local function drag()
                    local ok, err = true, nil
                    if R.valid(which.box) then ok, err = pcall(follow, which, region) end
                    if ok and R.valid(which.box) and R.native.key_down(LEFT) then return R.next_frame(drag) end
                    dragging = false
                    if R.valid(which.box) then remember() end
                    if not ok then error(err, 0) end
                end
                dragging = true
                drag()
            end, {area = true})
        end
        paint()
        return column, function(nh, ns, nv) h, s, v = nh or h, ns or s, nv or v; paint() end
    end
end
