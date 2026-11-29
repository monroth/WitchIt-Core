-- The game's assets a mod uses (meshes, materials, classes, textures, sounds, effects): the one way to get one.
--   R.assets(paths)       the assets a mod draws with, said once as it starts: each is asked for at once
--   R.asset(path)         the asset if it is in memory, else nil - it never waits. One no mod said is asked for now
--                         (told once: it is there on a later call)
--   R.on_asset(path, fn)  fn(asset) once it is in memory (at once when it is), fn(nil, why) when the game has none;
--                         returns a cancel
-- Each asset is asked of the game once (the native part loads it in the background and keeps it). No ask reaches the
-- game while it loads a level: one made then goes when the level is in (a load asked for during a level's load
-- stopped the game - "Loading is stuck, flush will never finish", live VM2 22.11, twice). (Review R3 #3: four mods
-- each asked early their own way, beside loads that blocked.)
-- Returns level(loading): the runtime's world lifetime says when the game starts and ends loading a level.
return function(R)
    local records = {}   -- path -> {object = the asset, why = why there is none, done = the game answered, waiting = {fn}}
    local held = nil     -- while a level loads: the asks to send once it is in
    local function ask(path)
        local r = records[path]
        if r then return r end
        r = {waiting = {}}
        records[path] = r
        local function send()
            R.native.await_asset(path, function(object, why)
                r.object = R.valid(object)
                r.why = not r.object and tostring(why or 'not in the game') or nil
                r.done = true
                local waiting = r.waiting
                r.waiting = {}
                for _, fn in ipairs(waiting) do R.call(fn, r.object, r.why) end
            end)
        end
        if held then held[#held + 1] = send else send() end
        return r
    end
    function R.assets(paths) for _, path in ipairs(paths) do ask(path) end end
    function R.asset(path)
        local r = records[path]
        if not r then
            local resident = R.valid(StaticFindObject(path))   -- (the game's own, always in memory: a class of C++, an engine object)
            if resident then return resident end
            R.log('WitchItRuntime', 'Asked for %s only now (by %s, in %s): it comes in a while', path, R.owner() or 'Core', R.current_hook or 'no hook')
            r = ask(path)
        end
        return r.object and R.valid(r.object)
    end
    function R.on_asset(path, fn)
        local r = ask(path)
        if r.done then R.call(fn, r.object, r.why); return function() end end
        local entry = function(...) return fn(...) end   -- (its own: the same fn may wait twice)
        r.waiting[#r.waiting + 1] = entry
        return function()
            for i, other in ipairs(r.waiting) do if other == entry then table.remove(r.waiting, i); return end end
        end
    end
    return function(loading)
        if loading then held = held or {}; return end
        local asks = held or {}
        held = nil
        for _, send in ipairs(asks) do send() end
    end
end
