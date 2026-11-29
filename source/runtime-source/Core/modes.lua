-- The modes of mods (Fill a Pot+, Imposturous): a mod's own way to play one of the game's modes. A session's mode is
-- Core's to say (the role, what the server advertises, which mods its guests need), so the modes are declared here;
-- what a mode's maps hold and which maps its lists show are MapKit's (its modules and catalogue), apart from this.
--   C.modes.register(id, spec)   spec.selected(options): the match options choose this mode; spec.plays(session):
--                                this session plays it. The mod that registers it owns it; spec.name is its name.
--   C.modes.ids()                the registered modes, by id
--   C.modes.spec(id)             a mode's spec (nil: no such mode)
--   C.modes.chosen(options)      the mode the options choose (nil: the game's own)
--   C.modes.selected(id, options)  whether the options choose mode id
return function(R,C)
    local M,specs={},{}
    function M.register(id,spec)
        spec.package=R.owner('Core')
        spec.name=R.mod_name(spec.package)
        specs[id]=spec
    end
    function M.ids()
        local ids={};for id in pairs(specs) do ids[#ids+1]=id end
        table.sort(ids);return ids
    end
    function M.spec(id) return specs[id] end
    function M.selected(id,options) local spec=specs[id];return spec~=nil and spec.selected(options)==true end
    function M.chosen(options) for _,id in ipairs(M.ids()) do if specs[id].selected(options) then return id end end end
    return M
end
