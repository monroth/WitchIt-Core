-- Small facts of the game every mod needs, in one place.
--   C.subsystem(name, context)        a world subsystem of the game by name: 'match' (match rules),
--                                     'skills' (abilities' rules), 'powerups', 'mods' (game modifiers);
--                                     context: an object of the world (the session's world by default)
--   C.replicate(object, field, value, rep)  set a replicated property so every client gets it now
--                                     (push model: marked dirty by its replication index); value nil
--                                     keeps the current value (only marks it)
--   C.creative(options)               whether match options host Creative
--   C.CREATIVE_PC, C.CREATIVE_GS      the Creative player controller's and game state's class paths (one place for every kit)
--   C.HOST_WIDGET, C.PIXEL_FONT       the blank game widget the kits draw on, and the game's pixel font
--   C.starts(team)                    the map's start blocks of 'hunter' or 'witch' (not the editor's aiming preview);
--                                     a witch's also the game's own witch starts of its level
--   C.skill_class(team,name), C.pickup_class(team,name)  an ability's or power-up's class path ('Hunter'/'Witch')
return function(R, C)
    C.HOST_WIDGET = '/Game/UserInterface/Information/WB_EarlyVersionWatermark.WB_EarlyVersionWatermark_C'
    C.PIXEL_FONT = '/Game/UserInterface/Fonts/PixelFont.PixelFont'
    C.CREATIVE_PC = '/Game/Blueprints/Gamemodes/CreativeMode/B_CreativePlayerController.B_CreativePlayerController_C'
    C.CREATIVE_GS = '/Game/Blueprints/Gamemodes/CreativeMode/B_CreativeGameState.B_CreativeGameState_C'
    -- A witch's starts are also the game's own of its levels (B_WitchPlayerStart), where the game itself puts witches:
    -- one source for every mod (review 11-22: Taxi and Fill a Pot+'s respawns each listed them again). The game's
    -- hunter starts no mod asks for (Fill a Pot+ takes the placed ones of a carriage away).
    local STARTS={hunter={'/Game/Blueprints/StaticProps/Placeable/Utility/BP_HunterPlayerStart.BP_HunterPlayerStart_C'},
        witch={'/Game/Blueprints/StaticProps/Placeable/Utility/BP_WitchPlayerStart.BP_WitchPlayerStart_C',
            '/Game/Blueprints/Player/PlayerStarts/B_WitchPlayerStart.B_WitchPlayerStart_C'}}
    function C.starts(team)
        local out={}
        for _,path in ipairs(STARTS[team]) do
            for _,a in ipairs(R.find_all(path)) do if not a.IsPreview then out[#out+1]=a end end
        end
        return out
    end
    -- (where the game keeps them: one rule for every mod - audit 11-20, two mods spelled it, with the
    -- Flying Eye's folder each their own way)
    local SKILL_FOLDER={FlyingEye='Eye'}
    function C.skill_class(team,name)
        return '/Game/Blueprints/Skills/'..team..'/'..(SKILL_FOLDER[name] or name)..'/B_'..name..'Skill.B_'..name..'Skill_C'
    end
    function C.pickup_class(team,name) return '/Game/Blueprints/Pickups/B_'..team..'Pickup'..name..'.B_'..team..'Pickup'..name..'_C' end
    function C.creative(options) return R.valid(options.GameMode) ~= nil and options.GameMode:GetFName():ToString() == 'B_CreativeGameMode_C' end
    local SUBSYSTEMS = {
        match = '/Game/Blueprints/Match/GameRules/MatchRules/B_MatchParametersSubsystem.B_MatchParametersSubsystem_C',
        skills = '/Game/Blueprints/Skills/B_SkillParametersSubsystem.B_SkillParametersSubsystem_C',
        mods = '/Game/Blueprints/Match/GameRules/GameModifiers/B_ModParametersSubsystem.B_ModParametersSubsystem_C',
        powerups = '/Game/Blueprints/Match/GameRules/PowerupRules/B_PowerupParametersSubsystem.B_PowerupParametersSubsystem_C',
    }
    local function find(path) return StaticFindObject(path) end
    function C.subsystem(name, context)
        return find('/Script/Engine.Default__SubsystemBlueprintLibrary'):GetWorldSubsystem(context or C.session().world, StaticFindObject(assert(SUBSYSTEMS[name], 'no subsystem ' .. tostring(name))))
    end
    C.subsystem_paths = SUBSYSTEMS
    function C.replicate(object, field, value, rep)
        -- (an actor is woken and sent now; a component goes with its actor)
        local actor = object:IsA(find('/Script/Engine.Actor')) and object or object:GetOwner()
        actor:FlushNetDormancy()
        if value ~= nil then object[field] = value end
        find('/Script/Engine.Default__NetPushModelHelpers'):MarkPropertyDirtyFromRepIndex(object, rep, FName(field))
        actor:ForceNetUpdate()
    end
end
