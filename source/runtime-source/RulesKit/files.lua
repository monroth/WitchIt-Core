-- The mods' rules saved with the game's own. Each native Save/Load rules file <name> has
-- RulesKit/rules/<name>.json beside it, with one section per mod that declared rules.
return function(R,C,B)
    local PAGE='/Game/UserInterface/Play/GameRules/WB_SaveLoadGameRules.WB_SaveLoadGameRules_C:'
    local hooks=C.scoped(function(s) return not s.is_vanilla_session and C.owns(s) end)
    local function path(name) return 'RulesKit/rules/'..(type(name)=='string' and name or name:ToString())..'.json' end
    R.prepare_directory('RulesKit/rules')
    hooks.post(PAGE..'OnSaved',function(_,name)
        -- A section of a mod that is not installed now stays for when it comes back.
        local value=C.files.read_json(path(name)) or {}
        for id,section in pairs(B.sections()) do value[id]=section end
        C.files.write_json(path(name),value)
    end)
    -- A rules file saved with no mods' rules beside it (the game's own, or saved before) leaves the mods'
    -- rules as they are (user 11-21: a host's Uncapped teams went back to off).
    hooks.post(PAGE..'SaveFileLoaded',function(_,name)
        local value=C.files.read_json(path(name))
        if not value then R.log('RulesKit','Rules file %s loaded: no mods\' rules saved with it - theirs stay',path(name));return end
        B.load_sections(value,'the rules file '..path(name))
    end)
    hooks.post(PAGE..'ResetRules',function() B.load_sections({},'the Game Rules\' reset') end)
end
