-- A modded session in the server lists: what it advertises (the modpack, its mode's name, the marks that hide it from
-- the vanilla game), the searches that find it and the join that takes the marks off (or refuses a host whose mods
-- differ here).
return function(S)
    local R,C,M,P=S.R,S.C,S.M,S.P
    local mismatch,parse_advert=P.mismatch,P.parse_advert
    local SESSION='/Script/OnlineSubsystemBlueprints.'
    -- A modded server says another game version: the game version and this mark. A vanilla
    -- player's search asks for the game's own version and the server list shows that version only,
    -- so no vanilla player finds it; Core's searches ask for any version and show the marked one
    -- as the game's own (below). It also says it is PS5 only and Xbox only at once: the vanilla game
    -- on PC refuses to join such a server, also through a friend; a modded player's join takes the
    -- marks off first (below).
    local MARK='+WitchItPlus'
    local PREFIX='[M] '   -- (the server's name: a host with mods)
    local EXCLUSIVE=P.EXCLUSIVE
    local versionOf=StaticFindObject('/Script/PropWitchHuntModule.Default__ProjectVersionBlueprint')
    local function game_version() return R.text(versionOf:GetProjectVersion()) end
    -- (options: the match options hosted; a mod's mode is listed under the mod's name, user 10-07)
    function S.advertise(settings,options)
        local entries=settings.Settings
        -- The server's name starts with [M] whenever its host plays with mods - a Vanilla server too, with mods
        -- of the host's own (Auto host, Pause): a player without mods sees only what the server says of itself,
        -- and should be able to tell (user 29.11; [M] was taken off 22.11 for a list lamp that never was).
        -- (with mods: a mod loaded that is not a library - libraries alone change nothing a player sees)
        local with_mods=false
        for id,manifest in pairs(R.manifests) do
            local library=false
            for _,tag in ipairs(manifest.tags or {}) do library=library or tag=='technical' end
            with_mods=with_mods or (R.loaded[id] and not library)
        end
        local name_key=FName('SessionName')
        if with_mods and entries:Contains(name_key) then
            local old=entries:Find(name_key):get()
            local name=R.text(old.Data.AsString)
            local marked=PREFIX..name:gsub('^'..PREFIX:gsub('%p','%%%0'),'')
            if marked~=name then entries:Add(name_key,{Data={Type=6,AsString=marked},AdvertisementType=old.AdvertisementType,ID=old.ID}) end
        end
        -- (a vanilla session whose advert carries none of our marks is otherwise left as the game made it: the advert
        -- itself says whether it is marked - audit 11-20, a flag kept beside it)
        if S.identity.vanilla and not entries:Contains(FName('WitchItModpack')) then return end
        local modded=not S.identity.vanilla
        if modded then
            entries:Add(FName('WitchItModpack'),{Data={Type=6,AsString=R.json.encode(S.identity)},AdvertisementType=3,ID=0})
        elseif entries:Contains(FName('WitchItModpack')) then entries:Remove(FName('WitchItModpack')) end
        for _,name in ipairs(EXCLUSIVE) do entries:Add(FName(name),{Data={Type=9,AsBool=modded},AdvertisementType=3,ID=0}) end
        local mode=FName('GameMode')
        if modded and options and entries:Contains(mode) then
            for _,id in ipairs(C.modes.ids()) do
                local spec=C.modes.spec(id)
                if spec.selected(options) then
                    local old=entries:Find(mode):get()
                    entries:Add(mode,{Data={Type=6,AsString=spec.name},AdvertisementType=old.AdvertisementType,ID=old.ID})
                    break
                end
            end
        end
        local version=FName('VersionNumber')
        if entries:Contains(version) then
            local old=entries:Find(version):get()
            entries:Add(version,{Data={Type=6,AsString=game_version()..(modded and MARK or '')},AdvertisementType=old.AdvertisementType,ID=old.ID})
        end
    end
    -- Core's searches ask for any version and console-only servers too (the modded servers'); a
    -- really console-only server is one that says so without the modpack advert (the list leaves
    -- it out: C.mods.console_only).
    R.pre('/Script/OnlineSubsystemBlueprints.OnlineSessionSubsystemFindSessions:FindSessions',function(_,subsystem,user,search)
        if not R.valid(search) then return end
        search.SearchParams:Remove(FName('VersionNumber'))
        for _,name in ipairs(EXCLUSIVE) do search.SearchParams:Remove(FName(name)) end
    end)
    -- Joining a modded server: its console-only marks go before the game looks. Every join passes
    -- here: the list, a password, an invite, a friend.
    -- A host whose mods this game does not match is not joined: the reason is told at once (M.refusal,
    -- shown by UIKit) - user 11-20: a join through Steam failed without a word (the host's own refusal
    -- comes only once connected, and that join never got so far).
    R.pre('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:JoinFromServerList',function(gi)
        local settings='SearchResult.Session.SessionSettings.Settings'
        if not R.native.frame(gi,settings..'[WitchItModpack]') then return end
        local host=parse_advert(R.native.frame(gi,settings..'[WitchItModpack].Data.AsString') or '')
        local reason=not host and M.INCOMPATIBLE or mismatch(host.required,S.packages)
        if reason then
            R.log('Core','Join refused here: %s',reason)
            M.refusal={text=reason,host=host}   -- (UIKit offers the host's mods: user 11-21)
            return true
        end
        for _,name in ipairs(EXCLUSIVE) do
            if R.native.frame(gi,settings..'['..name..'].Data.AsBool') then R.native.frame(gi,settings..'['..name..'].Data.AsBool',false) end
        end
    end)
    -- The server list shows a server of the game's own version only: a modded one counts as that.
    R.pre('/Game/UserInterface/Play/WB_ServerListBase.WB_ServerListBase_C:HandleServerFoundEOS',function(w)
        local path='CurrentServer.Session.SessionSettings.Settings[VersionNumber].Data.AsString'
        -- (every server a search finds, in the log: user 11-21 the host's was in no list)
        R.log('Core','Server found: %s (version %s, modded %s)',tostring(R.native.frame(w,'CurrentServer.Session.SessionSettings.Settings[SessionName].Data.AsString')),
            tostring(R.native.frame(w,path)),tostring(R.native.frame(w,'CurrentServer.Session.SessionSettings.Settings[WitchItModpack]')~=nil))
        local own=game_version()
        if R.native.frame(w,path)==own..MARK then R.native.frame(w,path,own) end
    end)
    R.pre(SESSION..'OnlineSessionSubsystemUpdateSession:UpdateSession',function(_,subsystem,name,settings)
        if not S.hosting then return end
        S.advertise(settings,S.gp:GetGameInstance(subsystem).UsedMatchOptions)
    end)
end
