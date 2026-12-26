-- The session's mods: the host's identity (what it requires), the handshake with each guest (its packages; a
-- guest that differs is kicked with the reason), and a guest's view of its host (mode, mods, mismatch).
return function(S)
    local R,C,M,P=S.R,S.C,S.M,S.P
    local wires,mismatch,public_map,parse_advert=P.wires,P.mismatch,P.public_map,P.parse_advert
    local T,changed=S.T,S.changed
    S.identity={protocol=3,packages=S.packages,required={},vanilla=true}
    M.identity=S.identity   -- (what this host advertises; replaced on each hosting)
    -- The join's mod mismatch: Core keeps it and whether it was shown (audit 11-20: UIKit kept its own copy
    -- to tell a new one). take_message() gives a new one once, for the screen to show.
    local fresh=false
    local function notice(message)
        if message~=M.message then fresh=message~=nil end
        if message~=M.message then R.log('Core','Join mod check: %s',message or 'the host\'s mods match') end
        M.message=message
    end
    function M.take_message() if fresh then fresh=false;return M.message end end
    S.hosting=false
    -- An official server (the game's own, run by its makers): what the server tells of itself when joined - a
    -- dedicated server that is not a player's custom one (live 11-21: Europe-09 said IsDedicated=true and had no
    -- IsCustom; a player's server says IsCustom=true, IsDedicated=false; neither runs anti-cheat).
    S.official=false
    function M.official_session() return S.official end
    S.remote=nil
    -- Whether the host of the server joined plays with mods, needed by its guests or not: its server's name says so
    -- (mods_advert.lua), a vanilla server's too.
    local modded=false
    function M.modded_host() return modded end
    -- Whether this session is vanilla: what the host advertises (hosting: its own identity).
    -- Whether the host of this session has mod id - a synced one (a mod that is not synced is each player's own:
    -- the host never tells of it). Read by Core's session views (C.session_of).
    -- Synced mods the host leaves out of the matches it hosts now (TODO 171, user 21.11: the Match mods list of Custom
    -- Match - all or one off for this match): its identity has them not, so they play as on a vanilla server on every
    -- machine, the host's too, and no guest needs them. Until changed again in this run of the game.
    -- A session plays one set of mods from its start to its end, synced once (the contract with the players, user
    -- 29.11): the set changes only outside a session - not while hosting (its next match's settings too) or joined.
    M.match_off={}
    function M.match_editable() return not S.hosting and S.remote==nil end
    function M.set_match_off(id,off)
        if not M.match_editable() then R.log('Core','Match mods: %s left as it is - a session keeps its mods to its end',R.mod_name(id));return end
        M.match_off[id]=off or nil;changed()
    end
    -- Whether mod id is synced: every guest must have it (its manifest's sync; Core, always there, is not counted).
    function M.synced(id) return id~='Core' and wires[id]~=nil end
    function M.host_has(id)
        local wire=wires[id]
        if wire==nil then return true end
        if S.hosting then return not M.match_off[id] end
        return S.remote~=nil and S.remote.packages[wire]~=nil
    end
    -- The host's mode, as it said when this game joined (nil: not joined, or a vanilla server). Not a role: the session's
    -- role is C.owns/C.guest; Core's mode reads this for a guest.
    function M.host_mode() return S.remote and S.remote.mode or nil end
    function M.vanilla_session() if S.hosting then return S.identity.vanilla end return not S.remote or S.remote.vanilla end
    local peers={}
    local function compatibility(p)
        local message
        if S.identity.vanilla then message=nil
        elseif p.packages then message=mismatch(S.identity.required,p.packages) end
        p.message=message
    end
    local function enforcing()
        return S.hosting and not S.identity.vanilla   -- (always: no option to let other mods in, user 11-20)
    end
    -- A guest whose mods differ from the host's (a player without mods never sees a modded server).
    -- (a kick's text to the guest it refuses: its prefix once, sent and read)
    local KICK='WIR2:K:'
    local function kick(p)
        if p.kicked or not enforcing() then return end
        p.kicked=true
        R.log('Core','Kick %s',p.name)
        local reason=p.message
        p.pc:ClientSetRevisionNumber(KICK..reason)
        S.gp:GetGameState(p.pc):SendChatMessageMulticast(FText(p.name..': '..reason),p.pc.PlayerState,0,{})
        local lib=StaticFindObject('/Script/PropWitchHuntModule.Default__ProjectVersionBlueprint')
        lib:KickPlayer(S.gp:GetGameMode(p.pc),p.pc,FText(reason))
    end
    -- Each world asks its guests again (a guest kept through a travel answers on his new controller).
    local function clear_peers() peers={} end
    local function peer(pc)
        local key=pc:GetAddress()
        local p=peers[key]
        if not p then
            local connection=pc.NetConnection
            local name=pc.PlayerState:GetPlayerName()
            p={pc=pc,transport=connection,name=R.text(name)}
            peers[key]=p;compatibility(p)
        end
        return p
    end
    -- The handshake: the host asks each guest once per world by sending its identity (on
    -- login, or on world load for a guest that travelled in); the guest answers every question
    -- with its list of packages; the host keeps, refuses or kicks on that list.
    local function ask(p)
        if p.asked or S.identity.vanilla then return end
        p.asked=true
        T.send(p.pc,'core.identity',S.identity)
    end
    local function correct_rate(p)
        local connection=p.transport
        if connection.CurrentNetSpeed~=20000 then return end
        local driver=connection.Driver
        local cap=math.min(100000,driver.MaxClientRate,driver.MaxInternetClientRate)
        if cap>20000 then connection.CurrentNetSpeed=cap end
    end
    local SESSION='/Script/OnlineSubsystemBlueprints.'
    -- Hosting these options: the setting that decides (Creative's or the other modes'), and whether
    -- the server is vanilla.
    local function setting(options)
        return C.creative(options) and 'CreativeVanillaServer' or 'VanillaServer'
    end
    -- When mods must match on guests: each mod says it (C.mods.require(when)): when(options) of a
    -- modded session's hosted options - true: the mod that says it; a set {[id]=true}: those mods (MapKit:
    -- the mods whose records the session's maps hold).
    local requirements={}
    function M.require(when) requirements[#requirements+1]={id=R.owner('Core'),when=when} end
    function M.vanilla(options) return S.config[setting(options)]==true end
    -- The synced mods these options need on every guest (the mods that say so; none on a vanilla server): id -> true.
    -- The Match mods list shows them.
    function M.wanted(options)
        local ids={}
        if M.vanilla(options) then return ids end
        local function need(id) local wire=wires[id];if wire and S.packages[wire] then ids[id]=true end end
        for _,r in ipairs(requirements) do
            local what=r.when(options)
            if type(what)=='table' then for id in pairs(what) do need(id) end elseif what then need(r.id) end
        end
        return ids
    end
    R.pre(SESSION..'OnlineSessionSubsystemCreateSession:CreateSession',function(_,subsystem,pc,name,settings)
        S.hosting,S.remote,S.official,modded=true,nil,false,false
        -- Both hosting dialogs put the options being hosted in UsedMatchOptions before HostGame.
        local options=S.gp:GetGameInstance(subsystem).UsedMatchOptions
        -- (what is hosted, in the log: user 11-21 a guest found the server in no list)
        R.log('Core','Hosting a session: public %s, mode %s, vanilla server %s',tostring(options.IsPublic),
            tostring(R.valid(options.GameMode) and options.GameMode:GetFName():ToString()),tostring(M.vanilla(options)))
        local required,packages={},{}
        for wire,version in pairs(S.packages) do if not M.match_off[P.packageOf[wire]] then packages[wire]=version end end
        for id in pairs(M.wanted(options)) do local wire=wires[id];if packages[wire] then required[wire]=packages[wire] end end
        -- (the mode too: a guest takes it once, on joining, for the whole session - user 11-21: it was sent again on
        -- every map, and a guest that missed it played the match as vanilla)
        local mode=C.modes.chosen(options) or R.valid(options.GameMode) and options.GameMode:GetFName():ToString() or nil
        S.identity={protocol=3,packages=packages,required=required,vanilla=next(required)==nil,mode=mode,sources=M.host_sources()}
        M.identity=S.identity;changed()
        S.advertise(settings,options)
    end)
    R.pre(SESSION..'OnlineSessionSubsystemJoinSession:JoinSession',function(_,subsystem,pc,name,result)
        S.hosting=false
        local entries=result.Session.SessionSettings.Settings
        -- (everything the joined server tells of itself: to learn what marks an official server - user 11-21,
        -- the anti-cheat launch did not, private cosmetics worked there)
        local told={}
        entries:ForEach(function(key,value)
            local data=value:get().Data
            told[#told+1]=key:get():ToString()..'='..(data.Type==6 and R.text(data.AsString) or tostring(data.AsInt)..'/'..tostring(data.AsBool))
        end)
        table.sort(told)
        R.log('Core','Joining a server: %s',table.concat(told,', '))
        local function flag(name) return entries:Contains(FName(name)) and entries:Find(FName(name)):get().Data.AsBool==true end
        S.official=flag('IsDedicated') and not flag('IsCustom')
        modded=entries:Contains(FName('SessionName')) and R.text(entries:Find(FName('SessionName')):get().Data.AsString):sub(1,#P.PREFIX)==P.PREFIX
        R.log('Core','Server joined: %s%s',S.official and 'official' or 'a player\'s',modded and ', the host plays with mods' or '')
        S.remote=nil;notice(nil)
        if entries:Contains(FName('WitchItModpack')) then
            S.remote=parse_advert(R.text(entries:Find(FName('WitchItModpack')):get().Data.AsString))
            if not S.remote then notice(M.INCOMPATIBLE) end
        end
        if S.remote then R.log('Core','The host plays %s (for this whole session)',tostring(S.remote.vanilla and 'vanilla' or S.remote.mode));notice(mismatch(S.remote.required,S.packages)) end
        changed()
    end)
    R.post('/Game/UserInterface/WB_MainMenu.WB_MainMenu_C:Construct',function()
        S.hosting,S.remote,S.official,modded=false,nil,false,false;notice(nil)
        clear_peers()
        changed()
    end)
    -- The mods this game has that have started: a game that joins while its mods are still starting has only those
    -- (TODO 194, user 11-21: a join through Steam before the mods were in got onto a modded server without them).
    local function started()
        local have={}
        for wire,version in pairs(S.packages) do if R.loaded[P.packageOf[wire]] then have[wire]=version end end
        return have
    end
    -- (a guest's: the host sends it to the guest's controller alone, T.send - never published, so the host never hears it)
    C.net.watch('core.identity',function(value,pc)
        local parsed=parse_advert(R.json.encode(value))
        if not parsed then R.log('Core','Host identity unreadable (incompatible Core)');notice(M.INCOMPATIBLE);changed();return end
        S.remote=parsed
        local have=started()
        notice(mismatch(parsed.required,have))
        changed()
        -- The host's question arrives on the controller to answer on.
        if not parsed.vanilla and pc then T.request(pc,'core.inventory',have) end
    end)
    C.net.on_request('core.inventory',function(ps,value)
        if not S.hosting or not R.valid(ps) or not public_map(value) or not value.core then
            if S.hosting then R.log('Core','A guest\'s modpack answer was unreadable or has no Core: ignored') end
            return
        end
        local pc=R.valid(ps:GetOwner());if not pc or pc:IsLocalPlayerController() then return end
        local p=peer(pc);p.packages=value
        compatibility(p)
        R.log('Core','Modpack from %s: %s',p.name,p.message and 'mismatch' or 'ok')
        if p.message then kick(p) end
        if not S.identity.vanilla and not p.kicked then
            T.add(pc)
            T.replay(pc)
            correct_rate(p)
        end
    end)
    -- The match as a join or a leave found it, for the log.
    local function moment(pc)
        local gs=C.session().gs
        return string.format('state=%s round=%s kicked=%s',gs and tostring(gs.State),gs and tostring(gs.CurrentRound),
            tostring(pc.IsBeingKickedDueMatchHasStarted))
    end
    local function login(ps)
        if not S.hosting or not R.valid(ps) then return end
        local pc=R.valid(ps:GetOwner())
        if not pc or pc:IsLocalPlayerController() then return end
        local p=peer(pc)
        R.log('Core','Join %s %s',p.name,moment(pc))
        ask(p)
    end
    R.on('player_joined',login)
    R.on('player_left',function(ps)
        if not R.valid(ps) then return end
        local pc=R.valid(ps:GetOwner());if not pc then return end
        local p=peers[pc:GetAddress()];if p then R.log('Core','Left %s %s',p.name,moment(pc)) end
        peers[pc:GetAddress()]=nil
        T.remove(pc)
    end)
    local creative_pc=C.CREATIVE_PC
    -- (the controller's own authority below - the server's copy of a guest's controller - not the session's role: audit 11-20)
    local function ready(pc,possessed)
        if not S.hosting or not R.valid(pc) or not pc:HasAuthority() or pc:IsLocalPlayerController() or S.identity.vanilla then return end
        -- Creative's game-message widget is constructed by the possessed spectator.
        -- Its initial null-pawn acknowledgement is an unpossession, not that event.
        if pc:IsA(creative_pc)~=possessed then return end
        local p=peer(pc)
        if p.kicked then return end
        if not p.loaded then p.loaded=true;R.log('Core','World loaded by %s (modpack %s)',p.name,p.packages and 'known' or 'not yet') end
        if p.packages and not p.message then correct_rate(p) end
        ask(p)
    end
    R.post('/Script/Engine.PlayerController:ServerShortTimeout',function(pc) ready(pc,false) end)
    -- A guest kept through a travel (halftime) reports each world it has loaded, the transition map
    -- too; the engine's RPC carries the package name alone (no final-destination flag), so the
    -- world is ours when it names the host's current one, as the engine itself checks.
    R.post('/Script/Engine.PlayerController:ServerNotifyLoadedWorld',function(pc,worldPackage)
        local name=worldPackage and (worldPackage.ToString and worldPackage:ToString() or tostring(worldPackage))
        local world=R.valid(pc:GetWorld())
        if name and world and world:GetFullName():find(' '..name..'.',1,true) then ready(pc,false) end
    end)
    R.post('/Script/Engine.PlayerController:ServerAcknowledgePossession',function(pc,pawn)
        if R.valid(pawn) then ready(pc,true) end
    end)
    R.post('/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C:ClientSetRevisionNumber',function(pc,text)
        text=R.text(text)
        if not pc:HasAuthority() and pc:IsLocalPlayerController() and text:sub(1,#KICK)==KICK then M.refusal={text=text:sub(#KICK+1)} end
    end)
    R.on('world_end',clear_peers)
end
