local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
return function(R)
    local C={}
    local gp=StaticFindObject('/Script/Engine.Default__GameplayStatics')
    local system=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary')
    local current={role='offline',mode='none',is_creative=false,is_playtest=false,is_vanilla_session=false}
    local known   -- (the session's facts its listeners were last told, as one line: see refresh)
    local listeners={}
    local transport   -- (Core's side of the mod data channel: net.lua, made below)
    -- The session as a mod sees it (owner: the mod; nil - the caller, from the stack). A synced mod - one every
    -- guest must have - plays as on a vanilla server (mode 'vanilla') where the server is vanilla (the host's
    -- Vanilla server box, or no mod its guests need) or its host has it not: each such mod already does nothing
    -- that a vanilla session must not have (user 11-21: nothing is taken from a guest). A mod that is not synced
    -- is each player's own and always sees the session as it is (user 19.12: Creative Tools on a vanilla server).
    local views={}
    function C.session_of(owner)
        if current.role=='offline' or not owner or not C.mods or not C.mods.synced(owner) then return current end
        local why=not C.mods.host_has(owner) and 'the host has no '..R.mod_name(owner)..' in this match'
            or current.is_vanilla_session and 'a vanilla server'
        if not why then return current end
        local view=views[owner]
        if not view then
            view={}
            for k,v in pairs(current) do view[k]=v end
            view.is_vanilla_session,view.mode=true,'vanilla'
            views[owner]=view
            C.state(owner,'Session','vanilla here - '..why)
        end
        return view
    end
    -- (the mod asking: the nearest mod on the stack past Core; Core's own call - none past it - is Core's)
    local function asker() return R.owner('Core') or 'Core' end
    function C.session() return C.session_of(asker()) end
    -- Which side of the match this machine is, from the session's role (audit 11-20: spelled ad hoc in every mod).
    -- C.owns(s): the machine runs the match - the host, or offline (Creative editing alone); C.guest(s): a guest
    -- of someone else's. Not 'the host' alone: a mod that means only a hosted match asks role=='host'. s: a
    -- session, the current one by default. (An object's own authority - an actor's HasAuthority - is another
    -- question, asked of the object.)
    function C.owns(s) return (s or current).role~='client' end
    function C.guest(s) return (s or current).role=='client' end
    -- A world's level name (the last part of its full name), nil for no world: the one spelling of it for
    -- every mod and the log (audit 11-20: two mods asked the world's FName and Core its full name).
    function C.level(world) return world and R.valid(world) and world:GetFullName():match('([^%.:]+)$') or nil end
    -- A player's side now: 'witch', 'hunter', or nil (a spectator, no player). The one source of it for every
    -- mod - the game's Team, which it replicates to every machine (its other flags are not: live 11-20 a
    -- guest's IsWitchTeam still said hunter after the sides changed).
    function C.side(ps)
        local team=R.valid(ps) and ps.Team
        return team==0 and 'witch' or team==1 and 'hunter' or nil
    end
    -- The match options in force: those this match runs with while in a match, else the menu's next match's
    -- (audit 11-20: Core and the mods each picked between them). s: a session, the current one by default.
    -- Menu code that edits the next match's options asks gi.NextMatchOptions itself.
    function C.options(s)
        local gi=(s or current).gi
        return gi and R.valid(gi.IsCurrentlyInMatch and gi.UsedMatchOptions or gi.NextMatchOptions) or nil
    end
    -- Whether a player is dead: the game's replicated flag, on every machine (audit 11-20: asked as the flag,
    -- as the pawn's class and as the team). Not the same as the side - a death changes Team (C.side) - nor as the
    -- spectator pawn: a watcher is not dead, and the dead witch's body is a pawn of its own class.
    function C.dead(ps) return R.valid(ps) and ps.IsDead and true or false end
    -- The log (user 11-20: one log anyone sends must say why something did not happen). C.state(owner, what,
    -- text): a feature's state with its reason, written when it changes - never each frame.
    local states={}
    function C.state(owner,what,text)
        local key=owner..'\0'..what
        if states[key]==text then return end
        states[key]=text
        R.log(owner,'%s: %s',what,tostring(text))
    end
    function C.on_session(fn)
        local owner=asker()
        local function told() fn(C.session_of(owner)) end
        listeners[#listeners+1]=told;told(current)
    end
    -- Creative's Playtest on or off, on the host and the guests: fn(session) after each change.
    local playtest_listeners,playtest={},false
    function C.on_playtest(fn) playtest_listeners[#playtest_listeners+1]=fn end
    local function className(object) return object:GetClass():GetFName():ToString() end
    local modeOf=dofile(dir..'mode.lua')
    -- The session, derived from the game: the runtime's world and local player (the one place that follows them), the
    -- world's network mode, its game objects and the options in force, and what the mods of the online session say.
    -- It is derived again at each moment one of these can change (the events below) and nothing else writes it; its
    -- listeners hear it only when a fact really changed (review 11-22: every one of 14 events told every mod - the rules
    -- went to every guest 6-7 times a map, and AutoHost, WorldKit and the HUD each worked the role out again).
    local function derive(world,pc)
        local s={world=world,pc=pc,is_official=C.mods~=nil and C.mods.official_session()}
        if world then
            s.gm=R.valid(gp:GetGameMode(world));s.gs=R.valid(gp:GetGameState(world))
            s.gi=R.valid(gp:GetGameInstance(world))
        end
        -- The role is the world's network mode, right from the world's first moment (user 11-21: it was read from the game
        -- mode and the local player, and at each map's begin, before they were there, a host or a guest read offline -
        -- a guest stayed offline a whole match, a host took its own old messages): a server this machine runs (host), a
        -- server it is connected to (client), or no server at all (offline: menus, Creative alone).
        s.role='offline'
        if world and not system:IsStandalone(world) then s.role=system:IsServer(world) and 'host' or 'client' end
        -- (no server, no vanilla server: the menu's rules pages show the mods' rows, TODO 414 - hidden there since 19.12)
        s.is_vanilla_session=s.role~='offline' and (not C.mods or C.mods.vanilla_session())
        s.is_creative=s.gs~=nil and className(s.gs)=='B_CreativeGameState_C'
        s.is_playtest=s.is_creative and s.gs.IsPlayTestMode==true
        if s.gi then
            local options=C.options(s)
            local mode=options and R.valid(options.GameMode)
            if mode then s.mode_id=mode:GetFName():ToString() end
        end
        s.mode=modeOf(s,C.modes,C.mods and C.mods.host_mode())
        return s
    end
    local function address(object) return object and tostring(object:GetAddress()) or '-' end
    -- (its facts, as one line to compare: the objects by address, and the join's mod message - a new one is shown
    -- when the session has a player, UIKit)
    local function facts(s)
        return table.concat({address(s.world),address(s.pc),address(s.gi),address(s.gm),address(s.gs),s.role,s.mode,
            tostring(s.mode_id),tostring(s.is_creative),tostring(s.is_playtest),tostring(s.is_vanilla_session),
            tostring(s.is_official),tostring(C.mods and C.mods.message)},'|')
    end
    local function refresh()
        local s=derive(R.local_player())
        local now=facts(s)
        if now==known then return end
        known,current,views=now,s,{}
        -- (the session as every mod's scope sees it: role, mode and where the mode came from)
        local source=s.role=='client' and (s.is_vanilla_session and 'a vanilla server' or 'the host, when joined')
            or s.role=='host' and 'this game' or 'no server'
        C.state('Core','Session',('%s, mode %s (%s), level %s'):format(s.role,s.mode,source,
            C.level(s.world) or '-'))
        for _,fn in ipairs(listeners) do fn(current) end
        -- (what the host sent for this level, kept until this game is there with its game state: net.lua)
        transport.flush()
        -- (a world that ends takes its Playtest with it: no change to tell)
        if not s.world then playtest=false
        elseif s.is_playtest~=playtest then
            playtest=s.is_playtest
            for _,fn in ipairs(playtest_listeners) do fn(current) end
        end
    end
    C.scoped=dofile(dir..'scope.lua')(R,C)
    dofile(dir..'game.lua')(R,C)
    C.files=dofile(dir..'files.lua')(R)
    C.report=dofile(dir..'report.lua')(R,C)
    R.prepare_directory('../Reports')   -- (the reports' folder, Saved/Reports: report.lua)
    C.modes=dofile(dir..'modes.lua')(R,C)
    -- (the report's state of this moment: report.lua, with the session and every mod's states)
    function C.save_report() return C.report.save(dir..'../',C.report.now(current,states)) end
    -- Each failure saves its report at once, with the state of that moment (user 04.12: a UIKit failure was only
    -- found later, its log overwritten by the next start; and with UIKit failed no window asks). Its own file, by
    -- date and time; the window in the menu tells where (UIKit).
    R.on('failure',function()
        C.last_report=C.save_report()
        R.log('Core','Bug report saved: %s',C.last_report)
    end)
    local net;net,transport=dofile(dir..'net.lua')(R,C)
    C.net=net
    C.abilities=dofile(dir..'abilities.lua')(R,C)
    -- (the level each world is, in the log: which map a match went on to, e.g. after a surrender)
    -- The moments a fact of the session can change; at each it is derived again (told only if it changed).
    -- A world begins and ends, and its local player arrives (the runtime's).
    R.on('world_begin',function(world)
        R.log('Core','World begin %s',C.level(world) or '?')
        refresh()
    end)
    R.on('local_player',refresh)
    R.on('world_end',function()
        R.log('Core','World end role=%s mode=%s',current.role,current.mode)
        refresh()
    end)
    -- The options in force switch from the next match's to this match's (C.options: the mode reads them).
    R.post('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:SetIsCurrentlyInMatch',refresh)
    -- (back in the main menu: off the server, what waited for a level is nobody's. Not at a world's end: travel passes
    -- a map between - live VM2 11-21 the host's mode and rules for Stoneage were dropped on arriving there)
    R.post('/Game/UserInterface/WB_MainMenu.WB_MainMenu_C:Construct',function() transport.left() end)
    -- The game mode (the host's) and the game state (a guest's comes later, by replication: the HUD's first showing
    -- is the game's sign that it is there) are there.
    R.post('/Game/Blueprints/Core/B_GameMode.B_GameMode_C:Initialize',refresh)
    -- (and the game state itself, as it begins play on every machine - live VM2+VM1 05.12: a Creative guest's HUD is
    -- not the in-game one, so its session kept no game state: mode 'B_CreativeGameMode_C', not Creative, and every
    -- marker was hidden on the guest)
    for _,state in ipairs({'Core/B_GameState.B_GameState_C','Gamemodes/CreativeMode/B_CreativeGameState.B_CreativeGameState_C'}) do
        R.post('/Game/Blueprints/'..state..':ReceiveBeginPlay',refresh)
    end
    for _,method in ipairs({'Initialize','ShowHUD','ShowTeamSelectionObjective'}) do
        R.post('/Game/Blueprints/UserInterface/B_IngameUIManager.B_IngameUIManager_C:'..method,refresh)
    end
    -- Creative's Playtest begins or ends (the host's game mode, every machine's game state).
    local CREATIVE='/Game/Blueprints/Gamemodes/CreativeMode/'
    for _,path in ipairs({'B_CreativeGameState.B_CreativeGameState_C:TogglePlayTestMultiCast','B_CreativeGameState.B_CreativeGameState_C:OnRep_IsPlayTestMode',
        'B_CreativeGameMode.B_CreativeGameMode_C:BeginPlayTest','B_CreativeGameMode.B_CreativeGameMode_C:EndPlayTest'}) do
        R.post(CREATIVE..path,refresh)
    end
    -- The game's pause menu, on Exit (Surrender), first takes the match's custom-match mark away (as for
    -- leaving to the main menu) and only then asks whether to surrender; a surrender keeps the player in
    -- the match without the mark: no Next Match Settings, the next match not the one chosen, a second
    -- surrender out to the main menu (user 11-20, found on VM2 in WB_IngameMenu). The mark as the menu
    -- opened goes back when the answer is a surrender.
    local markAtMenu
    R.post('/Game/UserInterface/WB_IngameMenu.WB_IngameMenu_C:Construct',function(menu)
        local gi=R.valid(StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetGameInstance(menu))
        markAtMenu=gi and gi.IsCustomMatch
    end)
    R.pre('/Game/Blueprints/Gamemodes/ObjectiveMode/B_ObjectivePlayerController.B_ObjectivePlayerController_C:SurrenderServer',function(pc)
        local gi=R.valid(StaticFindObject('/Script/Engine.Default__GameplayStatics'):GetGameInstance(pc))
        if gi and markAtMenu~=nil then gi.IsCustomMatch=markAtMenu end
    end)
    R.on('world_end',function() markAtMenu=nil end)
    -- The game's own connection failures, with their engine type, for both host and guest.
    -- The game's Blueprint overrides them, so the hooks go on its class.
    for _,event in ipairs({'HandleNetworkError','HandleTravelError'}) do
        R.post('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:'..event,function(_,kind,server)
            R.log('Core','%s type=%s server=%s',event,tostring(kind),tostring(server))
        end)
    end
    -- Who ended a connection, on either side: the kick and return-to-menu calls.
    for _,path in ipairs({'/Game/Blueprints/UserInterface/B_MenuUIManager.B_MenuUIManager_C:ShowMessageDialog',
        '/Script/Engine.PlayerController:ClientWasKicked',
        '/Script/Engine.PlayerController:ClientReturnToMainMenuWithTextReason',
        '/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C:ClientSetWasKicked',
        '/Script/PropWitchHuntModule.ProjectVersionBlueprint:KickPlayer'}) do
        R.post(path,function(_,...)
            local parts={}
            for i=1,select('#',...) do parts[i]=C.report.describe((select(i,...))) end
            R.log('Core','%s %s',path:match('([^:]+)$'),table.concat(parts,' '))
        end)
    end
    -- (and what the online session's mods say: hosting, joining, the host's identity, the main menu)
    C.mods=dofile(dir..'mods.lua')(R,C,transport,refresh)
    C.memory=dofile(dir..'memory.lua')(R,C)
    return C
end
