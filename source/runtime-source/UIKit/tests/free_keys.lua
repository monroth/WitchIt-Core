-- A mod shortcut's default is no key the game itself uses where the shortcut works (TODO 295: Key help 5,
-- Explorer 7, Tools 9 and Marker labels 0 were Creative's Selection keys). Every R.key default in the mods'
-- sources (and Creative Tools' key table) is checked against the game's whole keyboard list: its input
-- settings (DefaultInput.ini: actions and axes) and the keys its Blueprints bind by name (InputKeyEvent:
-- B_CreativePlayerController, B_CreativeSpectator, B_PlayerController, the pawns, B_ImpostorPlayerController).
local everywhere = {}   -- (the input settings' keys and the engine's own: every mode has them)
for _, k in ipairs({'E', 'Q', 'C', 'Ctrl', 'V', 'SpaceBar', 'Escape', 'Tab', 'F', '1', '2', 'T', 'Y', 'Alt+J', 'F1',
    'Pause', 'BackSpace', 'Enter', 'Up', 'Down', 'Left', 'Right', 'Alt', 'Shift', 'W', 'A', 'S', 'D',
    'Tilde', 'Semicolon', 'F11', 'F12'}) do everywhere[k] = true end
local GAME = {
    -- Creative: the editor's keys by name (the number row is its Selection 1-0, Delete, F2-F5, R) and its camera's C / Ctrl
    creative = {'1', '2', '3', '4', '5', '6', '7', '8', '9', '0', 'Delete', 'F2', 'F3', 'F4', 'F5', 'R'},
    -- a match: the controller's and the pawns' keys by name (4, 5, F4, F5) and Imposturous' U
    match = {'4', '5', 'F4', 'F5', 'U'},
}
-- a Playtest: the match's keys, and the editor's controller is still the player's (its keys by name too)
GAME.playtest = {}
for _, place in ipairs({'creative', 'match'}) do for _, k in ipairs(GAME[place]) do table.insert(GAME.playtest, k) end end
for _, list in pairs(GAME) do for _, k in ipairs(list) do list[k] = true end end
-- Where a shortcut works: its place ids (R.key places, the runtime's one list). A match you host and a mode of a
-- mod (an id that is no place of the runtime's, e.g. P.D.ID) are matches; only the places the game's keys are known
-- for are checked.
local BASE = {menu = true, creative = true, playtest = true, match = true}
local function places(list)
    local out, seen = {}, {}
    for _, id in ipairs(list) do
        local place = BASE[id] and id or 'match'
        if GAME[place] and not seen[place] then seen[place] = true; out[#out + 1] = place end
    end
    table.sort(out)
    return out
end
-- The place ids written in a call's places = {...}: a quoted id, or a name (a mode's id).
local function written(braces)
    local out = {}
    for part in braces:sub(2, -2):gmatch('[^,]+') do out[#out + 1] = part:match("^%s*['\"]([^'\"]+)") or 'mode' end
    return out
end
-- Shared on purpose: Ctrl and Shift alone are held with a click as the game's own selection modifiers
-- (Creative Tools' frame and list selection). E (hold: single pieces) and F (go to) are Anium's keys since
-- his first version, also the game's Action and push-to-talk keys: kept (user 24.11 - Action is never used
-- where groups are picked).
local SHARED = {['anium.frame_select'] = 'Shift', ['anium.frame_add'] = 'Shift', ['anium.list_range'] = 'Shift',
    ['anium.list_add'] = 'Ctrl', ['anium.single_pick'] = 'E', ['anium.go_to'] = 'F'}
local found, bad = 0, {}
local taken = {}   -- place -> chord -> the mod shortcut whose default it is (two mods' defaults never share one)
local function check(id, chord, list)
    found = found + 1
    if SHARED[id] == chord then return end
    for _, place in ipairs(places(list)) do
        taken[place] = taken[place] or {}
        local other = taken[place][chord]
        if other and other ~= id then bad[#bad + 1] = id .. ' and ' .. other .. ' both ' .. chord .. ' (' .. place .. ')' end
        taken[place][chord] = id
    end
    for _, place in ipairs(places(list)) do
        if everywhere[chord] or GAME[place][chord] then bad[#bad + 1] = id .. ' ' .. chord .. ' (' .. place .. ')' end
    end
end
local files = io.popen('find candidate/runtime-source candidate/anium candidate/local-mods -name "*.lua" -not -path "*/tests/*" 2>/dev/null')
for path in files:lines() do
    local f = io.open(path, 'rb'); local text = f:read('a'); f:close()
    -- R.key('id', 'chord', fn, {... places = {...}})
    for id, chord in text:gmatch("R%.key%(%s*['\"]([^'\"]+)['\"]%s*,%s*['\"]([^'\"]+)['\"]") do
        local braces = assert(text:match("R%.key%(%s*['\"]" .. id:gsub('%p', '%%%0') .. ".-places%s*=%s*(%b{})"), id .. ': no places')
        check(id, chord, written(braces))
    end
    -- Creative Tools' table: action = { "chord", "label", ... } (its shortcuts work in Creative)
    if path:find('CreativeToolsPlus/Scripts/support.lua', 1, true) then
        for action, chord in text:gmatch('([%w_]+)%s*=%s*{%s*"([^"]+)"%s*,%s*"') do check('anium.' .. action, chord, {'creative'}) end
    end
end
files:close()
assert(found >= 15, 'the mods\' shortcuts were found (' .. found .. ')')
assert(#bad == 0, 'a mod shortcut\'s default is a key of the game\'s or of another shortcut where it works: ' .. table.concat(bad, ', '))
print('PASS free keys: ' .. found .. ' mod shortcuts, none on a key of the game\'s or of another shortcut')
