-- MapKit: maps as files and as the match's choice (CORE-DESIGN.md). It owns the mods' records in map files
-- (records.lua, mapdata.lua), what a map list shows (catalog.lua, maplist.lua) and the map a match plays
-- (choice.lua: the one writer). Mods reach it as R.packages.MapKit.
--   K.MAP, K.LAYOUT            the fields of the game's map and layout records (MapData, LayoutData) by
--                              their cooked names
--   K.on_blocks(fn)            what a map file holds, as the game's reader reads it (blocks.lua)
local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
return function(R,C,U)
    local K={}
    K.MAP = {file = 'FileName_10_98BC71FF40A2DA9A28FA21B92157D6D9', name = 'InterfaceName_12_C1C05170469A93A0C7D243A1F45D7B13',
        objective = 'UsedInObjectiveMode_16_14EC3F034A60C0E1B05A6499D0923C6F', builtin = 'IsBuiltInCustomMap_24_B260140C4981E09A0400EBBB5AF787AD',
        preview = 'PreviewImage_6_3020A08A433639F165C92FA2C9A4ED43', layouts = 'ObjectiveLayouts_54_B3B7A59246226E47D79F4E94921D6024',
        -- (a map's prop layouts by event: SMapLayouts, its list and the event's always-loaded levels)
        events = 'MapLayouts_48_AE297EC34B13F1944AB59AA0ADAD72B1', list = 'Layouts_19_A000B3E94244355BDF441A9F8E04F536',
        always = 'AlwaysLoadLayoutMaps_18_603EC3DC4B8ADA0610E0BA904575A5A1'}
    K.LAYOUT = {file = 'FileName_6_F3CC8069497D007AD2E96A9AE00D2700', name = 'LayoutName_8_C5C516E347406BABDAF0F59A6150BC5A',
        map = 'MapName_10_67B8E5E54A16D786C60266AF5B396E36', type = 'LayoutType_3_723A46B84CDA3855FEC9D49D6379A874',
        screenshot = 'ScreenshotFile_15_EAD1980E4D724129C57CEE95149A80DD'}
    local codec=dofile(dir..'mapdata.lua')
    dofile(dir..'records.lua')(R,C,K,codec)
    dofile(dir..'catalog.lua')(R,C,K)
    dofile(dir..'blocks.lua')(R,K,codec)
    -- A saved map on a level without the game's layout picker - the one that loads the chosen layout (TODO 342: Woodcastle
    -- Cat-astrophe has none, so its Fill a Pot+ layout never loaded; Imposturous put one in for its own maps): the host
    -- puts the game's picker in as the level's game mode begins, and it loads the layout as on every other level. Not in
    -- Creative, where the picker clears the map instead.
    local PICKER='/Game/Blueprints/B_RandomPropLayoutPicker.B_RandomPropLayoutPicker_C'
    local GAME_MODE=StaticFindObject('/Script/Engine.GameModeBase')
    R.on('actor_begin',function(actor)
        actor=R.valid(actor)
        if not actor or not actor:IsA(GAME_MODE) then return end
        local gi=R.valid(StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetGameInstance(actor))
        local options=gi and gi.UsedMatchOptions
        if not (options and options.CustomMapSelected and not options.IsCreativeMode) or R.find(PICKER) then return end
        R.native.spawn(PICKER,actor:GetWorld(),{X=0,Y=0,Z=0})
        C.state('MapKit','Layout picker','put in - the level has none (a saved map on it)')
    end)
    -- A modded session's guests need the mods whose records the session's maps hold (the chosen map's, and
    -- those of every map the chosen mode may play next).
    C.mods.require(function(options)
        local mods={}
        for id in pairs(K.session_needs(options)) do
            local spec=K.spec(id)
            if spec then mods[spec.package]=true end
        end
        return mods
    end)
    dofile(dir..'memory.lua')(R,C,K)
    dofile(dir..'maplist.lua')(R,C,U,U.parts,K)
    return K
end
