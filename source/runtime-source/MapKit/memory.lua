-- The map in Core's memory of the Custom Match screen (C.memory): each mode's own map and saved layout.
-- (The game reads its folder of saved maps, and the maps a mode registers as it reads, before any lookup -
-- live 11-21 a remembered map of Fill a Pot+ was looked up first and not found.)
return function(R,C,K)
    local MAP_FILE,LAYOUT_FILE=K.MAP.file,K.LAYOUT.file
    -- The game checks the official map of the mode shown and puts another in for one the mode does not have (a plain
    -- Fill a Pot on a level without a pot): one it has just changed does not come back from the memory (live VM2 26.12:
    -- it did, and the screen kept the picture of the game's map).
    local refused={}   -- mode and map
    local function chosen(options) return C.memory.mode_key(options)..' '..R.text(options.MapData[MAP_FILE]) end
    for _,check in ipairs({'ForceObjectiveMap','ForceClassicMap','ForceImpostorMaps'}) do
        local path,before='/Game/UserInterface/Play/WB_Custommatch.WB_Custommatch_C:'..check,nil
        R.pre(path,function(w) before=chosen(w.NextMatchOptions) end)
        R.post(path,function(w) if chosen(w.NextMatchOptions)~=before then refused[before]=true end end)
    end
    C.memory.register('map',{
        save=function(options)
            return {map=R.text(options.MapData[MAP_FILE]),layout=options.CustomMapSelected and R.text(options.LayoutData[LAYOUT_FILE]) or nil}
        end,
        load=function(kept,options,gi)
            if not kept or not kept.layout and kept.map and refused[C.memory.mode_key(options)..' '..kept.map] then return end
            local manager=gi.MapManager
            manager:SetLayoutDataByFileName()
            local map=kept.map and manager.MapDataByFileName:Contains(kept.map) and manager.MapDataByFileName:Find(kept.map):get() or nil
            if kept.map and not map then R.log('MapKit','Remembered map %s not found - the game\'s own map',tostring(kept.map)) end
            local layout=kept.layout and manager.LayoutDataByFileName:Contains(kept.layout) and manager.LayoutDataByFileName:Find(kept.layout):get() or nil
            if kept.layout and not layout then R.log('MapKit','Remembered saved map %s not found',tostring(kept.layout)) end
            if map or layout then K.choose(options,map or options.MapData,layout) end
        end})
end
