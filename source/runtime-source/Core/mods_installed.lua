-- What this game has: each mod's build (the updater's record, else the manifest), the start's record for the
-- launcher (versions, failures) and the updates the launcher left waiting; M.status for the Mods screen.
return function(S)
    local R,C,M,P=S.R,S.C,S.M,S.P
    local wires,packageOf,mismatch,public_map,parse_advert=P.wires,P.packageOf,P.mismatch,P.public_map,P.parse_advert
    S.installed,S.packages={},{}
    -- A mod's build, what must match: the version of the record holding its manifest (a nightly's carries
    -- its stamp, a local build's its content; the manifest only the release), by the grammar (P.published).
    -- The updater's folder: its record of what is installed and the sources it has read.
    S.home=S.dir..'../../.witchit-updater/'
    S.decode=function(path)
        local file=io.open(path,'rb');if not file then return nil end
        local ok,value=pcall(R.json.decode,file:read('a'));file:close()
        return ok and type(value)=='table' and value or nil
    end
    S.installed_mods=function() local list=S.decode(S.home..'installed-mods.json');return list and type(list.mods)=='table' and list.mods or {} end
    local builds,sources={},{}   -- mod folder -> the installed version; -> the GitHub repository it came from
    for _,m in pairs(S.installed_mods()) do
        for _,path in ipairs(type(m.files)=='table' and m.files or {}) do
            local id=type(path)=='string' and path:match('^ue4ss/Mods/([^/]+)/manifest%.lua$')
            if id and type(m.version)=='string' then builds[id]=m.version end
            if id and type(m.source)=='string' and m.source:match('^[%w%-%._]+/[%w%-%._]+$') then sources[id]=m.source end
        end
    end
    for _,id in ipairs(R.package_ids) do
        local path=S.dir..'../'..id..'/manifest.lua'
        local file=io.open(path,'rb')
        if file then
            file:close();local manifest=dofile(path)
            local version=P.published(builds[id],manifest.version)
            S.installed[#S.installed+1]={id=id,name=R.mod_name(id),version=version,source=sources[id]}
            if wires[id] then S.packages[wires[id]]=version end
        end
    end
    -- This start, for the launcher (it offers the earlier versions of a mod that fails after a
    -- change): each mod's version and the mods that failed, by id -> the error's first line.
    M.failed={}
    local function write_start()
        local versions={}
        for _,row in ipairs(S.installed) do versions[row.id]=row.version end
        local file=io.open(S.home..'started.json','wb')
        if file then file:write(R.json.encode({at=os.time(),versions=versions,failed=M.failed}));file:close() end
    end
    write_start()
    R.on('failure',function(why)
        -- The mod at fault: the first line of the error and its trace naming a mod's folder (live VM2 11-21 a
        -- Match Rules ++ failure was told as 'A mod': the runtime's own Scripts folder further down the trace was
        -- taken first, and it has no manifest).
        local id
        for line in tostring(why):gmatch('[^\n]+') do
            for part in line:gmatch('[^/\\:]+') do if R.manifests[part] then id=part end end
            if id then break end
        end
        M.failed[R.manifests[id] and id or '?']=tostring(why):gsub('\n.*','')
        write_start()
    end)
    -- What the launcher left for the game: the mods with updates waiting (their names), read once.
    local notice=S.decode(S.home..'launcher.json')
    M.updates=notice and type(notice.updates)=='table' and notice.updates or {}
    local installed_update
    function M.status()
        local rows={}
        for _,row in ipairs(S.installed) do
            rows[#rows+1]={id=row.id,name=row.name,version=row.version,source=row.source}
        end
        local bytes=WitchItNativeUpdater('status')
        local update=bytes and R.json.decode(bytes)
        -- An installed update is told on the start it happened: the notice is kept for this game
        -- and taken from the updater's folder.
        if update and update.kind=='updated' then installed_update=update;WitchItNativeUpdater('ack') end
        return {packages=rows,update=update or installed_update}
    end
end
