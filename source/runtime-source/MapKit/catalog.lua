local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
-- Which custom maps a map list shows. A map made for a mode (its manifest's `modes`) appears
-- only while one of those modes is chosen, also keeping it out of the vanilla modes' lists;
-- a map that needs a module this game does not have is not offered.
--   K.manifest(file)          the map's manifest, read once while the file stays the same
--   K.stamp(file)             what tells the file's versions apart: its size and last bytes
--   K.keep(file,key,value)    keep a module's value about the map while the file stays the same
--   K.kept(file,key)          that value (the map is read once a session when there is none)
--   K.missing(file)           the modules the map needs that this game does not have (a list)
--   K.where(options)          where the options play: {mode=chosen mode id or nil, vanilla=, creative=}
--   K.verdict(file,where)     whether a saved map plays there - the ONE answer every list, the choice and the
--                             modes read (review 11-22: it was spelled three ways, each fixed once):
--                             'plays'; 'missing' - it would, but needs a module this game does not have (dimmed
--                             in lists, may be chosen: user 11-21); 'other' - another mode's map, or one its mode
--                             does not play (spec.playable): dimmed in lists, taken back when chosen; 'hidden' - it
--                             needs a module and the server is vanilla (which reads no module's records): in no list
--   K.card(w,map,layout,on)   a map list button for these map and layout data
-- A mode's own map module (the mode's id, C.modes) with spec.custom_maps gets a Custom Maps tab even where the game keeps it empty
-- (Fill a Pot, Imposturous): its maps, spec.playable(file) ones only, spec.annotate(file,button);
-- spec.list(w,rows) changes the game's other lists while the mode is chosen; spec.own(file): a map
-- of the mode's own in the game's list, never in a Custom Maps tab.
--   K.view                    {all=, search=}: incompatible maps too (dimmed, every tab), the Custom Maps tab's search
--   K.dimmed(data)            whether a map list button shows an incompatible map
--   K.plays(options)          whether the options' chosen map plays with them (verdict 'plays' or 'missing')
--   K.session_needs(options)  modules the maps of a session hosted with the options need
--   K.picked() / unpick(o)    the saved map picked from a map list; taken back
--   K.narrow(w)               the list shows what the view lets through now
-- The map a match plays: MapKit is the ONE writer of the options' choice and of the game's map to open
-- (user 11-20: 'one map loads, another opens' came from eight writers). Modes ask:
--   K.choose(options,map,layout,file)  an official map (layout nil) or a saved layout on its
--                                     level; file: the map's file name as the list knows it
--   K.keep_pick(options)      the player's saved map stays chosen (a game menu cleared the flag)
--   K.opening(gi,options,next) the game opens the options' map now (next: as the next match's)
--   K.register(mm,id,map,file,layout,shot,texture)  a mode's own map in the game's lists
-- (choice.lua; install/owners.py refuses a commit where anything else writes them)
return function(R,C,K)
    local CUSTOM,NAME,MAP_FILE,MAP_NAME=K.LAYOUT.file,K.LAYOUT.name,K.MAP.file,K.MAP.name
    -- Reading a map takes the game's reader over the whole file, so what is known about a map
    -- stays on disk with the stamp of its file: the manifest, and what modules keep (K.keep).
    -- A map is read again only when its file changes; maps the game no longer lists are dropped.
    local SAVED='MapKit/maps.json'
    local stored
    local function disk()
        stored=stored or C.files.read_json(SAVED) or {}
        return stored
    end
    -- (one write for the changes of a moment, on a timer that outlives the world: a world's own timer is
    -- dropped when the map ends, and a write planned then never came - review 11-22, maps.json stayed unsaved
    -- for the rest of the run)
    local due
    local function save()
        due=due or R.after(500,function() due=nil;C.files.write_json(SAVED,stored) end,true)
    end
    function K.stamp(file)
        local input=io.open(file,'rb')
        if not input then return nil end
        local size=input:seek('end')
        input:seek('set',math.max(0,size-32))
        local tail=input:read(32) or ''
        input:close()
        return size..':'..tail:gsub('.',function(c) return ('%02x'):format(c:byte()) end)
    end
    -- The entry of a file at its current stamp (a new one when the file changed), or nil.
    local function current(file)
        local stamp=K.stamp(file)
        if not stamp then return nil end
        local entry=disk()[file]
        if not entry or entry.stamp~=stamp then entry={stamp=stamp,data={}};disk()[file]=entry;save() end
        return entry
    end
    local function empty() return {needs={},modes={}} end
    -- The modes' own(file) tests (but mode except's): their own maps, put in the game's lists.
    local function owners(except)
        local out={}
        for _,m in ipairs(K.ids()) do local o=K.spec(m).own;if m~=except and o then out[#out+1]=o end end
        return out
    end
    local text,values=R.text,R.values
    -- Files checked against their stamp this session, and files read this session.
    local checked,read={},{}
    -- The game's own reader opens the file: modules hear it and keep what they count, and the
    -- native producer keeps the map record for the manifest.
    local function learn(file)
        checked[file],read[file]=true,true
        local entry=current(file)
        if not entry then R.log('MapKit','Map file %s not readable - no manifest',file);return end
        R.log('MapKit','Reading map file %s',file)
        entry.data={}
        local records=K.read(file)
        local manifest=records and records.manifest
        entry.manifest=manifest and R.json.decode(manifest.data) or empty()
        save()
    end
    local function entry(file)
        if not checked[file] then
            checked[file]=true
            local e=current(file)
            if e and not e.manifest then learn(file) end
        end
        return disk()[file]
    end
    function K.manifest(file)
        local e=entry(file)
        return e and e.manifest or empty()
    end
    -- What a module keeps about a map: set while the game reads the file (its reader's hooks), or
    -- from the map as loaded; kept(file,key) reads the file once a session when nothing is kept.
    function K.keep(file,key,value)
        local e=current(file)
        if e then e.data[key]=value;save() end
    end
    function K.kept(file,key)
        local e=entry(file)
        if e and e.data[key]==nil and not read[file] then learn(file);e=disk()[file] end
        return e and e.data[key]
    end
    -- Entries of deleted maps are dropped: those the game's list of maps (all levels) leaves out
    -- and whose file is gone (modules' own maps are not always in the list).
    local function prune(gi)
        local listed={}
        gi.MapManager.LayoutDataByFileName:ForEach(function(k) listed[text(k:get())]=true end)
        for file in pairs(disk()) do
            if not listed[file] and not K.stamp(file) then disk()[file]=nil;save() end
        end
    end
    function K.missing(file)
        local out={}
        for id in pairs(K.manifest(file).needs) do if not K.has(id) then out[#out+1]=id end end
        table.sort(out)
        return out
    end
    local function forMode(file,chosen)
        local modes=K.manifest(file).modes
        if #modes==0 then return true end
        for _,id in ipairs(modes) do
            if chosen(id) then return true end
        end
        return false
    end
    -- The saved map the player picked from a map list (nil: an official one, or none since the mode
    -- changed). A mode whose menu clears the game's custom choice (Imposturous) keeps it from this;
    -- unpick takes the pick back with the options' choice.
    local picked
    R.pre('/Game/UserInterface/Maps/WB_MapListButton.WB_MapListButton_C:SetSingleMapForNextMatch',function(button)
        local file=text(button.LayoutData[CUSTOM])
        picked=file~='' and file~='None' and file or nil
    end)
    R.post('/Game/UserInterface/Play/WB_Custommatch.WB_Custommatch_C:BndEvt__ComboBox_GameMode_K2Node_ComponentBoundEvent_0_OnSelectionChanged__DelegateSignature',
        function() picked=nil end)
    function K.picked() return picked end
    dofile(dir..'choice.lua')(K,C,function() return picked end,function(file) picked=file end)
    -- Modules the chosen saved map needs (none for an official map).
    local function chosen_needs(options)
        if not options.CustomMapSelected then return {} end
        local file=text(options.LayoutData[CUSTOM])
        return file~='' and K.manifest(file).needs or {}
    end
    -- Modules the maps of a hosted session need: the chosen map's, and those of every map the
    -- chosen mode may play next (spec.needs of a mode module).
    function K.session_needs(options)
        local all={}
        for id in pairs(chosen_needs(options)) do all[id]=true end
        for id in pairs(K.mode_needs(options)) do all[id]=true end
        return all
    end
    -- A saved layout changes its file; only that file's stamp needs re-checking (else all when unknown).
    R.on('layout_saved',function(info)
        local f=info and info.layout_id
        if f and f~='' then checked[f],read[f]=nil,nil else checked,read={},{} end
    end)
    local captured
    R.post('/Game/UserInterface/UIElements/MenuTileView/B_MenuTileViewManager.B_MenuTileViewManager_C:GetMapButtonData',
        function(_,_,_,_,_,_,out) captured=out:get() end)
    function K.card(w,map,layout,on)
        captured=nil
        w.TileViewManager:GetMapButtonData(on,w,map,layout,w.MenuState==1,{})
        return captured
    end
    -- What the player narrows the map lists to: all maps (the incompatible ones dimmed and still
    -- selectable - one missing modules too) or the compatible ones, on every tab; and on the Custom
    -- Maps tab a search: every word in the name or the file name, in any case and order, as plain
    -- text. (The box and the search are on that tab only - user 11-21: the UI, not what it does.)
    -- In Creative every map opens: no map is incompatible, and the view picks maps of one kind
    -- (genre: nil all, '' the maps of no mode, or a mode's id).
    K.view={all=false,search='',genre=nil}
    local creative=C.creative
    function K.where(options) return {mode=C.modes.chosen(options),vanilla=C.mods.vanilla(options),creative=creative(options)} end
    -- (any map opens in Creative - on a vanilla server those that need no module)
    function K.verdict(file,where)
        if where.vanilla and next(K.manifest(file).needs) then return 'hidden' end
        if where.creative then return 'plays' end
        local spec=where.mode and K.spec(where.mode)
        if not forMode(file,function(m) return m==where.mode end) or spec and spec.playable and not spec.playable(file) then return 'other' end
        return #K.missing(file)>0 and 'missing' or 'plays'
    end
    -- (an official map always plays)
    function K.plays(options)
        local file=options.CustomMapSelected and text(options.LayoutData[CUSTOM]) or ''
        if file=='' then return true end
        local verdict=K.verdict(file,K.where(options))
        return verdict=='plays' or verdict=='missing'
    end
    -- The Custom Match screen: a saved map that does not play there (another mode's, or one needing mods on a
    -- Vanilla server - the screens share the options; the Vanilla server box changes the server) is taken back
    -- for the mode's own default map - here only (review 11-22: Fill a Pot+ took it back too). Also before the
    -- game puts its objective map in (ForceObjectiveMap), which a mode may keep a saved map from.
    local SCREEN='/Game/UserInterface/Play/WB_Custommatch.WB_Custommatch_C:'
    local function takeBack(screen)
        local options=screen.NextMatchOptions
        if screen.InGame or K.plays(options) then return false end
        R.log('MapKit','The chosen saved map does not play here (its mode or the Vanilla server): back to the mode\'s default map')
        K.unpick(options)
        return true
    end
    R.pre(SCREEN..'ForceObjectiveMap',function(screen) takeBack(screen) end)   -- (nil: the game's own runs)
    for _,event in ipairs({'Construct','LoadCustomMatchOptions','UpdateWidgetVisibility',
        'BndEvt__ComboBox_GameMode_K2Node_ComponentBoundEvent_0_OnSelectionChanged__DelegateSignature'}) do
        R.post(SCREEN..event,function(screen)
            if takeBack(screen) then screen:SetGameModeDefaultValues(false);screen:UpdateWidgetVisibility() end
        end)
    end
    function K.creative(w) return creative(w.NextMatchOptions) end
    -- The kinds of maps: {value, label} of the maps of no mode and of each mode (spec.name).
    function K.genres()
        local out={{value='',label='Normal'}}
        for _,id in ipairs(C.modes.ids()) do out[#out+1]={value=id,label=C.modes.spec(id).name} end
        return out
    end
    local function kind(genre,row)
        if genre==nil then return true end
        if genre=='' then return #row.modes==0 end
        for _,id in ipairs(row.modes) do if id==genre then return true end end
        return false
    end
    local dimmed={}
    function K.dimmed(data) return R.valid(data) and dimmed[data:GetAddress()]==true end
    local function words(query)
        local out={}
        for word in query:lower():gmatch('%S+') do out[#out+1]=word end
        return out
    end
    local function found(search,row)
        local hay=(row.name..'\n'..row.file):lower()
        for _,word in ipairs(search) do if not hay:find(word,1,true) then return false end end
        return true
    end
    -- The rows of the Custom Maps tab: every saved map but the hidden; ok: it plays there (K.verdict).
    local function customRows(w,gi,where,current)
        local rows={}
        -- Like the game's list: autosaves (a name ending in the manager's suffix) only with the box ticked.
        local suffix=text(gi.MapManager.AutoSaveSuffix)
        local autosaves=w.ShowAutoSave
        -- A mode's own maps (spec.own(file): put in the game's list to be played) are not saved maps.
        local all=owners()
        gi.MapManager.LayoutDataByFileName:ForEach(function(k,v)
            local file=text(k:get())
            for _,own in ipairs(all) do if own(file) then return end end
            local layout=v:get()
            local name=text(layout[NAME])
            local verdict=(autosaves or suffix=='' or name:sub(-#suffix)~=suffix) and K.verdict(file,where)
            if verdict and verdict~='hidden' then
                rows[#rows+1]={file=file,name=name,layout=layout,on=file==current,ok=verdict=='plays',modes=K.manifest(file).modes}
            end
        end)
        -- (in the game's order: its list is the manager's maps as held - saved maps first, Steam Workshop maps at the
        -- bottom, B_MapManager GetCustomMaps; sorted by file the Workshop's came first - Anium 12-09)
        return rows
    end
    -- The rows a list was built from (by list), and what the view lets through: items and their
    -- focus flags. A layout row gets its card when it is shown: only the game's list keeps a card,
    -- so one the view left out is gone and a new one is made (the game's cards of the Custom tab
    -- are not kept for that reason).
    local shown={}
    local narrow
    local function I(w) return w:GetAddress() end
    narrow=function(w)
        local list=shown[I(w)]
        local custom=w.CurrentMapCategory==1
        local all,search=K.view.all,words(custom and K.view.search or '')
        local genre=custom and list.creative and K.view.genre or nil
        local blank=StaticFindObject('/Game/UserInterface/Maps/B_MapButtonData.B_MapButtonData_C'):GetCDO().MapData
        local items,flags={},{}
        for _,row in ipairs(list.rows) do
            if (row.ok or all) and found(search,row) and kind(genre,row) then
                if not R.valid(row.item) then
                    row.item=K.card(w,blank,row.layout,row.on)
                    if list.spec.annotate then list.spec.annotate(row.file,row.item) end
                end
                -- (each list marks its own buttons: a list built after another wiped its marks, audit 11-20)
                dimmed[row.item:GetAddress()]=not row.ok or nil
                items[#items+1]=row.item;flags[#flags+1]=row.on==true
            end
        end
        -- (on change only: a list's counts and why maps are left out)
        C.state('MapKit','Map list',('%d of %d maps shown (%s, search "%s")'):format(#items,#list.rows,all and 'incompatible ones too' or 'compatible ones only',custom and K.view.search or ''))
        return items,flags
    end
    -- The view changed: the list shows what it lets through of the rows it has (the game's list is
    -- not built again, its focus stays where it is).
    function K.narrow(w) w.MapListTileView:BP_SetListItems((narrow(w))) end
    R.on('world_end',function() shown,dimmed={},{} end)
    -- After the game's list: rows {item or layout, name, file, on (focused), ok (compatible)}.
    -- A mode's spec.list(w,rows) may change the game's rows (Fill a Pot's official maps).
    local pruned=false
    R.post('/Game/UserInterface/Maps/WB_MapList.WB_MapList_C:GetIndividualItemDataAndFocus',function(w,_,_,out,focus)
        local gi=StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetGameInstance(w)
        if not pruned then pruned=true;prune(gi) end
        local options=w.NextMatchOptions
        local where=K.where(options)
        local id=where.mode
        local spec=id and K.spec(id) or {}
        local current=options.CustomMapSelected and text(options.LayoutData[CUSTOM])
        local rows
        -- (with no mode module chosen, the game's own list says whether its mode plays saved maps:
        -- it leaves the Custom tab empty for the modes it excludes by class, as Fill a Pot)
        local custom=id and spec.custom_maps or not id and #values(out:get())>0
        if w.CurrentMapCategory==1 and custom then rows=customRows(w,gi,where,current)
        else
            rows={}
            -- (a mode's own maps, put in the game's lists, are not shown while another mode is chosen)
            local others=owners(id)
            local flags=values(focus:get())
            for i,item in ipairs(values(out:get())) do
                local file=text(item.LayoutData[CUSTOM])
                local mapFile=text(item.MapData[MAP_FILE])
                local foreign=false
                for _,own in ipairs(others) do if own(file) or own(mapFile) then foreign=true end end
                if not foreign then rows[#rows+1]={item=item,on=flags[i],ok=true} end
            end
            if id and spec.list then rows=spec.list(w,rows) end
            -- (a saved map, a mode's own too, by the verdict: live 11-21 a host without World edits picked one
            -- missing modules and another map was chosen)
            local kept={}
            for _,row in ipairs(rows) do
                local file=text(row.item.LayoutData[CUSTOM])
                local verdict=file~='' and K.verdict(file,where)
                if verdict then row.name,row.file,row.ok=text(row.item.LayoutData[NAME]),file,row.ok and verdict=='plays'
                else row.name,row.file=text(row.item.MapData[MAP_NAME]),text(row.item.MapData[MAP_FILE]) end
                if verdict~='hidden' then kept[#kept+1]=row end
            end
            rows=kept
        end
        shown[I(w)]={rows=rows,spec=spec,creative=where.creative}
        local items,flags=narrow(w)
        out:set(items);focus:set(flags)
    end)
end
