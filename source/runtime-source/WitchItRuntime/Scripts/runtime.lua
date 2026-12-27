-- The runtime every package is built on: hooks, world events, timers, settings and
-- native primitives. It knows nothing about any mod.
local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
return function()
    local R={json=dofile(dir..'json.lua'),base64=dofile(dir..'base64.lua'),lz=dofile(dir..'lz.lua')}
    local gameplay=StaticFindObject('/Script/Engine.Default__GameplayStatics')

    -- UE4SS passes hook parameters wrapped; callbacks receive plain values.
    local function unwrap(x)
        if type(x)=='userdata' and type(x.type)=='function' then
            local kind=x:type()
            if kind=='RemoteUnrealParam' or kind=='LocalUnrealParam' then return x:get() end
        end
        return x
    end
    function R.valid(x)
        x=unwrap(x)
        if x~=nil and x:IsValid() then return x end
    end
    local V=dofile(dir..'values.lua')
    R.values,R.text=V.values,V.text
    function R.log(pkg,fmt,...) print('['..pkg..'] '..string.format(fmt,...)..'\n') end

    -- Mods ----------------------------------------------------------------------
    -- R.manifests: every installed mod's manifest by id (main.lua). R.owner(...) is the mod whose
    -- code made this call: the nearest caller on the stack in a mod's folder, past the runtime and
    -- the mods named (an API asks for its caller); nil when no mod past them made it (Core's own call - Core asks
    -- for its caller too). R.mod_name(id) is the mod's own name.
    R.manifests={}
    local function package_of(source)
        local id
        for part in source:gmatch('[^/\\]+') do if R.manifests[part] then id=part end end
        return id
    end
    function R.owner(...)
        local skip={WitchItRuntime=true}
        for _,id in ipairs({...}) do skip[id]=true end
        for level=2,64 do
            local info=debug.getinfo(level,'S')
            if not info then break end
            local id=package_of(info.source)
            if id and not skip[id] then return id end
        end
    end
    function R.mod_name(id) local m=R.manifests[id];return m and m.name or id end
    -- A mod's options for the game's Settings > Mods, under the mod's name: build(rows,U) adds its
    -- controls (UIKit's) and returns them. R.option_groups() in the order the mods made them.
    local option_groups={}
    -- (title: the heading the player reads, when the mod's name says nothing to them: a library's)
    function R.options(build,title) option_groups[#option_groups+1]={id=R.owner(),build=build,title=title} end
    function R.option_groups() return option_groups end

    -- Events --------------------------------------------------------------------
    -- world_begin(world), world_end, local_player(pc), match_start(gs), round_start(gs),
    -- match_end(gs), player_joined(ps), player_left(ps), layout_saved(info), layout_loaded(info),
    -- layout_cleared(info): Creative's Clear Map emptied the map ({world}; no layout loads, no level begins),
    -- actor_beginning(actor): any actor about to begin play (its BeginPlay not run yet);
    -- actor_begin(actor): any actor that began play; actor_end(actor, reason): any actor about to end,
    -- still valid (reason: EEndPlayReason, 0 destroyed),
    -- failure(why): a mod failure at a place in the code (file and line) not failed at before in this run.
    local events={}
    local emit
    local announced={}   -- (the places in the code that failed: a failure there again is the same one)
    local logged={}
    -- Every mod callback runs here: a failure is logged with its trace and the callbacks
    -- after it still run.
    function R.call(fn,...)
        local ok,value=xpcall(fn,debug.traceback,...)
        if ok then return value end
        -- A failure in a frequent hook repeats unchanged; one line tells it.
        if not logged[value] then logged[value]=true;print('[Error] '..tostring(value)..'\n') end
        -- (each new place once - user 04.12: a report for every failure, not only the first; an error in a frequent
        -- hook repeats at its place every frame)
        local place=tostring(value):match('^(.-:%d+):') or tostring(value):match('^[^\n]*')
        if not announced[place] then announced[place]=true;emit('failure',value) end
    end
    -- fn(...), then after() whether fn failed or not; fn's failure then goes on with its trace (a
    -- state that must close: an undo step, a flag).
    function R.finally(fn,after,...)
        local r=table.pack(xpcall(fn,debug.traceback,...))
        after()
        if not r[1] then error(r[2],0) end
        return table.unpack(r,2,r.n)
    end
    function R.on(event,fn)
        events[event]=events[event] or {}
        table.insert(events[event],fn)
    end
    emit=function(event,...)
        for _,fn in ipairs(events[event] or {}) do R.call(fn,...) end
    end

    -- Timers --------------------------------------------------------------------
    -- Each returns a cancel function. Timers end with their world unless they survive it.
    local pending={} -- [handle] = true to cancel at world end, false to survive
    local function schedule(enqueue,delay,fn,survive)
        local handle
        handle=enqueue(delay,function()
            if pending[handle]==nil then return end
            pending[handle]=nil
            R.call(fn)
        end)
        pending[handle]=not survive
        return function()
            if pending[handle]~=nil then
                pending[handle]=nil
                CancelDelayedAction(handle)
            end
        end
    end
    function R.next_frame(fn) return schedule(ExecuteInGameThreadAfterFrames,1,fn) end
    -- (The engine's delay is whole milliseconds: 2.5 s * 1000 arrives as 2500.0.)
    function R.after(ms,fn,survive) return schedule(ExecuteInGameThreadWithDelay,math.floor(ms+.5),fn,survive) end

    -- Hooks ---------------------------------------------------------------------
    -- R.pre(path,fn) runs before a function; returning true skips the original - except a Blueprint function
    -- with results (out parameters), which runs always (the native part reads and changes its parameters
    -- before it: R.native.frame). R.post(path,fn) runs after it; a returned value replaces the result.
    -- A hook installs once the function's class exists. Blueprint functions get their PRE hook from the
    -- native part (intercept, or observe for one with results: chosen here from the function's schema -
    -- user 11-21: two hook kinds chosen by memory, and a wrong one silently switched a hook off),
    -- native functions from RegisterHook.
    local hooks={}
    local function dispatch(h,phase,...)
        local args=table.pack(...)
        local raw=table.pack(...)
        -- Output parameters stay wrapped so callbacks can :set() them.
        local shift=phase=='post' and h.native and h.returns and 1 or 0
        for i=1,args.n do
            if i<=1+shift or not h.outputs[i-1-shift] then args[i]=unwrap(args[i]) end
        end
        if not R.valid(args[1]) then return end
        raw[1]=args[1]
        local result
        local skip=phase=='pre' and not h.observe
        local outer=R.current_hook
        R.current_hook=h.name..(phase=='post' and ' (after)' or '')   -- (the game's call the mods are in: for the log)
        for _,callback in ipairs(h[phase]) do
            local input=callback.raw and raw or args
            local value=R.call(callback.fn,table.unpack(input,1,input.n))
            if phase=='pre' then
                if value==true and not skip and not h.told then h.told=true;R.log('WitchItRuntime','%s runs anyway: a call with results cannot be skipped',h.path) end
                result=result or skip and value==true
            elseif value~=nil then result=value end
        end
        R.current_hook=outer
        return result
    end
    local function intercept(h)
        R.native[h.observe and 'observe' or 'intercept'](h.path,function(...) return dispatch(h,'pre',...) end)
        h.intercepted=true
    end
    -- A lookup by path costs milliseconds (hundreds of hooks at start): the function is looked
    -- up once, its class once per class.
    local defaults={}
    local function install(h)
        if h.installed then return end
        local fn=R.valid(StaticFindObject(h.path))
        if not fn then return end
        h.installed=true
        defaults[h.class]=defaults[h.class] or StaticFindObject(h.class):GetCDO()
        local schema=WitchItNativeFunctionSchema(defaults[h.class],h.name)
        h.outputs={}
        h.returns=schema.return_name~=nil
        -- (only real outputs: the schema writes out=false for EVERY input parameter; a table of those falses made any
        -- function with an input "one with results" that a PRE could never skip - since 21.11 0c0b6c10, found live VM2
        -- 11-22 when a rebound Creative key was held back in the log and still ran, TODO 237/290)
        for i=1,schema.count do if schema['out:'..i] then h.outputs[i]=true end end
        h.native=fn:GetFunctionFlags() & 0x400~=0
        h.observe=not h.native and (h.returns or next(h.outputs)~=nil)
        if h.native then
            RegisterHook(h.path,function(...) dispatch(h,'pre',...) end,function(...) return dispatch(h,'post',...) end)
        else
            if #h.pre>0 then intercept(h) end
            RegisterHook(h.path,function(...) return dispatch(h,'post',...) end)
        end
    end
    -- One notification per class installs all of its hooks once the class exists.
    local classes={}
    -- While the game starts, hooks wait in a queue and go in a few per frame (R.install_next), so
    -- the game keeps drawing; a class that gets an object meanwhile has its hooks at once.
    local later,queue,next_index=false,{},1
    function R.hooks_later(on)
        later=on
        if not on then while R.install_next() do end end
    end
    function R.install_next()
        local h=queue[next_index]
        if not h then return false end
        next_index=next_index+1
        install(h)
        return true
    end
    function R.hooks_waiting() return #queue-next_index+1 end
    function R.installs_total() return #queue end
    local function hook(path,phase,fn,raw)
        local h=hooks[path]
        if not h then
            local class,name=path:match('^(.*):([^:]+)$')
            h={path=path,class=class,name=name,pre={},post={}}
            hooks[path]=h
            if not classes[class] then
                local list={}
                classes[class]=list
                -- Returning true ends the notification: once the class's hooks are in, every later
                -- object of it (each actor of a loading map, for /Script/Engine.Actor) would
                -- otherwise cross into Lua for nothing.
                NotifyOnNewObject(class,function()
                    local done=true
                    for _,x in ipairs(list) do install(x);done=done and x.installed==true end
                    return done
                end)
            end
            table.insert(classes[class],h)
        end
        table.insert(h[phase],{fn=fn,raw=raw})
        -- A Blueprint function installed for POST alone gets its intercept on the first PRE.
        if h.installed and phase=='pre' and not h.intercepted and not h.native then intercept(h) end
        if not later then install(h)
        elseif not h.queued then h.queued=true;queue[#queue+1]=h end
    end
    function R.post(path,fn) hook(path,'post',fn) end
    -- Raw PRE inputs keep the parameter wrappers so a callback can rewrite them.
    -- Context is still unwrapped; ordinary callbacks retain their value arguments.
    function R.pre(path,fn,raw) hook(path,'pre',fn,raw) end

    -- Objects of the current world ----------------------------------------------
    local world,pc,worldAddress,pcAddress
    -- The world and the local player as the runtime follows them (the one place: Core's session reads them).
    function R.local_player() return world,pc end
    function R.find_all(path)
        local class=R.valid(StaticFindObject(path))
        -- (a guest changing rounds is between worlds: the old one is gone before the next one begins)
        if not class or not R.valid(world) then return {} end
        local out={}
        if class:IsChildOf(StaticFindObject('/Script/Engine.Actor')) then
            gameplay:GetAllActorsOfClass(world,class,out)
        elseif class:IsChildOf(StaticFindObject('/Script/UMG.UserWidget')) then
            StaticFindObject('/Script/UMG.Default__WidgetBlueprintLibrary'):GetAllWidgetsOfClass(world,out,class,false)
        elseif class:IsChildOf(StaticFindObject('/Script/Engine.GameInstance')) then
            out[1]=gameplay:GetGameInstance(world)
        else
            for _,object in ipairs(FindAllOf(path:match('%.([^%.]+)$')) or {}) do
                if R.valid(object) and object:IsA(class) and object:GetWorld():GetAddress()==worldAddress then
                    out[#out+1]=object
                end
            end
        end
        for i,x in ipairs(out) do out[i]=unwrap(x) end
        return out
    end
    function R.find(path) return R.find_all(path)[1] end
    -- A picture from a PNG file (a mod's own icons) as a texture: loaded once, kept while valid. It needs no world
    -- (a guest's abilities are made again between two worlds).
    local pictures={}
    function R.picture(file)
        local texture=pictures[file] and R.valid(pictures[file])
        if texture then return texture end
        local images=StaticFindObject('/Script/Engine.Default__KismetRenderingLibrary')
        texture=R.valid(images:ImportFileAsTexture2D(images,file))
        pictures[file]=texture
        return texture
    end

    -- Files and settings ----------------------------------------------------------
    -- Every package's files live under Saved/WitchItRuntime/<package>/.
    local storage=dofile(dir..'files.lua')()
    local saved=StaticFindObject('/Script/Engine.Default__KismetSystemLibrary'):GetProjectSavedDirectory()
    saved=type(saved)=='string' and saved or saved:ToString()
    local root=saved:gsub('[/\\]+$','')..'/WitchItRuntime/'
    R.saved_root=root
    R.native=dofile(dir..'native.lua')(R)
    local level_loading=dofile(dir..'assets.lua')(R)
    R.native.file_read=storage.read
    R.native.file_write=storage.write
    R.native.file_list=storage.list
    R.native.file_remove=storage.remove
    local function clone(t)
        if type(t)~='table' then return t end
        local out={}
        for k,v in pairs(t) do out[k]=clone(v) end
        return setmetatable(out,getmetatable(t))
    end
    local settings={}
    -- A package's settings: its saved values over the given defaults, loaded once.
    function R.settings(pkg,defaults)
        if not settings[pkg] then
            local value=clone(defaults)
            local bytes=storage.read(root..pkg..'/settings.json')
            if bytes then
                for k,v in pairs(R.json.decode(bytes)) do value[k]=v end
            end
            settings[pkg]=value
        end
        -- (several modules may share a package's settings: each one's defaults fill what is missing)
        for k,v in pairs(defaults) do if settings[pkg][k]==nil then settings[pkg][k]=clone(v) end end
        return settings[pkg]
    end
    function R.save_settings(pkg) assert(storage.write(root..pkg..'/settings.json',R.json.encode(settings[pkg]))) end
    function R.prepare_directory(rel) assert(storage.mkdir(root..rel)) end
    R.prepare_directory('WitchItRuntime')
    dofile(dir..'keys.lua')(R,function() return pc end,emit)

    -- World lifetime --------------------------------------------------------------
    -- A world begins with its first sign (map load, game state, local controller) and
    -- ends on travel or when the local controller leaves it.
    local function end_world()
        if not world then return end
        world,pc,worldAddress,pcAddress=nil,nil,nil,nil
        local old=pending
        pending={}
        for handle,cancel in pairs(old) do
            if cancel then CancelDelayedAction(handle) else pending[handle]=false end
        end
        emit('world_end')
    end
    local function begin_world(w)
        if worldAddress==w:GetAddress() then return end
        end_world()
        world,worldAddress=w,w:GetAddress()
        emit('world_begin',w)
    end
    local function local_player(actor)
        begin_world(actor:GetWorld())
        pc,pcAddress=actor,actor:GetAddress()
        emit('local_player',actor)
    end
    local function observe_pc(actor)
        if R.valid(actor) and actor:IsA(StaticFindObject('/Script/Engine.PlayerController'))
            and actor:IsLocalPlayerController()
            and (worldAddress~=actor:GetWorld():GetAddress() or pcAddress~=actor:GetAddress()) then
            local_player(actor)
        end
    end
    -- (a level loads from the game's LoadMap until it returns: no asset is asked for meanwhile - assets.lua)
    RegisterLoadMapPreHook(function() level_loading(true);end_world() end)
    RegisterLoadMapPostHook(function(_,w)
        level_loading(false)
        w=R.valid(w)
        if w then begin_world(w) end
    end)
    RegisterInitGameStatePostHook(function(context)
        context=R.valid(context)
        if context then begin_world(context:GetWorld()) end
    end)
    RegisterBeginPlayPreHook(function(actor) emit('actor_beginning',unwrap(actor)) end)
    RegisterBeginPlayPostHook(function(actor)
        actor=unwrap(actor)
        observe_pc(actor)
        emit('actor_begin',actor)
    end)
    RegisterEndPlayPreHook(function(actor,reason)
        actor,reason=unwrap(actor),unwrap(reason)
        emit('actor_end',actor,reason)
        -- 1 = level transition, 4 = quit.
        if reason==1 or reason==4 or actor:GetAddress()==pcAddress then end_world() end
    end)
    -- A guest's controller may begin play before Lua sees it; these native calls reach it.
    R.pre('/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C:ClientSetRevisionNumber',observe_pc)
    for _,method in ipairs({'Initialize','ShowHUD','ShowTeamSelectionObjective'}) do
        R.post('/Game/Blueprints/UserInterface/B_IngameUIManager.B_IngameUIManager_C:'..method,function(ui)
            observe_pc(gameplay:GetPlayerController(ui,0))
        end)
    end

    -- Match events ----------------------------------------------------------------
    local base='/Game/Blueprints/Core/'
    -- The skill countdown bypasses StartGame/OnGameStartedMulti. The reliable
    -- objective multicast marks every half on both countdown and Ready paths.
    R.post('/Game/Blueprints/Gamemodes/ObjectiveMode/B_ObjectiveGameState.B_ObjectiveGameState_C:OnMatchStartedMulti',function(gs)
        emit('match_start',gs)
        emit('round_start',gs)
    end)
    R.post(base..'B_GameState.B_GameState_C:OnMatchEndedMulti',function(gs) emit('match_end',gs) end)
    -- The objective game mode overrides the base login functions and calls them; the
    -- event fires once, when the outermost call returns.
    for name,event in pairs({K2_PostLogin='player_joined',K2_OnLogout='player_left'}) do
        local depth=0
        for _,class in ipairs({base..'B_GameMode.B_GameMode_C:',
            '/Game/Blueprints/Gamemodes/ObjectiveMode/B_ObjectiveGameMode.B_ObjectiveGameMode_C:'}) do
            R.pre(class..name,function() depth=depth+1 end)
            R.post(class..name,function(_,controller)
                depth=depth-1
                if depth==0 and R.valid(controller) then emit(event,controller.PlayerState) end
            end)
        end
    end

    -- Layout save and load --------------------------------------------------------
    -- (which side this machine is - Core's C.owns - is not the runtime's to say: review 11-22, it was a second role source)
    local function layout_info(id) return {world=world,layout_id=id} end
    R.native.save_load(function(phase,autosave,name,target,success)
        if phase=='complete' and success then
            local info=layout_info(target)
            info.name,info.autosave=name,autosave
            emit('layout_saved',info)
        end
    end,function(phase,target,success,name,world)
        if phase=='return' and success then
            local info=layout_info(target)
            info.name,info.map_name=name,world
            emit('layout_loaded',info)
        end
    end)
    -- Clear Map (the Creative menu's, and Save Layout's "then clear") is the game mode's NewLayout: it removes every
    -- placed object and the layout's name, and loads nothing (TODO 324: what was kept for the map stayed the last one's).
    R.post('/Game/Blueprints/Gamemodes/CreativeMode/B_CreativeGameMode.B_CreativeGameMode_C:NewLayout',function()
        emit('layout_cleared',{world=world})
    end)

    -- A runtime loaded into a running world finds its local controller once.
    R.next_frame(function()
        for _,actor in ipairs(FindAllOf('PlayerController') or {}) do
            if R.valid(actor) and actor:IsLocalPlayerController() then local_player(actor);break end
        end
    end)
    return R
end
