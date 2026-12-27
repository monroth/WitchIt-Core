-- The colour window: a small button by a colour place opens it for that one colour, on the game's edit canvas right of
-- the panel the colour stands in, in that panel's look; its picker and strength set the colour; a colour changed in the
-- game shows in it; its button again, or its colour no longer shown, closes it; a mod with a window of its own gets the
-- places instead.
local game = dofile('review-tests/reflection/game.lua')
local UMG = '/Script/UMG.'
FText = FText or function(s) return s end
FName = FName or function(s) return s end
local classes, addresses = {}, 0
StaticFindObject = function(path) classes[path] = classes[path] or {path = path}; return classes[path] end
-- A widget of the game: its class, its parent, shown or not.
local function widget(kind, fields)
    addresses = addresses + 1
    local at = addresses
    local w = {}
    function w:IsA(c) return c == StaticFindObject(UMG .. kind) end
    function w:GetParent() return self.parent end
    function w:GetOuter() return nil end
    function w:IsVisible() return not self.hidden end
    function w:GetAddress() return at end
    for k, v in pairs(fields or {}) do w[k] = v end
    local parent, hidden = w.parent, w.hidden; w.parent, w.hidden = nil, nil
    game.stub(UMG .. kind, w)
    w.parent, w.hidden = parent, hidden
    return w
end
local made = {}
StaticConstructObject = function(class)
    local w = setmetatable({class = class}, {__index = function() return function() end end})
    made[#made + 1] = w
    return w
end
local removed = 0
local slots = {}
local canvas = widget('CanvasPanel', {GetOuter = function() return {GetOuter = function() end} end, AddChildToCanvas = function(_, w)
    local slot = {}
    for _, m in ipairs({'SetAnchors', 'SetAlignment', 'SetAutoSize'}) do slot[m] = function() end end
    function slot:SetPosition(p) self.at = p end
    game.stub(UMG .. 'CanvasPanelSlot', slot)
    slots[#slots + 1] = slot
    w.RemoveFromParent = function() removed = removed + 1; w.gone = true end
    return slot
end})
local edit = widget('Border', {parent = canvas, Background = {DrawAs = 1}, BrushColor = {R = 1, G = 1, B = 1, A = 1},
    ForceLayoutPrepass = function() end, GetDesiredSize = function() return {X = 600, Y = 900} end})
edit.Slot = game.stub(UMG .. 'CanvasPanelSlot', {GetAnchors = function() end, GetAlignment = function() end,
    GetPosition = function() return {X = 10, Y = 20} end, GetAutoSize = function() return true end})
local row = widget('HorizontalBox', {parent = edit})
local size = widget('SizeBox', {parent = row})
local square = widget('Widget', {parent = size})

local posts, frames, errors = {}, {}, {}
local R = {post = function(path, fn) posts[path] = fn end, next_frame = function(fn) frames[#frames + 1] = fn end,
    valid = function(x) if x ~= nil and not (type(x) == 'table' and rawget(x, 'gone')) then return x end end,
    call = function(fn, ...) return fn(...) end, log = function(_, fmt, ...) errors[#errors + 1] = string.format(fmt, ...) end,
    picture = function(path) return path end}
local function frame() local now = frames; frames = {}; for _, fn in ipairs(now) do fn() end end
-- UI Kit's controls as records (the picker has a test of its own).
local picker, slider, button, title
local U = {
    icon = function(parent, o) button = {parent = parent, o = o}; return button end,
    text = function(_, o) title = o.text; return {} end,
    under = function(w) return w ~= nil end,
    colour = function(_, o) picker = {o = o}; return {}, function(h, s, v) picker.shown = {h, s, v} end end,
    slider = function(_, o) slider = {o = o}; return {}, function(v) slider.shown = v end end,
    rgb = function(h, s, v) assert(h == 0); return v, v * (1 - s), v * (1 - s) end,   -- (reds alone here)
    hsv = function(r, g, b) local hi, lo = math.max(r, g, b), math.min(r, g, b); return 0, hi > 0 and (hi - lo) / hi or 0, hi end}
local I = {object = StaticFindObject, string = tostring, picker = {WIDTH = 405, row = function(row) return row end}}
dofile('candidate/runtime-source/UIKit/colour.lua')(R, {}, U, I)
local function near(a, b) return math.abs(a - b) < 1e-3 end

-- a plain colour
local now = {R = 1, G = 0, B = 0}
local plain = {widget = square, title = 'Cauldron colour', get = function() return now end, set = function(c) now = c end}
U.colour_place(plain)
assert(button and button.parent == row and button.o.tooltip == 'Any colour', 'the button stands in the row around the square')
local first = button; button = nil
U.colour_place(plain); assert(button == nil, 'one button a row')
assert(not U.over_colour(), 'no window, nothing under the mouse')
first.o.on_click()
assert(title == 'Cauldron colour' and #slots == 1 and slots[1].at.X == 618 and slots[1].at.Y == 20, 'it opens right of the panel, at its top')
assert(U.over_colour() and slider == nil, 'the mouse on it is its own; a plain colour has no strength')
picker.o.on_change(0, .5, .8)
assert(near(now.R, .8) and near(now.G, .4) and near(now.B, .4), 'a picked colour is set')
picker.shown = nil; U.colour_changed(square); assert(picker.shown == nil, 'its own change comes back: nothing to show')
now = {R = .5, G = 0, B = 0}; U.colour_changed(widget('Widget')); assert(picker.shown == nil, 'another square: not this colour')
U.colour_changed(square); assert(picker.shown and near(picker.shown[2], 1) and near(picker.shown[3], .5), 'a colour changed in the game is shown')
first.o.on_click(); assert(removed == 1 and not U.over_colour(), 'its button again closes it')
first.o.on_click(); U.close_colour(); assert(removed == 2 and not U.over_colour(), 'closed by another selection')
-- its colour no longer shown: closed when the game changes its panel
first.o.on_click()
local minimize = posts['/Game/Blueprints/Gamemodes/CreativeMode/PlacementAndEditUI/WB_PlaceAndEditUI.WB_PlaceAndEditUI_C:Minimize']
minimize(); frame(); assert(removed == 2 and U.over_colour(), 'still shown: it stays')
edit.hidden = true; minimize(); frame(); assert(removed == 3 and not U.over_colour(), 'the panel folded: it closes')
edit.hidden = nil

-- a colour that may be stronger: its shade and its strength apart, typed past the slider's end too
local light = {R = 2.5, G = 0, B = 0}
local row2 = widget('HorizontalBox', {parent = edit}); local square2 = widget('Widget', {parent = row2})
U.colour_place({widget = square2, title = 'Light colour', strength = {max = 5, label = 'Strength', scale = 1, fmt = '%.2f', step = .25},
    get = function() return light end, set = function(c) light = c end})
first.o.on_click(); button.o.on_click()
assert(title == 'Light colour' and removed == 4, 'another colour: the window opens for that one')
assert(near(slider.o.value, 2.5) and near(picker.o.v, .5) and slider.o.max == 5, 'its strength and its share of the most')
slider.o.on_change(8); assert(near(light.R, 8) and near(light.G, 0), 'a typed strength past the slider is taken')
assert(near(picker.shown[3], 1), 'the picker shows it as its most')
picker.o.on_change(0, .5, 1); assert(near(math.sqrt(light.R ^ 2 + light.G ^ 2 + light.B ^ 2), 8), 'another saturation keeps the strength')
picker.o.on_change(0, 0, .2)
assert(near(math.sqrt(light.R ^ 2 + light.G ^ 2 + light.B ^ 2), 1) and near(light.R, light.G) and near(slider.shown, 1), 'the picker\'s brightness is the strength')
light = {R = 3, G = 0, B = 0}; U.colour_changed(square2); assert(near(slider.shown, 3) and near(picker.shown[3], .6), 'the game\'s change shows in both')
U.close_colour()

-- a mod with a colour window of its own (the earlier Creative Tools): it gets the places, no second button
local got
U.on_colour_place(function(p) got = p end)
button = nil
local row3 = widget('HorizontalBox', {parent = edit}); local place3 = {widget = widget('Widget', {parent = row3})}
U.colour_place(place3); assert(got == place3 and button == nil, 'its places go to that mod')
assert(#errors == 0, errors[1])
print('PASS colour window: button, place, set, strength, sync, closing; a mod\'s own window instead')
