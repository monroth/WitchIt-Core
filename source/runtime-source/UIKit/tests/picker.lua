-- The colour picker: every shape builds; the mouse picks the colour where it points (the ring sets
-- the hue, the triangle saturation and brightness: its corners hue / white / black); a typed #RRGGBB
-- is taken.
local game = dofile('review-tests/reflection/game.lua')
local WIDGETS = {'/Script/UMG.Widget', '/Script/UMG.SizeBox', '/Script/UMG.Overlay', '/Script/UMG.Image', '/Script/UMG.CanvasPanel',
    '/Script/UMG.WrapBox', '/Script/UMG.VerticalBox', '/Script/UMG.HorizontalBox'}
local function widget()
    local w = {children = {}, Slot = {}}
    setmetatable(w.Slot, {__index = function() return function() end end})
    setmetatable(w, {__index = function(t, k)
        if k == 'GetParent' then return function() return rawget(t, 'parent') end end
        if k == 'IsVisible' then return function() return not rawget(t, 'hidden') end end
        if k == 'GetDesiredSize' then return function() return {X = 380, Y = 30} end end
        return function() end
    end})
    return game.stub(WIDGETS, w)
end
FText = FText or function(s) return s end
local mouse = {X = 0, Y = 0}
local inputs, frames = {}, {}
local settings = {recent_colours = {}}   -- (UI Kit's own settings)
local R = {codes={LEFT_MOUSE=1,RIGHT_MOUSE=2,SHIFT=16,CTRL=17,ALT=18,ENTER=13,ESCAPE=27,DELETE=46},picture = function() return {} end, settings = function(_, d) return settings end, options = function() end, save_settings = function() end,
    valid = function(x) return x end, next_frame = function(f) frames[#frames + 1] = f end,
    -- (a recent colour's square lies under the picture, small: not where the picture is pressed)
    native = {widget_rect = function(w) if w and w.parent and w.parent.kind == 'WrapBox' then return {left = 0, top = 400, right = 26, bottom = 426} end
        return {left = 0, top = 0, right = 180, bottom = 180} end,
        on_input = function(f) inputs[#inputs + 1] = f end, key_down = function() return false end}}
local C = {session = function() return {pc = {}} end}
local hexSet, hexChange
local fields, shown = {}, {}
local labels = {Hue = 'H', Saturation = 'S', Brightness = 'V', Red = 'R', Green = 'G', Blue = 'B'}
local U = {combo = function() return {} end, slider = function(_, o)
    local k = labels[o.label]; fields[k] = o.on_change
    local row = widget()
    row.InputField, row.DescriptiveLabelText = widget(), widget(); row.InputField.parent = widget()
    return row, function(v) shown[k] = tostring(v) end
end, input = function(_, o)
    fields[o.hint] = o.on_change
    if o.hint == '#RRGGBB' then hexChange = o.on_change end
    return widget(), function(t) shown[o.hint] = t; if o.hint == '#RRGGBB' then hexSet = t end end
end}
local I = {native = function(parent, kind) local w = widget(); w.parent = parent; w.kind = kind; return w end,
    object = function() return game.stub('/Script/UMG.WidgetLayoutLibrary', {GetMousePositionOnViewport = function() return mouse end}) end}
U.button = function() return widget() end
R.call = function(f, ...) return f(...) end
dofile('candidate/runtime-source/UIKit/mouse.lua')(R, C, U, I)   -- (the mods' one mouse service)
dofile('candidate/runtime-source/UIKit/picker.lua')(R, C, U, I)
local function near(a, b, e) return math.abs(a - b) < (e or 0.02) end
for _, shape in ipairs({'square', 'wheel', 'triangle', 'ringsquare'}) do
    settings.colour_shape = shape
    local got
    local box = U.colour(I.native(nil, 'Box'), {h = 0, s = 1, v = 1, on_change = function(h, s, v) got = {h, s, v} end})
    assert(box, shape .. ' builds')
    assert(hexSet == '#FF0000', shape .. ': the HEX field shows the colour, got ' .. tostring(hexSet))
    hexChange('#00FF00'); assert(got and near(got[1], 120, 0.5) and near(got[2], 1) and near(got[3], 1), shape .. ': a typed colour is taken')
end
-- the triangle: a press at the white corner gives white, at the black corner black, at the hue corner the full hue
settings.colour_shape = 'triangle'
local got
local box = U.colour(I.native(nil, 'Box'), {h = 0, s = 1, v = 1, on_change = function(h, s, v) got = {h, s, v} end})
local function press(x, y)
    mouse.X, mouse.Y = x, y
    for _, f in ipairs(inputs) do f(1) end
end
local hovered = true
local TRI = .74
local function at(px, py) return 90 + 90 * px, 90 - 90 * py end
-- (a press is found by the mouse's place on the picker, the newest picker first; pickers are kept
-- though the garbage collector runs: a weak table lost them, user 11-20)
local first = box
box = U.colour(I.native(nil, 'Box'), {h = 0, s = 1, v = 1, on_change = function(h, s, v) got = {h, s, v} end})
collectgarbage(); collectgarbage()
local wx, wy = at(TRI * math.cos(2 * math.pi / 3), TRI * math.sin(2 * math.pi / 3))
press(wx, wy); assert(got and near(got[3], 1, 0.05) and near(got[2], 0, 0.05), 'the white corner: white')
local bx, by = at(TRI * math.cos(4 * math.pi / 3), TRI * math.sin(4 * math.pi / 3))
press(bx, by); assert(near(got[3], 0, 0.05), 'the black corner: black')
local hx, hy = at(TRI, 0)
press(hx, hy); assert(near(got[2], 1, 0.05) and near(got[3], 1, 0.05), 'the hue corner: the full hue')
-- a picker not shown (its window closed, its section folded) takes no press
box.hidden, first.hidden = true, true; got = nil; press(hx, hy); assert(got == nil, 'a hidden picker takes no press'); box.hidden = nil
-- the ring: a press on it sets the hue by the angle (top = 90)
local rx, ry = at(0, 0.89)
press(rx, ry); assert(near(got[1], 90, 1.5), 'the ring at the top: hue 90, got ' .. got[1])
-- the exact numbers: shown for the colour, and a typed one is taken
settings.colour_shape = 'square'
local typed
U.colour(I.native(nil, 'Box'), {h = 0, s = 1, v = 1, on_change = function(h, s, v) typed = {h, s, v} end})
assert(shown.H == '0' and shown.S == '100' and shown.V == '100' and shown.R == '255' and shown.G == '0' and shown.B == '0', 'the numbers show the colour')
fields.H(240); assert(typed and near(typed[1], 240, .5) and shown.B == '255' and shown.R == '0', 'a typed hue')
fields.G(255); assert(near(typed[1], 180, .5) and shown.HEX == nil and hexSet == '#00FFFF', 'a typed green: blue + green = cyan')
fields.V(50); assert(near(typed[3], .5) and shown.G == '128', 'a typed brightness')
fields.S(100); assert(near(typed[2], 1), 'full saturation')
print('PASS colour picker: four shapes, ring and triangle by the mouse, typed #RRGGBB')
