-- The updater's work for the game: a restart (to join a server with its mods), the host's mod sources and taking them.
return function(S)
    local R,C,M,P=S.R,S.C,S.M,S.P
    local wires,packageOf=P.wires,P.packageOf
    -- Joining a server with other mods: the game restarts with them (the updater starts it again
    -- once this one has exited; the start activates the downloaded mods) and goes back to the server.
    -- What to join is kept until then: the server's name and the menu its list was opened with.
    -- staged: the mods are downloaded and the updater applies them as this game exits (it then
    -- starts the game itself); otherwise a plain restart.
    -- join nil: only a restart (a join Core refused: the player joins again as they did).
    function M.relaunch(join,staged)
        if join then S.config.join=join;S.config.join.at=os.time();R.save_settings('Core') end
        R.log('Core','Restarting%s (menu %s, %s)',join and ' to join '..tostring(join.name) or '',tostring(join and join.menu),staged and 'mods staged' or 'no download')
        WitchItNativeUpdater(staged and 'relaunch-after-update' or 'relaunch')
        local world=C.session().world
        StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):QuitGame(world,nil,0,false)
    end
    -- The server to join after such a restart (only soon after it), until it is joined.
    function M.pending_join()
        local join=S.config.join
        return join and os.time()-(join.at or 0)<=600 and join or nil
    end
    function M.take_join() S.config.join=nil;R.save_settings('Core') end
    local menu
    R.pre('/Game/Blueprints/UserInterface/B_MenuUIManager.B_MenuUIManager_C:ChangeMenu',function(_,state) menu=state end)
    function M.menu() return menu end
    -- Where a host's mods come from, for the players joining it: a line a repository,
    -- "owner/repo: id@version, id@version" (builds of the host's own are left out; a long list is cut).
    -- (from the mods as loaded - the versions the identity carries; the updater's file may already name
    -- newer ones that are not running yet, audit 11-20)
    function M.host_sources()
        local by={}
        for _,m in ipairs(S.installed) do
            if m.source and m.source~='local' then by[m.source]=by[m.source] or {};table.insert(by[m.source],m.id..'@'..m.version) end
        end
        local lines={}
        for source,items in pairs(by) do table.sort(items);lines[#lines+1]=source..': '..table.concat(items,', ') end
        table.sort(lines)
        return table.concat(lines,'\n'):sub(1,900)
    end
    -- A host's lines read back: source -> {id -> version}.
    function M.read_sources(text)
        local out={}
        for line in (type(text)=='string' and text or ''):gmatch('[^\n]+') do
            local source,items=line:match('^([%w%-%._]+/[%w%-%._]+): (.+)$')
            if source then
                for id,version in items:gmatch('([%w%._%-]+)@([%w%._%-]+)') do
                    out[source]=out[source] or {};out[source][id]=version
                end
            end
        end
        return out
    end
    local function run(request)
        WitchItNativeUpdateFile('request',R.json.encode(request))
        WitchItNativeUpdater('check')
    end
    -- Taking a host's mods: its exact versions (the host plays them, so they hold together), read
    -- from its sources' indexes. done(prepared): prepared.missing lists what cannot be had (then
    -- nothing is taken); prepared.mods the versions to download; prepared.changes whether any differs.
    -- Only the mods the host requires in its session are taken (user 11-21: a mode's mod only when that mode
    -- is hosted - each mod says when, C.mods.require); the rest of its lines are its own business.
    function M.prepare_host(host,done)
        local wanted={}
        for source,ids in pairs(M.read_sources(host.sources)) do
            for id,version in pairs(ids) do
                local wire=wires[id]
                if wire and (host.required or {})[wire] then wanted[source]=wanted[source] or {};wanted[source][id]=version end
            end
        end
        local list={}
        for source in pairs(wanted) do list[#list+1]=source end
        R.log('Core','Reading the host\'s mod sources: %s',#list>0 and table.concat(list,', ') or 'none listed')
        local function prepare()
            local have=S.installed_mods()
            local prepared={missing={},blocked={},mods={},changes=false,host=host}   -- (blocked: wire ids that cannot be had)
            local covered={}
            for source,ids in pairs(wanted) do
                local read=S.decode(S.home..'sources/'..source:gsub('/','~',1)..'.json')
                local index=read and read.index and read.index.mods or {}
                for id,version in pairs(ids) do
                    local m=index[id];local entry=m and m.versions and m.versions[version]
                    local key=source..':'..id
                    if not entry then prepared.missing[#prepared.missing+1]=id..' '..version;prepared.blocked[wires[id]]=true
                    else
                        local folders=entry.folders or m.folders or {}
                        for _,f in ipairs(folders) do covered[f]=true end
                        prepared.mods[key]={source=source,id=id,version=version,sha256=entry.sha256,folders=folders}
                        if not (have[key] and have[key].version==version) then prepared.changes=true end
                    end
                end
            end
            -- Every mod the host requires (Core need not match) is the same here already (P.same: one local build recorded at
            -- different times is one build) or comes from its lines.
            for wire,version in pairs(host.required or {}) do
                local folder=packageOf[wire]
                if wire~='core' and not (S.packages[wire] and P.same(S.packages[wire],version)) and not (folder and covered[folder]) then
                    prepared.missing[#prepared.missing+1]=P.wire_name(wire)..' '..version;prepared.blocked[wire]=true
                end
            end
            R.log('Core','Host mods: %d to download, %d missing%s',(function() local n=0;for _ in pairs(prepared.mods) do n=n+1 end;return n end)(),#prepared.missing,
                #prepared.missing>0 and ' ('..table.concat(prepared.missing,', ')..')' or '')
            done(prepared)
        end
        run({request='fetch',sources=list})
        R.native.on_update(prepare)
    end
    -- Download what prepare_host found (the game's other mods stay); report(ok, why) once it has
    -- started (restart: the game restarts with them).
    -- While a download runs: {done=, total=, mod=} (nil when none runs).
    function M.progress()
        local bytes=WitchItNativeUpdater('progress')
        return bytes and R.json.decode(bytes)
    end
    function M.take_host(prepared,report,restart)
        R.log('Core','Taking the host\'s mods: %s',prepared.changes and 'downloading' or 'already installed')
        if not prepared.changes then report(false,'The host’s versions are already installed; restart the game to use them.');return end
        run({request='apply',mods=prepared.mods,handoff=restart==true,origin={host=prepared.host and prepared.host.name or ''}})
        report(true,'Downloading. Restart the game to use the new versions.')
    end
    return M
end
