-- The mods' rules, in one format and with one owner. A mod declares its rules; RulesKit keeps their
-- values, sends them to guests (Core's channel), saves them with the game's rules files (files.lua), keeps
-- them per game mode (a part of Core's memory) and gives them to rules codes; screens.lua and tabs.lua show
-- each rule where it belongs. Mods reach it as R.packages.RulesKit (K below).
--
--   K.declare(pkg, specs)         specs: a list of rules of one mod (its package id):
--       key, label, help (a tooltip), kind ('bool', 'number' or 'text'), initial;
--       numbers: min, max (what is accepted: only where a value outside means nothing; none for
--       no limit), sliderMin, sliderMax (the usual range the slider shows), step,
--       integer, infinite (the slider's top means "infinite", stored as 'infinite');
--       text: valid(value) -> whether a value is acceptable;
--       page: where it is shown ('general', 'hunters', 'witches', 'skill:<type>', 'powerup:<type>',
--       'tab' (the mod's own rules tab), 'none' (the mod shows it itself));
--       live: a change applies at once (others from the next match, or at once where the game
--       allows live rule editing);
--       setup: a choice of how the host sets the match up (a row of the Custom Match screen), not a
--       rule players pass around: rules files, codes and offers leave it out and keep it as it is,
--       and the Game Rules' resets leave it alone (user 11-21).
--   K.get(pkg, key)                the value in force (the host's; a guest's copy of the host's)
--   K.shown(pkg, key)              the value the rules screens show (the host's edits; a guest: the
--                                  host's, or their own rules in "My rules")
--   K.base(pkg, key)               the value a screen's row is compared with and reset to: the rule's
--                                  initial one; in "My rules" the host's
--   K.set(pkg, key, value)         a change from a rules screen (the host's, or a guest's own rules)
--   K.editable()                   whether the rules screens may change rules now
--   K.mine(on)                     a guest's view: their own rules (true) or the match's; without on: which it is
--   K.specs(pkg), K.packages(), K.on_change(fn(pkg, key)),
--   K.on_declare(fn(pkg, specs))   (also for mods declared before)
--   K.apply()                      the edited rules come into force (a hosted session's start and each match's do it)
--   K.reset(page)                  the rules the screens may change back to their base values: all, or
--                                  those shown on one page ('skill:<type>', 'powerup:<type>', ...)
--   K.sections(), K.load_sections(value, why)  every mod's rules as sections (pkg -> its changed values)
--                                  and back (a mod with no section: its defaults) - rules files and codes,
--                                  setup rules not among them; why: what loads them, for the log
return function(R, C, B)
    local declared = {}    -- pkg -> {list = specs, by = key -> spec}
    local order = {}       -- packages in declaration order
    local edited = {}      -- pkg -> key -> value (the host's)
    local active = {}      -- pkg -> key -> value in force (the host's)
    local remote = {}      -- pkg -> key -> value (a guest's copy of the host's active)
    local draft = {}       -- pkg -> key -> value (a guest's own rules, where they differ from the host's)
    local mine = false
    local listeners, declares = {}, {}

    local function host() return C.owns() end
    local function changed(pkg, key) for _, fn in ipairs(listeners) do fn(pkg, key) end end

    local function finite(n) return type(n) == 'number' and n == n and math.abs(n) < math.huge end
    -- Is a value acceptable for a rule?
    function B.valid(spec, value)
        if spec.kind == 'bool' then return type(value) == 'boolean' end
        if spec.kind == 'text' then return type(value) == 'string' and (not spec.valid or spec.valid(value)) end
        if spec.infinite and value == 'infinite' then return true end
        return finite(value) and (not spec.min or value >= spec.min) and (not spec.max or value <= spec.max)
            and (not spec.integer or value % 1 == 0)
    end
    -- A section (key -> value) kept to the rules a mod declared, each value acceptable.
    local function clean(pkg, section)
        local out = {}
        local d = declared[pkg]
        if type(section) ~= 'table' or not d then return out end
        for key, value in pairs(section) do
            local spec = d.by[key]
            if spec and B.valid(spec, value) and value ~= spec.initial then out[key] = value end
        end
        return out
    end
    local function value(map, pkg, key)
        local spec = assert(declared[pkg] and declared[pkg].by[key], 'no rule ' .. tostring(pkg) .. '.' .. tostring(key))
        local v = map[pkg] and map[pkg][key]
        if v == nil then return spec.initial end
        return v
    end

    -- The mods' rules in force that differ from their defaults, in the log as they change (host: applied;
    -- guest: as the host sent them) - user 11-20, a log has to say which rules a match ran with.
    local function inForce()
        local map, parts = host() and active or remote, {}
        for _, pkg in ipairs(order) do
            local keys = {}
            for key, v in pairs(map[pkg] or {}) do keys[#keys + 1] = key .. '=' .. tostring(type(v) == 'table' and R.json.encode(v) or v) end
            table.sort(keys)
            if #keys > 0 then parts[#parts + 1] = pkg .. ' {' .. table.concat(keys, ', ') .. '}' end
        end
        C.state('RulesKit', 'Mod rules in force', #parts > 0 and table.concat(parts, '; ') or 'all at their defaults')
    end
    local function publish()
        if host() and C.session().role == 'host' then inForce(); C.net.publish('ruleskit.rules', active) end
    end
    C.net.watch('ruleskit.rules', function(value)
        remote = {}
        for pkg, section in pairs(type(value) == 'table' and value or {}) do remote[pkg] = clean(pkg, section) end
        inForce()
        for pkg in pairs(declared) do changed(pkg) end
    end)

    function B.declare(pkg, specs)
        assert(type(pkg) == 'string' and not declared[pkg], 'rules declared twice: ' .. tostring(pkg))
        local d = {list = specs, by = {}}
        for _, spec in ipairs(specs) do
            assert(type(spec.key) == 'string' and spec.label and spec.kind and spec.initial ~= nil, 'a rule needs key, label, kind, initial')
            assert(B.valid(spec, spec.initial), 'a rule\'s initial value is not acceptable: ' .. pkg .. '.' .. spec.key)
            spec.page = spec.page or 'tab'
            d.by[spec.key] = spec
        end
        declared[pkg] = d
        order[#order + 1] = pkg
        edited[pkg], active[pkg] = {}, {}
        -- Kept per game mode (Core's memory: one set for every mode while Rules per mode is off).
        C.memory.register(pkg, {save = function() return B.section(pkg) end, load = function(section) B.load(pkg, section) end,
            shared = function() return not C.memory.rules_per_mode() end})
        for _, fn in ipairs(declares) do fn(pkg, specs) end
    end
    function B.on_declare(fn)
        declares[#declares + 1] = fn
        for _, pkg in ipairs(order) do fn(pkg, declared[pkg].list) end
    end

    function B.get(pkg, key) return value(host() and active or remote, pkg, key) end
    -- (live 27.12: "My rules" began at the defaults here and at the host's on the game's own pages: an offer
    -- of one change took the host's mod rules back to their defaults)
    function B.shown(pkg, key)
        if host() then return value(edited, pkg, key) end
        local own = mine and draft[pkg] and draft[pkg][key]
        if mine and own ~= nil then return own end
        return value(remote, pkg, key)
    end
    function B.base(pkg, key)
        if host() or not mine then return declared[pkg].by[key].initial end
        return value(remote, pkg, key)
    end
    local function own(pkg, key, v)
        if v == value(remote, pkg, key) then v = nil end
        draft[pkg] = draft[pkg] or {}
        draft[pkg][key] = v
    end
    function B.editable() return host() or mine end
    function B.mine(on)
        if on ~= nil then mine = on == true; for pkg in pairs(declared) do changed(pkg) end end
        return mine
    end
    -- In force at once: a live rule, or any rule where the game lets the host edit rules in play.
    local function liveNow(spec)
        if spec.live then return true end
        local s = C.session()
        return s.role == 'host' and R.valid(s.gm) and s.gm.IsLiveRuleEditingAllowed == true
    end
    function B.set(pkg, key, v)
        local spec = assert(declared[pkg] and declared[pkg].by[key], 'no rule ' .. pkg .. '.' .. key)
        assert(B.valid(spec, v), 'not an acceptable value for ' .. spec.label)
        if not host() then
            assert(mine, 'a guest changes only their own rules')
            own(pkg, key, v)
            changed(pkg, key)
            return
        end
        if v == spec.initial then v = nil end
        edited[pkg][key] = v
        if liveNow(spec) then active[pkg][key] = v; publish() end
        changed(pkg, key)
    end
    function B.apply()
        for pkg in pairs(declared) do
            active[pkg] = {}
            for k, v in pairs(edited[pkg]) do active[pkg][k] = v end
        end
        publish()
        for pkg in pairs(declared) do changed(pkg) end
    end
    -- A mod's rules as a section (non-initial values) and back: files, codes, memory. A guest's
    -- section is their own rules in "My rules", else the host's.
    function B.section(pkg)
        local out = {}
        for _, spec in ipairs(declared[pkg].list) do
            local v = B.shown(pkg, spec.key)
            if v ~= spec.initial then out[spec.key] = v end
        end
        return out
    end
    function B.load(pkg, section)
        if not declared[pkg] then return end
        if not host() then
            section = clean(pkg, section)
            for _, spec in ipairs(declared[pkg].list) do
                local v = section[spec.key]
                if v == nil then v = spec.initial end
                own(pkg, spec.key, v)
            end
            changed(pkg)
            return
        end
        edited[pkg] = clean(pkg, section)
        for key, spec in pairs(declared[pkg].by) do if liveNow(spec) then active[pkg][key] = edited[pkg][key] end end
        publish()
        changed(pkg)
    end
    -- (the setup rules stay out of what is passed around, and keep their values when it comes back)
    function B.sections()
        local out = {}
        for _, pkg in ipairs(order) do
            out[pkg] = B.section(pkg)
            for key in pairs(out[pkg]) do if declared[pkg].by[key].setup then out[pkg][key] = nil end end
        end
        return out
    end
    function B.load_sections(value, why)
        local with = {}
        for _, pkg in ipairs(order) do if value[pkg] then with[#with + 1] = pkg end end
        R.log('RulesKit', 'Mod rules loaded (%s): %s', tostring(why), #with > 0 and 'sections of '..table.concat(with, ', ')..', the others at their defaults' or 'every mod at its defaults')
        for _, pkg in ipairs(order) do
            local section, kept = {}, B.section(pkg)
            for key, v in pairs(type(value[pkg]) == 'table' and value[pkg] or {}) do
                local spec = declared[pkg].by[key]
                if spec and not spec.setup then section[key] = v end
            end
            for key, v in pairs(kept) do if declared[pkg].by[key].setup then section[key] = v end end
            B.load(pkg, section)
        end
    end
    function B.reset(page)
        if not B.editable() then return end
        for _, pkg in ipairs(order) do
            for _, spec in ipairs(declared[pkg].list) do
                if not spec.setup and (page == nil or spec.page == page) then B.set(pkg, spec.key, B.base(pkg, spec.key)) end
            end
        end
    end
    function B.specs(pkg) return declared[pkg] and declared[pkg].list or {} end
    function B.packages() return order end
    function B.on_change(fn) listeners[#listeners + 1] = fn end

    -- A hosted session starts with the edited rules (its team selection already plays by them),
    -- and so does each match; guests get them with each session and round.
    R.on('match_start', function() if host() then B.apply() end end)
    R.on('round_start', publish)
    local hosted
    C.on_session(function(s)
        if s.role == 'host' and s.world ~= hosted then hosted = s.world; B.apply() end
        if s.role == 'host' then publish() end
        if C.owns(s) then remote, draft, mine = {}, {}, false end
    end)
end
