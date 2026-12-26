-- Modpack facts shared by hosting, joining and the server browser, from the mods' manifests:
-- the mods that must match between host and guest (manifest `sync`) by their wire id (the mod's id
-- in lower case), their names, advert parsing and the version grammar.
return function(json,manifests)
    local P={wires={},packageOf={}}
    for id,manifest in pairs(manifests) do
        -- (Core is always listed: its presence marks a modpack client; its version need not match)
        if manifest.sync or id=='Core' then P.wires[id]=id:lower();P.packageOf[id:lower()]=id end
    end
    -- A wire id's mod name; a mod not installed here goes by its wire id.
    function P.wire_name(wire)
        local manifest=manifests[P.packageOf[wire]]
        return manifest and manifest.name or wire
    end
    local wireName=P.wire_name
    -- The version grammar, one with the launcher's (launcher/src/resolve.rs; both checked against
    -- tests/versions.txt): "N.N.N" a release; "N.N.N-nightly.<stamp>" a nightly, below its release;
    -- "N.N.N-dev.<yyyymmddhhmm>+<8 hex>" a local build: the date its content first came into the
    -- launcher's library and that content's hash (the build is its hash), ranked as its release and
    -- among builds of that release by its date. A number has 1-9 digits, a stamp 1-18, a date 12, the
    -- whole at most 40 characters. Anything else: nil.
    -- Returns {kind=, base='N.N.N', numbers={a,b,c}, stamp=, date=, hash=} (stamp: a nightly's, else math.huge).
    function P.version(v)
        if type(v)~='string' or #v>40 then return nil end
        local a,b,c,rest=v:match('^(%d+)%.(%d+)%.(%d+)(.*)$')
        if not a or #a>9 or #b>9 or #c>9 then return nil end
        local out={base=a..'.'..b..'.'..c,numbers={tonumber(a),tonumber(b),tonumber(c)},stamp=math.huge}
        if rest=='' then out.kind='release';return out end
        local stamp=rest:match('^%-nightly%.(%d+)$')
        if stamp and #stamp<=18 then out.kind,out.stamp='nightly',tonumber(stamp);return out end
        local date,hash=rest:match('^%-dev%.(%d+)%+(%w+)$')
        if date and #date==12 and #hash==8 and not hash:find('[^0-9a-f]') then out.kind,out.date,out.hash='dev',tonumber(date),hash;return out end
        return nil
    end
    -- -1, 0 or 1 for two versions of the grammar: by release, a nightly by its stamp below its
    -- release; a local build ranks as its release (0: neither is newer), two builds by their dates.
    function P.compare(a,b)
        local x,y=P.version(a),P.version(b)
        for i=1,3 do
            if x.numbers[i]~=y.numbers[i] then return x.numbers[i]<y.numbers[i] and -1 or 1 end
        end
        if x.stamp~=y.stamp then return x.stamp<y.stamp and -1 or 1 end
        if x.date and y.date and x.date~=y.date then return x.date<y.date and -1 or 1 end
        return 0
    end
    -- One build: the same version, or local builds of one release and content (the same build
    -- recorded on another machine at another time).
    function P.same(a,b)
        if a==b then return true end
        local x,y=P.version(a),P.version(b)
        return x and y and x.kind=='dev' and y.kind=='dev' and x.base==y.base and x.hash==y.hash or false
    end
    -- The version a mod's build publishes. A built nightly carries its whole version in its manifest
    -- (tooling/modpack_index.py), so a folder copied by hand says the same as one the launcher installed
    -- (user 04.12, TODO 349: Anium's copied folders said 0.41.1, the launcher's record 0.41.1-nightly.<stamp>).
    -- A manifest with only the release: the updater's record when the grammar reads it and it is of that
    -- release (a local build's date and content, an older nightly's stamp), else the manifest's.
    function P.published(record,manifest)
        local own=P.version(manifest)
        if own and own.kind~='release' then return manifest end
        local v=P.version(record)
        return v and v.base==manifest and record or manifest
    end
    -- What a guest must change to match the required packages, or nil.
    function P.mismatch(required,guest)
        local reasons={}
        for id,version in pairs(required) do
            if not guest[id] then reasons[#reasons+1]='Guest needs '..wireName(id)..' '..version..'.'
            elseif not P.same(guest[id],version) then
                local order,g,h=P.compare(guest[id],version),P.version(guest[id]),P.version(version)
                reasons[#reasons+1]=(order==0 or g.kind=='dev' and h.kind=='dev' and g.base==h.base) and 'Host and guest have different builds of '..wireName(id)..' (host '..version..', guest '..guest[id]..').'
                    or (order<0 and 'Guest' or 'Host')..' must update '..wireName(id)..' (host '..version..', guest '..guest[id]..').'
            end
        end
        table.sort(reasons);return #reasons>0 and table.concat(reasons,' ') or nil
    end
    -- A {wire id = version} map of mods (those not installed here too), every version of the grammar.
    function P.public_map(value)
        if type(value)~='table' then return false end
        local count=0
        for id,version in pairs(value) do
            if type(id)~='string' or not id:match('^[a-z0-9]+$') or #id>64 or not P.version(version) then return false end
            count=count+1
        end
        return count<=64
    end
    -- A host's advert, or nil when it is not a readable protocol 3 advert.
    function P.parse_advert(bytes)
        local ok,v=pcall(json.decode,bytes)
        if not ok or type(v)~='table' or v.protocol~=3 or not P.public_map(v.packages) or not v.packages.core
            or not P.public_map(v.required) or type(v.vanilla)~='boolean' then return nil end
        for id,version in pairs(v.required) do if id=='core' or v.packages[id]~=version then return nil end end
        if v.sources~=nil and (type(v.sources)~='string' or #v.sources>900) then return nil end
        if v.mode~=nil and (type(v.mode)~='string' or #v.mode>80) then return nil end
        return v
    end
    -- A modded server says it is PS5 only and Xbox only at once (mods.lua: the vanilla game on PC
    -- does not join it). A really console-only server is one that says so without the modpack advert.
    P.EXCLUSIVE={'PS5Exclusive','XBLExclusive'}
    P.PREFIX='[M] '   -- (the server's name: a host with mods)
    function P.console_only(data)
        local entries=data.ExtraSettings
        if entries:Contains(FName('WitchItModpack')) then return false end
        for _,name in ipairs(P.EXCLUSIVE) do
            local key=FName(name)
            if entries:Contains(key) and entries:Find(key):get().Data.AsBool then return true end
        end
        return false
    end
    return P
end
