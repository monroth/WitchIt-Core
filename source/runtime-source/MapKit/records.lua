-- Map data in layouts (MAPDATA.md). Records on blocks belong to modules; the map record
-- holds each module's data for the whole map and the manifest MapKit derives from them.
--   K.records(actor)                    -> {[id]={version=,data=}} of one block
--   K.write(actor,id,version,data)      one record of a block; nil data removes it (it reaches the other
--                                       machines' readers as an arrival, below; a block's first record is
--                                       written as it is placed); the host's blocks, or a guest's own
--   K.module(id,spec)                   spec.save() returns version,data for the whole map, or nil;
--                                       spec.package/spec.name: the mod that registered it, its name;
--                                       spec.optional: maps play without it (editor data); a mode's own
--                                       module has its mode's id (Core's C.modes): spec.needs() - the modules
--                                       the maps it may play next need; its map lists' spec (catalog.lua)
--   K.has(id), K.spec(id), K.ids()
--   K.on_load(fn)                       fn(records,manifest,info) for each loaded layout, and for the map Clear Map
--                                       empties (no records; info.cleared, no info.layout_id)
--   K.loaded                            the records of the map now: the layout loaded last, none once cleared
--   K.read(file)                        the records of a layout file on disk (nil when it has none)
--   K.on_read(fn)                       fn(file,records) for each layout file read so (its map record's
--                                       records: a module's whole-map data, as on_load gives it)
--   K.set_bytes(actor,list)             a block's whole byte list (materials and records) - the ONE
--                                       writer of SavedMaterialIndices (replicated)
--   K.block_id(actor), K.block(id)      the id every machine knows a block by (core.block), and the block of an
--                                       id here: a guest names a block to the host by it
return function(R,C,K,codec)
    K.loaded={}
    local manifest={needs={},modes={}}   -- (the loaded layout's)
    local modules,listeners,readers={},{},{}
    local blocks='/Game/Blueprints/StaticProps/Placeable/BP_PlaceableStaticProp.BP_PlaceableStaticProp_C'

    local function bytes(actor)
        local parts={}
        actor.SavedMaterialIndices:ForEach(function(_,v) parts[#parts+1]=string.char(v:get()) end)
        return table.concat(parts)
    end
    function K.records(actor)
        local _,records=codec.split(bytes(actor))
        return assert(records,'broken map data on '..actor:GetFullName())
    end
    local function list(text) local array={};for i=1,#text do array[i]=text:byte(i) end;return array end
    -- A block's records changed after it came (TODO 316, Anium 11-20: a marker whose type the host changed stayed the
    -- old one for a guest until it was copied). The byte list replicates, but the game tells nothing when it arrives
    -- (no RepNotify): a guest's game takes a block's bytes in only as the block begins (InitMaterials ->
    -- InitMaterialsBySavedIndices), and the editors read them there. So the machine that changes a record says which
    -- block and what the record is now (mapkit.block); each other machine puts it on its block - the bytes the engine
    -- brings, before or after - and has the game take them in as on arrival.
    -- Which block (TODO 322): the engine's names and NetGUIDs are not Lua's, so MapKit's own record core.block holds an
    -- id both machines share. The host gives every block that holds records a new one as the block takes its bytes in
    -- there - only as it begins: the game spawns each block with its bytes (placed, pasted, copied, loaded; WorldKit's
    -- undo too), so the id goes out with the block's first replication and a copy never keeps its original's - and a
    -- block its first record (MapMarkers stamps a marker as it is placed: a record first written on a block placed
    -- long before reaches the guests with the block's next arrival). Every other machine knows its blocks by their
    -- ids from when they take their bytes in. A guest's own blocks (what it is about to place) are its alone: they get no
    -- id, are not found by the one they were copied with, and nobody is told of them.
    local ID,TOPIC='core.block','mapkit.block'
    local given=0              -- (the host's ids of this run)
    local byId,idAt={},{}      -- (this machine's blocks: id -> block, block address -> id)
    local function known(actor,id) byId[id],idAt[actor:GetAddress()]=actor,id end
    local function newId(actor,records)
        given=given+1;records[ID]={version=1,data=tostring(given)}
        known(actor,records[ID].data)
    end
    R.post(blocks..':InitMaterialsBySavedIndices',function(actor)
        local game,records=codec.split(bytes(actor))
        if not game or next(records)==nil then return end
        if actor:HasAuthority() then
            if not C.owns() then return end
            newId(actor,records);K.set_bytes(actor,list(codec.join(game,records)))
        elseif records[ID] then known(actor,records[ID].data) end
    end)
    R.on('actor_end',function(actor)
        local id=idAt[actor:GetAddress()]
        if id then byId[id],idAt[actor:GetAddress()]=nil,nil end
    end)
    R.on('world_end',function() byId,idAt={},{} end)
    function K.block_id(actor) return idAt[actor:GetAddress()] end
    function K.block(id) return R.valid(byId[id]) end
    C.net.on_event(TOPIC,function(v)
        local actor=byId[v.block]
        -- (none here: a block not come yet - it comes whole, with this record; the host wrote its own)
        if not actor or actor:HasAuthority() then return end
        local have=bytes(actor)
        local game,records=codec.split(have)
        records[v.id]=v.data and {version=v.version,data=R.base64.decode(v.data)} or nil
        local now=codec.join(game,records)
        if now~=have then actor.SavedMaterialIndices=list(now) end
        actor:InitMaterialsBySavedIndices()
    end)
    function K.write(actor,id,version,data)
        local was=bytes(actor)
        local game,records=codec.split(was)
        assert(game,'broken map data on '..actor:GetFullName())
        records[id]=data and {version=version,data=data} or nil
        if next(records) and not records[ID] and C.owns() then newId(actor,records) end
        local joined=codec.join(game,records)
        if joined==was then return end
        K.set_bytes(actor,list(joined))
        if actor.bReplicates and C.owns() then   -- (the game has no GetIsReplicated, live VM2 22.11)
            C.net.event(TOPIC,{block=records[ID].data,id=id,version=version,data=data and R.base64.encode(data)})
        end
    end
    -- (audit 11-20: WorldKit's undo wrote the list itself, unreplicated: guests kept the old bytes)
    function K.set_bytes(actor,array)
        C.replicate(actor,'SavedMaterialIndices',array,10)
    end
    -- The mod that registers a module owns it; a mode's name in lists is the mod's name.
    function K.module(id,spec)
        assert(codec.valid_id(id) and id~='map' and not id:find('^core%.'),'module id '..id)
        spec.package=R.owner('MapKit')
        spec.name=R.mod_name(spec.package)
        modules[id]=spec
    end
    function K.on_load(fn) listeners[#listeners+1]=fn end
    function K.on_read(fn) readers[#readers+1]=fn end
    function K.has(id) return modules[id]~=nil end
    function K.spec(id) return modules[id] end
    function K.ids()
        local ids={};for id in pairs(modules) do ids[#ids+1]=id end
        table.sort(ids);return ids
    end
    -- Modules the maps of the chosen mode may need (its module's spec.needs()).
    function K.mode_needs(options)
        local id=C.modes.chosen(options)
        local spec=id and modules[id]
        return spec and spec.needs and spec.needs() or {}
    end
    -- Whether a map using this module's records needs it to play; unknown modules keep the map's word.
    local function needed(id)
        if modules[id] then return not modules[id].optional end
        return manifest.needs[id]~=nil
    end

    -- The manifest follows from the map: a module is needed when its records are on a
    -- block or in the map record; a needed mode module is one of the map's modes.
    local function map_record()
        local whole,needs={},{}
        -- Data of modules not installed here stays as it came.
        for id,r in pairs(K.loaded) do
            if id~='manifest' and not modules[id] then whole[id]=r;if needed(id) then needs[id]=r.version end end
        end
        for id,spec in pairs(modules) do
            local version,data
            if spec.save then version,data=spec.save() end
            if data then whole[id]={version=version,data=data};if needed(id) then needs[id]=version end end
        end
        for _,actor in ipairs(R.find_all(blocks)) do
            for id,r in pairs(K.records(actor)) do
                if id~='map' and needed(id) and (not needs[id] or needs[id]<r.version) then needs[id]=r.version end
            end
        end
        local modes={}
        local was={};for _,id in ipairs(manifest.modes) do was[id]=true end
        for id in pairs(needs) do
            if C.modes.spec(id) or not modules[id] and was[id] then modes[#modes+1]=id end
        end
        table.sort(modes)
        if next(whole)==nil and next(needs)==nil then return '' end
        whole.manifest={version=1,data=R.json.encode({needs=needs,modes=modes})}
        return codec.list(whole)
    end
    R.native.on_save(function(event)
        if event.phase=='entry' then R.native.map_record_set(map_record()) end
    end)
    -- The map's records now (a loaded layout's, or none for a cleared map), told to every on_load listener.
    local function tell(info) for _,fn in ipairs(listeners) do fn(K.loaded,manifest,info) end end
    R.on('layout_loaded',function(info)
        local body=R.native.map_record_take(info.layout_id) or ''
        local _,records=codec.read_list(body)
        K.loaded=assert(records,'broken map record in '..info.layout_id)
        manifest=records.manifest and R.json.decode(records.manifest.data) or {needs={},modes={}}
        -- (each module it needs, here or not: live 11-21 a host without World edits saw the portals as plain blocks)
        local needs={}
        for id in pairs(manifest.needs) do needs[#needs+1]=id..(modules[id] and '' or ' (NOT HERE)') end
        table.sort(needs)
        R.log('MapKit','Map record %d bytes, modes %s, needs %s',#body,table.concat(manifest.modes,','),#needs>0 and table.concat(needs,', ') or 'nothing')
        tell(info)
    end)
    -- Clear Map empties the map with no load and no new level (TODO 324: the last map's records, groups and the
    -- Explorer's line stayed): the map is the empty one.
    R.on('layout_cleared',function(info)
        K.loaded,manifest={},{needs={},modes={}}
        R.log('MapKit','Map cleared: no map record')
        tell({world=info.world,cleared=true})
    end)
    -- The game's own reader opens the file; the native producer keeps its map record.
    local library='/Script/PropWitchHuntModule.Default__ProjectVersionBlueprint'
    function K.read(file)
        local input=io.open(file,'rb')
        if not input then R.log('MapKit','Map file %s cannot be opened',file);return nil end
        local header=input:read(8) or ''
        input:close()
        local reader=StaticFindObject(library)
        if #header==8 and string.unpack('<I8',header)==0x222222229e2a83c1 then
            reader:LoadPropLayoutFromFileCompressed(file,{},{},{},{},{},{},{})
        else reader:LoadPropLayoutFromFile(file,{},{},{},{},{},{},{}) end
        local _,records=codec.read_list(R.native.map_record_take(file) or '')
        if records then for _,fn in ipairs(readers) do fn(file,records) end end
        return records
    end
    R.on('world_end',function() K.loaded,manifest={},{needs={},modes={}} end)
end
