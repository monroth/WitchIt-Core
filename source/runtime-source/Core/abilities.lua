-- Abilities (and power-ups) a match allows. The game sets four lists for each match (the game
-- state's AllowedHunterSkills / AllowedWitchSkills, the game mode's AllowedHunterPickups /
-- AllowedWitchPickups); the skill choice offers what they hold. Mods do not write them: they ask
-- here, and each machine's lists become the game's own plus what the mods asked for. Nothing asked:
-- nothing changes (Core changes nothing of the game by itself).
--   C.abilities.allow(owner, lists)  lists: {AllowedHunterSkills={class paths}, ...}, nil to stop
--   C.abilities.register(spec)       a mod's own ability: spec.class (path), spec.team ('hunter' or
--                                    'witch'), spec.name (text), spec.icon (a texture path),
--                                    spec.description (text), spec.base (the skill type whose rules
--                                    it starts from, e.g. 2 for the Hook; Core sets its default when not
--                                    given): allowed in every match, shown by the game with its name and
--                                    icon, with a rules page of its own (its own skill type in the game's
--                                    table of skill rules). The rules its class inherits from its parent
--                                    skill (listed, mana cost) are its own row's: the parent's settings
--                                    never reach it.
--                                    spec.kind = 'powerup': a power-up instead (spec.base: the power-up
--                                    type whose rules it starts from, default the Heal's 6; spec.enabled:
--                                    whether it drops, default true): allowed where power-ups drop, named
--                                    by the game when picked up, its own power-up type in the game's
--                                    table of power-up rules (the game drops only enabled types).
--   C.abilities.enable(class, on)   whether a registered power-up drops
--   C.abilities.type_of(class)      a registered ability's own skill (or power-up) type on this machine (rules
--                                    page: RulesKit's 'skill:<type>'). Not its identity: types are handed out
--                                    in the order the mods register their abilities, so nothing kept or shared
--                                    names an ability by its type - its class path does (Match Rules ++).
--   C.abilities.own(spec)           the rows of the game's skill rules a registered skill's own type drives
--                                    (lower-case names): listed, cooldown and, for a witch, mana cost. Its
--                                    inherited code reads every other row of its base by the parent's name,
--                                    so a copy of those in its own row would change nothing.
--   C.abilities.on_register(fn(spec, type))  each registered skill (also those registered before)
--   C.abilities.params(type)        the game's rules of a skill type now (its row of the game's table)
--   C.abilities.rules()             the registered skills' rules in force that the host set: {[class path] = {[row name] =
--                                    value}} (a match's list of the game does not hold them: below)
--   C.abilities.gate(fn)            fn(skill) -> false: that skill cannot activate now; nil: no say. Asked
--                                    wherever the game asks a skill whether it can activate (its use, its
--                                    slot's grey): any mod's false wins, no other answer undoes it.
--   C.abilities.shown(skill, ready)  a skill object a mod made itself to show in a skill slot of the HUD (no
--                                    player's skill, so the game's own answer means nothing for it): the slot
--                                    draws it ready when ready(skill) is true; ready nil forgets it. A gate's
--                                    false still wins. Forgotten at a world's end.
--   C.abilities.in_garlic(class, fn)  fn(skill) -> true: a skill of that registered witch class may be used
--                                    in garlic now - the game's own answer without its garlic term (cooldown,
--                                    listed, mana and the rest stay the game's; a gate's false still wins).
return function(R, C)
    local A = {}
    local LISTS = {AllowedHunterSkills = 'gs', AllowedWitchSkills = 'gs', AllowedHunterPickups = 'gm', AllowedWitchPickups = 'gm'}
    -- Skills and power-ups: where the game keeps their rules (a table remade on each rules change) and lists.
    -- types: the free numbers of the game's type (a byte). The game sends its lists of rules to the guests with a rule's
    -- type in as few bits as its enum needs (E_SkillRuleType: 0-15 and E_MAX 16 - 5 bits, 0-31; E_PowerupRuleType:
    -- 0-8 and E_MAX 9 - 4 bits, 0-15). A larger number reaches a guest cut down to another type, which its game
    -- does not have: live 11-22 every guest of a host with rules for these abilities crashed on joining. So the skills'
    -- rules leave the game's list before it is sent and go by Core (below), and their types have the whole byte; the
    -- power-ups' (no rules page of the game sets one) keep to the 4 bits.
    -- own: the rows of its base its own type drives (a skill's cooldown is read by its type - GetSkillCooldown of
    -- its SkillOverrideType -, listed and mana cost are set from its own row below; the rest by the parent's name).
    local KINDS = {
        skill = {subsystem = C.subsystem_paths.skills, map = 'Skills', remake = 'InitializeDefaultSkills', base = 2,
            list = {hunter = 'AllowedHunterSkills', witch = 'AllowedWitchSkills'}, types = {17, 254},
            own = {hunter = {'islisted', 'cooldown'}, witch = {'islisted', 'cooldown', 'activationmanacost'}}},
        powerup = {subsystem = C.subsystem_paths.powerups, map = 'PowerupParameters', remake = 'InitializeDefaultPowerups', base = 6,
            list = {hunter = 'AllowedHunterPickups', witch = 'AllowedWitchPickups'}, types = {10, 15}},
    }
    local function kind_of(spec) return KINDS[spec.kind or 'skill'] end
    local asked = {}       -- owner -> lists
    local abilities = {}   -- class path -> spec
    local registered = {}  -- fn(spec, type), for each ability registered
    local changed = {}     -- the host's: the registered skills' rules in force that it set (A.rules)
    local given = nil      -- a guest's: those its host sent (its rows start from them)
    local native = nil     -- the game's own lists of this match: {state = address, lists = {key = {objects}}}

    -- (the class that has the lists: a guest's game, still on its menu's game state while it joins, has none of them -
    -- live 11-22 Core stopped working there; a guest's game has no game mode at all)
    local OWNERS = {gs = '/Game/Blueprints/Core/B_GameState.B_GameState_C', gm = '/Game/Blueprints/Core/B_GameMode.B_GameMode_C'}
    local function holder(session, key)
        local h = R.valid(session[LISTS[key]])
        if h and h:IsA(StaticFindObject(OWNERS[LISTS[key]])) then return h end
    end
    -- A class not in memory yet is left out until it is; then the lists are set again.
    local waiting = {}
    local function class_of(path)
        local class = R.asset(path)
        if not class and not waiting[path] then
            waiting[path] = true
            R.on_asset(path, function(loaded, why)
                if loaded then waiting[path] = nil; A.apply() else R.log('Core', 'Allowed class %s not loaded: %s', path, tostring(why)) end
            end)
        end
        return class
    end
    -- (a vanilla session is the game's own: its lists are never touched, so a player without mods
    -- never gets a class only a mod has; the session's vanilla flag says which - audit 11-20)
    -- (every player's own game: the game does not send these lists, each machine makes its own from the rules - live
    -- 11-21 a guest had only the game's; a guest's game has no game mode, so its pick-up lists stay the host's alone)
    local function applies(s) return (s.role == 'host' or s.role == 'client') and not s.is_vanilla_session and holder(s, 'AllowedHunterSkills') ~= nil end

    -- The player's own choice (the game keeps it by class name in its skin selection save - the game instance's
    -- SkinSlots, SelectedWitchMovementSkill and the like - and puts it in the slots without asking whether the match
    -- allows it: live 29.11 the spells of Example mod, left out by Match mods, stood chosen on the host and its guest).
    -- A registered ability the session does not offer is taken out of the choice while the session lasts - the slot
    -- gets the game's default - and put back after it.
    local SLOTS = {witch = {'SelectedWitchMovementSkill', 'SelectedWitchUtilitySkill', 'SelectedWitchObjectiveMovementSkill',
        'SelectedWitchObjectiveUtilitySkill'}, hunter = {'SelectedHunterMovementSkill', 'SelectedHunterUtilitySkill',
        'SelectedHunterObjectiveMovementSkill', 'SelectedHunterObjectiveUtilitySkill'}}
    local SAVE = '/Game/Blueprints/Skins/SkinSelection/B_SkinSelection.Default__B_SkinSelection_C'
    local taken = {}   -- slot field -> the class name taken out of it
    local function choices(s, offered)   -- offered: team -> {class name = true}; nil outside a session
        local slots = s.gi and R.valid(s.gi.SkinSlots)
        if not slots then return end
        local mods = {}
        for path in pairs(abilities) do mods[path:match('%.([^.]+)$') or path] = true end
        if next(mods) == nil and next(taken) == nil then return end
        local defaults = R.valid(StaticFindObject(SAVE))
        for team, fields in pairs(SLOTS) do
            for _, field in ipairs(fields) do
                local name = R.text(slots[field])
                if offered and mods[name] and not offered[team][name] and defaults then
                    taken[field] = name
                    slots[field] = R.text(defaults[field])
                    R.log('Core', 'Chosen %s %s: not in this session - the game\'s %s for now', team, name, R.text(defaults[field]))
                elseif not offered and taken[field] then
                    if defaults and name == R.text(defaults[field]) then slots[field] = taken[field] end
                    R.log('Core', 'Chosen %s %s: back after the session', team, taken[field])
                    taken[field] = nil
                end
            end
        end
    end
    -- (the registered abilities among the lists, by class name: a choice names only those the save keeps)
    local function offered_by(lists)
        local out = {witch = {}, hunter = {}}
        for path, spec in pairs(abilities) do
            local class, key = kind_of(spec) == KINDS.skill and R.asset(path), kind_of(spec).list[spec.team]
            for _, have in ipairs(class and lists[key] or {}) do
                if have:GetAddress() == class:GetAddress() then out[spec.team][path:match('%.([^.]+)$') or path] = true end
            end
        end
        return out
    end

    -- What this machine's lists hold now: the game's own (kept from before the first change of this
    -- match) and every class asked for, each once.
    function A.apply()
        local s = C.session()
        if not applies(s) then
            C.state('Core', 'Abilities lists', 'left as the game made them - ' .. (s.role == 'offline' and 'not in a match' or s.is_vanilla_session and 'vanilla session' or 'no game state yet'))
            if next(abilities) == nil and next(taken) == nil then return end
            if s.role == 'offline' then choices(s, nil)
            elseif holder(s, 'AllowedHunterSkills') and holder(s, 'AllowedWitchSkills') then
                choices(s, offered_by({AllowedHunterSkills = R.values(holder(s, 'AllowedHunterSkills').AllowedHunterSkills),
                    AllowedWitchSkills = R.values(holder(s, 'AllowedWitchSkills').AllowedWitchSkills)}))
            end
            return
        end
        local any = next(asked) ~= nil or next(abilities) ~= nil
        local state = s.gs:GetAddress()
        if not native or native.state ~= state then
            if not any then C.state('Core', 'Abilities lists', 'left as the game made them - no mod asked for any'); return end
            native = {state = state, lists = {}}
            for key in pairs(LISTS) do local h = holder(s, key); native.lists[key] = h and R.values(h[key]) or {} end
        end
        C.state('Core', 'Abilities lists', 'set by the mods')
        local wanted = {}
        for key in pairs(LISTS) do wanted[key] = {} end
        local function add(key, class)
            if not class then return end
            for _, have in ipairs(wanted[key]) do if have:GetAddress() == class:GetAddress() then return end end
            wanted[key][#wanted[key] + 1] = class
        end
        for key, objects in pairs(native.lists) do for _, class in ipairs(objects) do add(key, class) end end
        for _, lists in pairs(asked) do
            for key, paths in pairs(lists) do
                assert(LISTS[key], 'not an allowed list: ' .. tostring(key))
                for _, path in ipairs(paths) do add(key, class_of(path)) end
            end
        end
        -- (a registered ability of a mod this session does not have - its host's Match mods left it out, or the host
        -- has it not: live VM2 24.11 the Mana Shield was offered and cast nothing - is not offered)
        for path, spec in pairs(abilities) do
            if C.session_of(spec.owner).mode ~= 'vanilla' then add(kind_of(spec).list[spec.team], class_of(path)) end
        end
        for key in pairs(LISTS) do
            local h = holder(s, key)
            if h then
                local array = h[key]
                array:Empty()
                for i, class in ipairs(wanted[key]) do array[i] = class end
            end
        end
        choices(s, offered_by(wanted))
        s.gs:SkillsUpdated()
    end

    function A.allow(owner, lists)
        asked[owner] = lists
        A.apply()
    end

    -- An ability's own type, among its kind's free types (above): the next free one as it registers. The same on
    -- every machine of a session: they run the same mods (Core requires it), which register in the same order - and
    -- the type never leaves the session (kept and shared rules name an ability by its class path). A kind has room
    -- for as many abilities as it has free types.
    local types, used = {}, {}   -- class path -> type; kind -> how many of its types are given
    local function allocate(spec)
        local k = kind_of(spec)
        local t = k.types[1] + (used[k] or 0)
        assert(t <= k.types[2], ('no free %s type left for %s: the game has room for %d mods\' %ss'):format(spec.kind or 'skill',
            spec.class, k.types[2] - k.types[1] + 1, spec.kind or 'skill'))
        used[k] = (used[k] or 0) + 1
        types[spec.class] = t
    end
    function A.type_of(path) return assert(types[path], 'not a registered ability: ' .. tostring(path)) end
    function A.own(spec) return KINDS.skill.own[spec.team] end
    -- The game's tables of rules (the skill parameters subsystem's Skills, the power-up parameters
    -- subsystem's PowerupParameters: type -> parameters; each made again on every rules change) get a
    -- row for each registered ability: a copy of its base's parameters, its own class, name, tooltip.
    local function row(subsystem, map, kind)
        local found
        subsystem[map]:ForEach(function(k, v) if k:get() == kind then found = v:get() end end)
        return R.valid(found)
    end
    local function add_row(subsystem, spec, class)
        local k = kind_of(spec)
        local base = row(subsystem, k.map, spec.base)
        if not base then R.log('Core', 'Ability %s: no type %s to start from', spec.class, tostring(spec.base)); return end
        local params = StaticConstructObject(base:GetClass(), subsystem)
        -- (every property copies - live VM2 11-22: none refused for the six base types; the pcall that hid them is gone)
        base:GetClass():ForEachProperty(function(p)
            local name = p:GetFName():ToString()
            params[name] = base[name]
        end)
        if k == KINDS.powerup then
            params.IsEnabled = spec.enabled ~= false
            params.IsHunterPowerup = spec.team == 'hunter'
            if spec.name then params.Name = FText(spec.name) end
            if spec.description then params.Tooltip = FText(spec.description) end
            if spec.icon and spec.icon:match('%.png$') then params.Icon = R.picture(spec.icon) end
        else
            params.SkillClass = class
            params.IsListed = true
            if spec.description then params.ToolTip = FText(spec.description) end
            for name, value in pairs(given and given[spec.class] or {}) do params[name] = value end
        end
        subsystem[k.map]:Add(types[spec.class], params)
    end
    function A.params(kind) return row(C.subsystem('skills'), 'Skills', kind) end
    function A.on_register(fn)
        registered[#registered + 1] = fn
        for _, spec in pairs(abilities) do if kind_of(spec) == KINDS.skill then fn(spec, types[spec.class]) end end
    end
    local function subsystem_of(k) return R.valid(FindFirstOf(k.subsystem:match('%.([^.]+)$'))) end
    local function rows(k)
        local subsystem = subsystem_of(k)
        if not subsystem then return end
        for path, spec in pairs(abilities) do
            local class = kind_of(spec) == k and R.valid(StaticFindObject(path))
            if class then add_row(subsystem, spec, class) end
        end
    end
    for _, k in pairs(KINDS) do R.post(k.subsystem .. ':' .. k.remake, function() rows(k) end) end
    -- The rules of the registered skills from the host to its guests. The game keeps a match's changed skill rules in the
    -- game state's SkillRules, applies that list and sends it - with a mod's type cut down (above). So once the host's own
    -- game has applied it (its OnRep_SkillRules, before anything is sent), the rules of types the game does not have
    -- leave the list, and those of the abilities here go by Core, named by their class path: a guest's rows start
    -- from them, and its game applies its rules again.
    local STATE, RULES = OWNERS.gs, '/Game/Blueprints/Match/GameRules/B_GameRules.B_GameRules_C'
    local TYPE, PARAMS, LAST = 'SkillType_2_5808B66B468AC4EC8E4F7096273ED505', 'SkillParameters_6_41DDEB6C424E37EF4C61239795AF12B0', 15
    function A.rules() return given or changed end
    R.post(STATE .. ':OnRep_SkillRules', function(gs)
        if not gs:HasAuthority() then return end
        local paths, own, others, now = {}, {}, 0, {}
        for path, spec in pairs(abilities) do if kind_of(spec) == KINDS.skill then paths[types[path]] = path end end
        for _, rule in ipairs(R.values(gs.SkillRules)) do
            local kind = rule[TYPE]
            local path = paths[kind]
            if kind <= LAST then own[#own + 1] = rule else others = others + 1 end
            local params = path and A.params(kind)
            if params then
                now[path] = {}
                for _, param in ipairs(R.values(rule[PARAMS])) do
                    local name = R.text(param.Name)
                    local value = params[name]
                    if type(value) == 'number' or type(value) == 'boolean' then now[path][name] = value end
                end
            end
        end
        if others > 0 then
            local list = StaticFindObject('/Script/Engine.Default__GameplayStatics'):SpawnObject(StaticFindObject(RULES), gs)
            for _, rule in ipairs(own) do list:AddSkillRule(rule) end
            gs.SkillRules = list.SkillRules
        end
        if next(now) == nil and next(changed) == nil then return end
        changed = now
        C.net.publish('core.skill_rules', now)
    end)
    C.net.watch('core.skill_rules', function(value)
        local s = C.session()
        if not C.guest(s) or type(value) ~= 'table' then return end
        given = value
        C.state('Core', 'Mods\' skill rules', 'the host\'s are in force')
        s.gs:OnRep_SkillRules()
    end)

    -- Whether an ability's rules differ from its defaults (the rules pages light its tile so). The game compares a row
    -- with its parameters class's defaults as whole objects: a registered ability's row never equalled them (live VM2
    -- 24.11: every field of the Mana Shield's row equal to its defaults but its own class, name and tooltip, and the
    -- game said "changed"), and every added tile was lit with every rule at its default (user 11-21: the added ones
    -- "light up badly"). Its rules are its fields but those: each compared with its base's default.
    local IDENTITY = {SkillClass = true, ToolTip = true, Name = true, Tooltip = true, Icon = true, IsHunterPowerup = true}
    -- A field's value as text by its kind (live VM2 24.11: a parent's field had no ToString - UE4SS gives a stand-in,
    -- not nil); a kind not here (a struct) has no plain value to compare and is not one of these rules.
    local KIND = {
        TextProperty = function(v) return v:ToString() end,
        StrProperty = tostring, NameProperty = function(v) return v:ToString() end,
        ObjectProperty = function(v) return v:IsValid() and v:GetFullName() or 'none' end,
        ClassProperty = function(v) return v:IsValid() and v:GetFullName() or 'none' end,
        BoolProperty = tostring, FloatProperty = tostring, DoubleProperty = tostring, IntProperty = tostring,
        ByteProperty = tostring, EnumProperty = tostring, UInt32Property = tostring, Int64Property = tostring,
    }
    local function registered_type(k, kind)
        for path, spec in pairs(abilities) do if kind_of(spec) == k and types[path] == kind then return true end end
    end
    for k, fn in pairs({[KINDS.skill] = 'IsSkillUsingRules', [KINDS.powerup] = 'IsPowerupUsingRules'}) do
        R.post(k.subsystem .. ':' .. fn, function(subsystem, kind, out)
            if not registered_type(k, kind) then return end
            local params = row(subsystem, k.map, kind)
            if not params then return end
            local defaults, changed = params:GetClass():GetCDO(), false
            -- (its class and every parent: a class lists only its own fields - live VM2 24.11, IsListed is the base's)
            local class = params:GetClass()
            while R.valid(class) do
                class:ForEachProperty(function(p)
                    local name, text = p:GetFName():ToString(), KIND[p:GetClass():GetFName():ToString()]
                    if text and not IDENTITY[name] and text(params[name]) ~= text(defaults[name]) then changed = true end
                end)
                class = class:GetSuperStruct()
            end
            out:set(changed)
        end)
    end

    function A.enable(path, on)
        local spec = abilities[path]
        assert(spec and spec.kind == 'powerup', 'not a registered power-up: ' .. tostring(path))
        spec.enabled = on
        local subsystem = subsystem_of(KINDS.powerup)
        local params = subsystem and row(subsystem, 'PowerupParameters', types[path])
        if params then params.IsEnabled = on end
    end

    -- A skill's class runs the rules code it inherits (InitializeRules, again on each rules change),
    -- which reads its parent's row by name: listed and mana cost would be the parent's (a host who
    -- unlists the Hook would disable the Nitro Hook too). Right after it they are its own row's.
    -- (the nearest class up the chain that has the function: an empty child has none of its own; one hook
    -- for each such function, for every ability that inherits it)
    local inherits = {}   -- InitializeRules path -> the specs of the abilities that run it
    local function own_rules(spec)
        local parent, fn = StaticFindObject(spec.class), nil
        repeat
            parent = parent:GetSuperStruct()
            fn = parent:GetFullName():match('^%S+ (.+)$') .. ':InitializeRules'
        until R.valid(StaticFindObject(fn))
        if inherits[fn] then table.insert(inherits[fn], spec); return end
        inherits[fn] = {spec}
        R.post(fn, function(skill)
            for _, s in ipairs(inherits[fn]) do
                if skill:IsA(StaticFindObject(s.class)) then
                    local params = row(C.subsystem('skills', skill), 'Skills', types[s.class])
                    skill.SkillIsListed = params.IsListed
                    if s.team == 'witch' then   -- (a witch skill's mana cost, sent to its owner as the game does)
                        skill.ActivationManaCost = params.ActivationManaCost
                        StaticFindObject('/Script/Engine.Default__NetPushModelHelpers'):MarkPropertyDirtyFromRepIndex(skill, 2, FName('ActivationManaCost'))
                    end
                    return
                end
            end
        end)
    end

    -- The game shows a skill's name and icon from its class defaults; a power-up's name when picked up.
    local function label(spec, class)
        local cdo = class:GetCDO()
        if kind_of(spec) == KINDS.powerup then
            cdo.PowerupRuleType = types[spec.class]
            cdo.RelevantToTeam = spec.team == 'witch' and 0 or 1
            if spec.name then cdo.Name = FText(spec.name) end
            return
        end
        cdo.SkillType = types[spec.class]
        cdo.SkillOverrideType = types[spec.class]
        if spec.name then cdo.SkillName = FText(spec.name) end
        if spec.icon and spec.icon:match('%.png$') then
            cdo.SkillIcon = R.picture(spec.icon)   -- (a PNG file of the mod)
        elseif spec.icon then
            R.on_asset(spec.icon, function(texture, why)
                if texture then cdo.SkillIcon = texture else R.log('Core', 'Ability icon %s not loaded: %s', spec.icon, tostring(why)) end
            end)
        end
    end
    function A.register(spec)
        assert(type(spec.class) == 'string' and (spec.team == 'hunter' or spec.team == 'witch') and KINDS[spec.kind or 'skill'],
            'an ability needs its class path, team and kind')
        assert(not abilities[spec.class], 'registered twice: ' .. spec.class)
        spec.base = spec.base or kind_of(spec).base
        spec.owner = R.owner('Core')
        allocate(spec)
        abilities[spec.class] = spec
        if kind_of(spec) == KINDS.skill then for _, fn in ipairs(registered) do fn(spec, types[spec.class]) end end
        -- (its class may load later: once it is there it gets its name and the lists are set again)
        R.on_asset(spec.class, function(class, why)
            if not class then R.log('Core', 'Ability %s not loaded: %s', spec.class, tostring(why)); return end
            label(spec, class)
            if kind_of(spec) == KINDS.skill then own_rules(spec) end
            rows(kind_of(spec))
            A.apply()
        end)
    end

    -- The game's window to choose a skill has room for its own two rows of tiles and its Back button: its list is let
    -- grow to all its rows, so a third row pushed the button out and a fourth lay over the window's edge (live VM2
    -- 24.12, a witch with 13 tiles). With more rows than its own the window is higher, up to three rows and the top of
    -- the fourth, and the list keeps to what the window leaves it: the rest scrolls - the wheel, its bar (as the game's
    -- other lists have it), a gamepad's focus.
    local COLUMNS, OWN_ROWS = 4, 2
    R.post('/Game/UserInterface/Skills/WB_SkillListPopup.WB_SkillListPopup_C:RefreshSkillList', function(popup)
        local tiles = popup.SkillListWrap
        local rows = math.ceil(tiles:GetChildrenCount() / COLUMNS)
        if rows <= OWN_ROWS then return end
        local list = tiles:GetParent()
        local column = list:GetParent()   -- (the title, the list, the buttons)
        list.Slot:SetSize({Value = 1, SizeRule = 1})
        column:GetChildAt(column:GetChildrenCount() - 1).Slot:SetSize({Value = 1, SizeRule = 0})
        local window = column:GetParent():GetParent().Slot
        window:SetSize({X = window:GetSize().X, Y = rows == 3 and 704 or 740})
        list:SetScrollWhenFocusChanges(2)
        for _, box in ipairs(FindAllOf('ScrollBox') or {}) do
            if R.valid(box.WidgetBarStyle.NormalThumbImage.ResourceObject) then list.WidgetBarStyle = box.WidgetBarStyle; break end
        end
    end)

    -- Whether a skill can activate: the game's answer (its CanActivate, each override the game has), then the mods'
    -- gates - one answer, where any "no" wins (PLAN rule 3: one owner of a shared game place; user 11-22, review A9:
    -- one mod's "yes" undid another's "no"). A skill object a mod shows in a slot (A.shown) is ready by the mod's word.
    local BP = '/Game/Blueprints/Skills/'
    local CAN = {'B_BaseSkill.B_BaseSkill_C', 'Witch/B_BaseWitchSkill.B_BaseWitchSkill_C', 'Hunter/B_BaseHunterSkill.B_BaseHunterSkill_C',
        'Hunter/PowerBall/B_PowerBallSkill.B_PowerBallSkill_C', 'Hunter/Potato/B_PotatoSkill.B_PotatoSkill_C',
        'Hunter/Melee/B_MeleeSkill.B_MeleeSkill_C', 'Witch/Possess/B_PossessSkill.B_PossessSkill_C', 'Witch/Eye/B_FlyingEyeSkill.B_FlyingEyeSkill_C'}
    local gates, shown = {}, {}   -- fn(skill); skill object address -> ready(skill)
    function A.gate(fn) gates[#gates + 1] = fn end
    function A.shown(skill, ready) shown[skill:GetAddress()] = ready end
    local function answer(skill)
        for _, fn in ipairs(gates) do if fn(skill) == false then return false end end
        local ready = next(shown) and shown[skill:GetAddress()]
        if ready then return ready(skill) == true end
    end
    for _, path in ipairs(CAN) do R.post(BP .. path .. ':CanActivate', answer) end
    -- In garlic: the game's own answer is asked without the garlic term - her garlic count is 0 for that question
    -- only (the game's CanActivate reads it through GetOwnerIsDispel, a pure ask: nothing else happens meanwhile).
    local garlic, held = {}, nil   -- class path -> fn; the owner whose count is held during the ask
    function A.in_garlic(path, fn)
        assert(abilities[path] and abilities[path].team == 'witch', 'not a registered witch skill: ' .. tostring(path))
        garlic[path] = fn
    end
    local WITCH_CAN = BP .. 'Witch/B_BaseWitchSkill.B_BaseWitchSkill_C:CanActivate'
    R.pre(WITCH_CAN, function(skill)
        if not next(garlic) then return end
        local owner = R.valid(skill:GetOwner())
        if not owner or (owner.DispelDebuff or 0) <= 0 then return end
        for path, fn in pairs(garlic) do
            if skill:IsA(StaticFindObject(path)) and fn(skill) == true then
                held = {owner = owner, count = owner.DispelDebuff}
                owner.DispelDebuff = 0
                return
            end
        end
    end)
    R.post(WITCH_CAN, function()
        if held then held.owner.DispelDebuff, held = held.count, nil end
    end)

    -- The game sets its lists for each match: they are set again at its start and each round's.
    R.on('match_start', function() A.apply() end)
    R.on('round_start', function() A.apply() end)
    R.on('world_end', function() native, shown, changed, given = nil, {}, {}, nil end)
    -- (each change of session: the choice is corrected in a session and put back outside one)
    C.on_session(function() if next(abilities) ~= nil or next(taken) ~= nil then A.apply() end end)
    return A
end
