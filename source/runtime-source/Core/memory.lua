-- The player's match settings: two switches of Core (user 11-21: two settings, not one; the second only
-- about the game's Match Rules + rules):
--   Each game mode of Custom Match always keeps what its screen shows - its controls' values, its "Use Password" check box (never the password), and what mods
--     keep with them: its map (MapKit), its rules (RulesKit, Match Rules ++; user 11-21: the modes' settings differ, their sets do);
--     Creative keeps its own.
--   Remember settings (Core's RememberSettings): all that is kept lasts between launches - the first time a
--     screen opens in a launch it is as last hosted. Off: kept until the game quits.
--   Rules per mode (RulesPerMode): each mode keeps its own Match Rules + rules (every mod's
--     rules: their parts say shared() while it is off); off: all modes share one set. Kept between launches
--     with Remember settings, else this launch only.
--   C.memory.rules_per_mode() / set_rules_per_mode(on)   the second switch
--   C.memory.keep(key,value)      keep a screen's own choice (while on); C.memory.kept(key)
--   C.memory.register(id,part)    what a mod keeps of a Custom Match mode: part.save(options,mode) -> value (mode:
--                                 the game mode's path the record is for - the options may already show the next
--                                 one), part.load(value or nil, options, gi); part.shared(): the value is the one all
--                                 modes share now. options: the match options the screen's mode is kept from and
--                                 brought to (a save game, not a world's object: gi is the game instance). Parts come back in the order registered.
--   C.memory.shown_by(control,fn)  a game's control a mod hides and shows its option itself:
--                                 fn(w) -> whether the mod's control stands in for it on screen w
--   C.memory.switch(w,change)     the Custom Match screen's mode changes by a mod's control: change()
--                                 makes it; the old mode is kept and the new one brought back
return function(R,C)
    local config=C.mods.config
    local M={}
    -- Each control of a screen and the option it sets. A control the screen hides for the mode is
    -- not kept, so a hidden value (Tournament in Fill a Pot) never comes back.
    local CONTROLS={
        match={CheckBox_EnableIdleKick='EnableIdleKick',CheckBox_LiveRuleEditing='IsLiveGameRuleEditingAllowed',
            CheckBox_Public='IsPublic',CheckBox_RecordingMode='IsRecordingMode',CheckBox_ShowAlliedWitches='ShowAllyWitches',
            CheckBox_SpecatorsCanSeeWitches='SpectatorsCanSeeWitches',CheckBox_DisableStartTimer='DisableStartMatchTimer',
            CheckBox_TournamentMode='IsTournamentMode',Slider_TournamentHunters='TournamentHuntersCount',
            Slider_HideTime='HideTime',Slider_SearchTime='SeekTime',Slider_MaxPlayers='MaxPlayers',
            Slider_HunterRatio='MaxRandomHuntersPercental',Slider_RequiredPlayersPerTeam='RequiredPlayersPerTeam',
            Slider_WitchLives='WitchLives',ComboBox_TeamChoice='TeamSwitchingOption',Slider_ImpostorTasks='ImpostorTasks',
            Slider_ImpostorCooldown='ImpostorTransformCooldown',Slider_ImpostorWitches='ImpostorWitchAmount'},
        creative={CheckBox_Public='IsPublicCreative',Slider_MaxPlayers='MaxPlayers'},
    }
    local text=R.text
    local standins={}   -- game control -> fn(w): a mod's control shows its option instead
    function M.shown_by(control,fn) standins[control]=fn end
    function M.rules_per_mode() return config.RulesPerMode==true end
    function M.set_rules_per_mode(on) config.RulesPerMode=on;R.save_settings('Core') end
    local function lasting() return config.RememberSettings==true end
    local session={}   -- (what is kept this launch only: Remember settings off)
    -- The record, always whole (a saved one may lack its modes: only Creative kept, or an empty table not
    -- written back by the settings file; live VM1 11-20 'Core stopped working' choosing a mode).
    local function kept()
        local store
        if lasting() then config.remembered=config.remembered or {};store=config.remembered else store=session end
        store.modes=store.modes or {};store.shared=store.shared or {}
        return store
    end
    local function save() if lasting() then R.save_settings('Core') end end
    function M.keep(key,value) kept()[key]=value;save() end
    function M.kept(key) return kept()[key] end
    R.options(function(rows,U)
        -- (the report with this moment's state, from the game's own Settings - reachable in a match from the pause
        -- menu without leaving the server; user 11-21: only the main menu had it)
        local report=U.button(rows,{label='Save report',tooltip='Saves the logs and the state of this moment to the game\'s Saved\\Reports folder: press it when something goes wrong, without leaving the match.',
            on_click=function() U.save_report() end})
        return {report,(U.checkbox(rows,{label='Remember settings',value=lasting(),
            tooltip='Each game mode\'s Custom Match settings and map, and Creative\'s, stay as you left them after a restart. Off: they are kept until you quit the game.',on_change=function(on)
            -- (what was kept goes on: to the file when on, to this launch only when off)
            if on then config.remembered=session;session={} else session=config.remembered or {};config.remembered=nil end
            config.RememberSettings=on
            R.save_settings('Core')
        end})),(U.checkbox(rows,{label='Rules per mode',value=M.rules_per_mode(),
            tooltip='Each game mode keeps its own Match Rules + rules: changing them in one mode does not change the others. Off: all modes use the same rules.',
            on_change=function(on) M.set_rules_per_mode(on) end}))}
    end)
    local parts={}
    function M.register(id,part) part.id=id;parts[#parts+1]=part end
    local function shared(part) return part.shared~=nil and part.shared() end
    -- A mode: the game's mode and the mod mode its options choose (Fill a Pot and Fill a Pot+ are two).
    local function path(options) return options.GameMode:GetFullName():match('(%S+)$') end
    function M.mode_key(options)
        local chosen=C.modes.chosen(options)
        return path(options)..(chosen and '+'..chosen or '')
    end
    -- The record a mode is kept in: its own (Each mode) or the one all modes share.

    -- old: the record this one replaces (the same mode's): a control not shown at this moment keeps the
    -- value it had there (live 11-20: kept as the screen was left, the controls were already hidden and
    -- the Fill a Pot+ record lost all but two of its values - the screen then opened with the game's own).
    -- mode: the game mode's path the record is for (live 11-20: kept as the mode changes, the options
    -- already held the new mode, and Match Rules ++ marked Fill a Pot+'s rules Hunt a Hag's).
    -- The "Use Password" check box is no match option: the game reads it from the Custom Match screen's own box as it
    -- hosts, and a new screen (each world's) starts with it off - so it is kept with its mode's record like the options
    -- and put back. The password itself is never kept (user 11-22: no secret on disk; it is typed each time, as in the
    -- game).
    local function password_check(w) return w.CheckBoxField_Password end
    local function read_password(w,old)
        local field=password_check(w)
        if not field:IsVisible() then return old and old.password end
        return field.CheckBox:IsChecked()
    end
    -- record nil or without it (a mode never kept): the check box stays as it is.
    local function put_password(w,record)
        local on=record and record.password
        if on==nil then return end
        password_check(w).CheckBox:SetIsChecked(on)
    end
    local function snapshot(which,w,options,old,mode)
        -- (Creative's mode is the game's own, and its map and saved layout are the ones just picked in its
        -- list before its screen opens: only a Custom Match record keeps a mode and the mods' parts)
        local match=which=='match'
        local record={mode=match and (mode or path(options)) or nil,vanilla=config[C.mods.VANILLA[which].key],fields={},parts={}}
        for control,name in pairs(CONTROLS[which]) do
            if w[control]:IsVisible() or standins[control] and standins[control](w) then record.fields[name]=options[name]
            elseif old and old.fields then record.fields[name]=old.fields[name] end
        end
        if match then
            record.password=read_password(w,old)
            for _,part in ipairs(parts) do
                local value=part.save(options,record.mode)
                record.parts[part.id]=value
                if shared(part) then kept().shared[part.id]=value end   -- (the one value all modes share)
            end
        end
        return record
    end
    -- A record's Vanilla server box. In Custom Match the box can choose the mode (Fill a Pot+ is Fill a Pot with it off),
    -- and a record may say the other mode's: kept while the mod of that mode was not there (live VM2 26.12: the box
    -- unticked itself). The mode the record is of goes first.
    local function put_vanilla(which,options,value,key)
        C.mods.set_vanilla(which,value)
        if not key or M.mode_key(options)==key then return end
        C.mods.set_vanilla(which,not value)
        if M.mode_key(options)~=key then C.mods.set_vanilla(which,value) end   -- (its mod is gone: neither gives it)
    end
    -- record nil: a mode never kept (its controls as the game sets them, the mods' parts their defaults).
    -- key: the mode the record is of (Creative has none).
    local function bring(which,gi,options,record,key)
        record=record or {fields={},parts={}}
        if record.vanilla~=nil then put_vanilla(which,options,record.vanilla,key) end
        for _,name in pairs(CONTROLS[which]) do
            if record.fields[name]~=nil then options[name]=record.fields[name] end
        end
        if which=='match' then
            for _,part in ipairs(parts) do part.load((shared(part) and kept().shared or record.parts or {})[part.id],options,gi) end
        end
    end
    local function target(which,gi) return which=='creative' and gi.CreativeMatchOptions or gi.NextMatchOptions end
    local GP=StaticFindObject('/Script/Engine.Default__GameplayStatics')
    local screens={}
    -- Hosting: the mode as hosted, and which was hosted last.
    R.pre('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:HostGame',function(gi)
        local which=gi.UsedMatchOptions:GetAddress()==gi.CreativeMatchOptions:GetAddress() and 'creative' or 'match'
        local w=R.valid(screens[which])
        if not w then return end
        local options=target(which,gi)
        local store=kept()
        if which=='creative' then store.creative=snapshot(which,w,options,store.creative)
        else local key=M.mode_key(options);store.modes[key]=snapshot(which,w,options,store.modes[key]);store.last=key end
        save()
    end)
    -- The first time a screen opens this launch: the mode last hosted, as hosted.
    local restored={}
    local function restore(which,w)
        if restored[which] or not lasting() or not config.remembered then return end
        restored[which]=true
        local store=kept()
        local record=which=='creative' and store.creative or store.last and store.modes[store.last]
        if not record then C.state('Core','Remembered '..which,'nothing kept yet - the game\'s own settings');return end
        R.log('Core','Bringing back %s settings (mode %s)',which,tostring(record.mode))
        local gi=GP:GetGameInstance(w)
        local options=target(which,gi)
        local mode=which=='match' and R.asset(record.mode)
        if mode then options:SetGameMode(mode) else R.log('Core','Remembered mode %s not loaded - the game\'s own mode',tostring(record.mode)) end
        bring(which,gi,options,record,which=='match' and store.last or nil)
        -- (user 11-20: the screen opened with the game's defaults; the log tells what was brought)
        R.log('Core','Remembered %s (%s): hide %s, search %s, rules editing %s, idle kick %s',which,tostring(store.last),
            tostring(options.HideTime),tostring(options.SeekTime),tostring(options.IsLiveGameRuleEditingAllowed),tostring(options.EnableIdleKick))
    end
    -- Play's Creative button uses NextMatchOptions as a scratch buffer for its map list (it copies
    -- Creative's options over it; CloseMapList sets Hide and Seek): the Custom Match draft waits in
    -- the game's CustomMatchOptions meanwhile. (CopyMatchOptions omits SpectatorsCanSeeWitches.)
    local away=false
    -- Leaving the Custom Match screen for another menu keeps what it shows now (its mode's record),
    -- also without hosting or a change of mode (set below, with the screen's mode handling).
    local keep_screen
    local function copy(to,from)
        to:CopyMatchOptions(from)
        to.SpectatorsCanSeeWitches=from.SpectatorsCanSeeWitches
    end
    R.pre('/Game/UserInterface/Play/WB_Play.WB_Play_C:BndEvt__CreativeMode_K2Node_ComponentBoundEvent_1_Clicked__DelegateSignature',function(w)
        local gi=GP:GetGameInstance(w)
        copy(gi.CustomMatchOptions,gi.NextMatchOptions)
        away=true
    end)
    R.pre('/Game/Blueprints/UserInterface/B_MenuUIManager.B_MenuUIManager_C:ChangeMenu',function(ui,state)
        -- (not while Creative borrows the next match's options: they are its scratch then)
        if not away then keep_screen() end
        if not away or state~=7 and state~=9 and state~=1 then return end
        away=false
        local gi=GP:GetGameInstance(ui)
        copy(gi.NextMatchOptions,gi.CustomMatchOptions)
    end)
    local custom='/Game/UserInterface/Play/WB_Custommatch.WB_Custommatch_C:'
    -- The game's own loader shows every option of the screen but these two: their boxes stay as
    -- built, unchecked, while the options (what is hosted) are on.
    -- (controls named; their options are CONTROLS's - audit 11-20: the pairs were written again here)
    local UNSHOWN={'CheckBox_SpecatorsCanSeeWitches','CheckBox_DisableStartTimer'}
    local shown   -- the mode the screen's list shows
    local function showing(w) shown=text(w.ComboBox_GameMode.SelectedOption) end
    R.post(custom..'LoadCustomMatchOptions',function(w)
        showing(w)
        for _,box in ipairs(UNSHOWN) do w[box]:SetIsCheckedWithoutEvent(w.NextMatchOptions[CONTROLS.match[box]]==true) end
    end)
    local current   -- {key, mode, screen}: the mode the Custom Match screen shows
    local function ours(w) return not w.InGame end
    R.pre(custom..'Construct',function(w)
        if w.InGame then return end
        screens.match=w
        restore('match',w)
    end)
    R.post(custom..'Construct',function(w)
        if ours(w) then
            local o=w.NextMatchOptions
            current={key=M.mode_key(o),mode=path(o),screen=w:GetAddress()}
            local record=kept().modes[current.key]
            put_password(w,record)
            R.log('Core','Custom Match shows %s: hide %s, search %s, rules editing %s, idle kick %s, password %s',current.key,
                tostring(o.HideTime),tostring(o.SeekTime),tostring(o.IsLiveGameRuleEditingAllowed),tostring(o.EnableIdleKick),
                record and record.password~=nil and (record.password and 'on (kept)' or 'off (kept)') or 'as the screen starts')
        end
    end)
    -- What the screen shows, kept for the mode it shows.
    local function keep(w)
        if not current or current.screen~=w:GetAddress() then return end
        local record=snapshot('match',w,w.NextMatchOptions,kept().modes[current.key],current.mode)
        kept().modes[current.key]=record
        save()
    end
    -- The screen shows the options' mode now: its own values come back over the game's defaults; a
    -- new mode is loaded into the screen (loading writes the defaults again: they come back the same,
    -- no second load; live 11-19 it looped).
    -- The game writes Hide and Seek's times for the map whenever the screen updates (SetHideAndSeekTimes,
    -- also after a mode's own were brought back: Hide Time 55 showed 25, live VM2 11-19): while a mode
    -- is being brought back (this frame), its own times go back into the options and their sliders.
    local bringing
    local TIMES={'Slider_HideTime','Slider_SearchTime'}
    R.post(custom..'SetHideAndSeekTimes',function(w)
        if not (bringing and ours(w)) then return end
        for _,slider in ipairs(TIMES) do
            local name=CONTROLS.match[slider]
            local v=bringing.fields[name]
            if v~=nil then w.NextMatchOptions[name]=v;w[slider]:SetRealValue(v) end
        end
    end)
    local function arrive(w)
        local options=w.NextMatchOptions
        local key,back=M.mode_key(options),current and current.screen==w:GetAddress()
        local new=not (back and current.key==key)   -- (another mode on screen, its record its own or the shared one)
        current={key=key,mode=path(options),screen=w:GetAddress()}
        if not back then return end   -- (a screen being built: restore() brought the mode last hosted)
        bring('match',GP:GetGameInstance(w),options,kept().modes[key],key)
        put_password(w,kept().modes[key])
        if new then
            bringing=kept().modes[key];R.next_frame(function() bringing=nil end)
            showing(w);w:LoadCustomMatchOptions()
            -- (the rules screens show and change the menu world's rule values, one set for every mode: the
            -- mode's own rules brought into the options go into them too, the game's own way - user 11-20:
            -- gravity stayed the last mode's, a switched-off spell came back on)
            w:LoadGameRules()
        end
    end
    -- The game writes a mode's defaults into the options whenever a mode is chosen (in this one place):
    -- before, the mode shown is kept; after, the chosen mode's own come back.
    R.pre(custom..'SetGameModeDefaultValues',function(w) if ours(w) then keep(w) end end)
    R.post(custom..'SetGameModeDefaultValues',function(w) if ours(w) then arrive(w) end end)
    -- Loading options selects their mode in the list again, which the game handles as a choice (its
    -- defaults again): a choice of the mode the list already shows changes nothing.
    -- Another mode chosen is kept here, before the game handles the choice: handling it, the game first shows
    -- the chosen mode's controls and hides the others, then writes its defaults - kept only there, a control
    -- the new mode hides kept its old value (live VM2 23.11: Hide and Seek's Hide Time 1:30 came back 25).
    local CHANGE=custom..'BndEvt__ComboBox_GameMode_K2Node_ComponentBoundEvent_0_OnSelectionChanged__DelegateSignature'
    R.pre(CHANGE,function(w)
        if not ours(w) then return end
        if text(w.ComboBox_GameMode.SelectedOption)==shown then return true end
        keep(w)
    end)
    -- The Vanilla server box chooses the mod mode (no defaults of the game's): kept and brought the same.
    -- A mode the box does not change (Hide and Seek: no mod mode) is still the one shown: its record takes the
    -- box as it is now (live VM2 27.11: the box ticked on Hide and Seek came back off from the record).
    function M.switch(w,change)
        local on=ours(w)
        if on then keep(w) end
        change()
        if on and current and M.mode_key(w.NextMatchOptions)==current.key then keep(w) end
        if on then arrive(w) end
    end
    keep_screen=function() local w=R.valid(screens.match);if w then keep(w) end end
    -- The screens are the world's: a menu screen of the world left behind is not the one shown (live
    -- 11-20: leaving a match, the lobby's old Custom Match screen was kept, and its rules read from
    -- the match's ending world stopped Core).
    R.on('world_end',function() screens,current={},nil end)
    R.pre('/Game/UserInterface/CreativeMode/WB_CreativeGame.WB_CreativeGame_C:Construct',function(w)
        screens.creative=w
        restore('creative',w)
    end)
    return M
end
