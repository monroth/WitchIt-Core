-- A bug report: the logs, recent crash reports, mod settings and the state of this moment in one zip archive (the
-- Save report button: C.save_report). Plain Lua: the game also runs under Proton, with no archiver to call.
--   describe(value)          a game value as text: its ToString, else its full name, else its array's size
--   now(session, states)     the state of this moment as text: the session, what this server or its host said of
--                            itself, the match options, every field of the game's own objects and online sessions,
--                            the probes' answers and every mod's states (Core's C.state)
--   folder                   where reports are saved: the game's Saved/Reports, beside its crash reports (user 17.12:
--                            «можно куда-то тоже в аппдату… аниум сказал что странно это что в downloads»); made at startup
--   save(mods, now)          the archive in that folder (now: put in as now.txt); its path
return function(R, C)
    local table32={}
    for i=0,255 do
        local c=i
        for _=1,8 do c=(c>>1)~((c&1)==1 and 0xedb88320 or 0) end
        table32[i]=c
    end
    local function crc32(bytes)
        local c=0xffffffff
        for i=1,#bytes do c=table32[(c~bytes:byte(i))&255]~(c>>8) end
        return c~0xffffffff
    end
    -- Stored entries: the archive is small and needs no compressor.
    local function zip(files)
        local body,directory,offset={},{},0
        for _,file in ipairs(files) do
            local crc,size,name=crc32(file.bytes),#file.bytes,file.name
            local entry=string.pack('<I4I2I2I2I2I2I4I4I4I2I2',0x04034b50,20,0,0,0,0x21,crc,size,size,#name,0)..name
            body[#body+1]=entry;body[#body+1]=file.bytes
            directory[#directory+1]=string.pack('<I4I2I2I2I2I2I2I4I4I4I2I2I2I2I2I4I4',0x02014b50,20,20,0,0,0,0x21,crc,size,size,#name,0,0,0,0,0,offset)..name
            offset=offset+#entry+size
        end
        local listing=table.concat(directory)
        return table.concat(body)..listing..string.pack('<I4I2I2I2I2I4I4I2',0x06054b50,0,0,#files,#files,#listing,offset,0)
    end
    local function add(files,name,path)
        local bytes=R.native.file_read(path)
        if bytes then files[#files+1]={name=name,bytes=bytes} end
    end
    local function collect(mods)
        local files={}
        add(files,'UE4SS.log',mods..'../UE4SS.log')
        add(files,'UE4SS-shutdown.log',mods..'../UE4SS-shutdown.log')
        for _,id in ipairs(R.native.file_list(R.saved_root)) do
            add(files,'settings/'..id..'.json',R.saved_root..id..'/settings.json')
        end
        -- (the three newest by the time each crash report tells itself: their folders' names are random)
        local crashes,dated=R.saved_root..'../Crashes/',{}
        for _,name in ipairs(R.native.file_list(crashes)) do
            local bytes=R.native.file_read(crashes..name..'/CrashContext.runtime-xml')
            local time=bytes and tonumber(bytes:match('<TimeOfCrash>(%d+)</TimeOfCrash>'))
            if time then dated[#dated+1]={name=name,time=time,bytes=bytes} end
        end
        table.sort(dated,function(a,b) return a.time>b.time end)
        for i=1,math.min(3,#dated) do files[#files+1]={name='crashes/'..dated[i].name..'.xml',bytes=dated[i].bytes} end
        if dated[1] then add(files,'crashes/latest.dmp',crashes..dated[1].name..'/UEMinidump.dmp') end
        return files
    end
    local folder=(R.saved_root or ''):gsub('WitchItRuntime/$','Reports/')
    local function save(mods,now)
        local path=folder..'WitchItPlus-report-'..os.date('%Y%m%d-%H%M%S')..'.zip'
        local files=collect(mods)
        if now then files[#files+1]={name='now.txt',bytes=now} end
        local ok,why=R.native.file_write(path,zip(files))
        assert(ok,why)
        return path
    end

    -- (the one way a game value is written in the log and the report - review 11-22: three copies of it)
    local function describe(v)
        if type(v)~='userdata' then return tostring(v) end
        for _,how in ipairs({'ToString','GetFullName','GetArrayNum'}) do
            local ok,out=pcall(function() return v[how](v) end)
            if ok and out~=nil then return how=='GetArrayNum' and ('array of '..tostring(out)) or tostring(out) end
        end
        return tostring(v)
    end

    -- (with the state of this moment: every mod's states, the session, what this server or its host said of itself and
    -- the match options - user 11-21: a rare problem cannot be logged ahead, it is looked at when it happens)
    local function now(s,states)
        local lines={('Saved %s'):format(os.date('%Y-%m-%d %H:%M:%S')),''}
        lines[#lines+1]=('Session: role %s, mode %s, level %s, vanilla %s, official %s, creative %s, playtest %s'):format(
            tostring(s.role),tostring(s.mode),tostring(C.level(s.world)),tostring(s.is_vanilla_session),tostring(s.is_official),tostring(s.is_creative),tostring(s.is_playtest))
        if C.mods then
            lines[#lines+1]='This server says (hosting): '..(C.mods.identity and R.json.encode(C.mods.identity) or 'nothing - not hosting')
            lines[#lines+1]='The host said (joined): '..tostring(C.mods.host_mode() or 'no host')
        end
        local options=s.gi and C.options(s)
        if options then
            local o={}
            for _,name in ipairs({'IsPublic','UsePassword','MaxPlayers','HideTime','SeekTime','RequiredPlayersPerTeam','WitchLives','TeamSwitchingOption','IsTournamentMode','IsLiveGameRuleEditingAllowed','CustomMapSelected'}) do
                o[#o+1]=name..'='..tostring(options[name])
            end
            lines[#lines+1]='Match options: '..table.concat(o,', ')
        end
        -- The game's own objects as they are now - every field of each (user 11-21: the first report held only what
        -- the mods knew; the fault was in the game's online session, which it did not show). Objects: the game
        -- instance and its match manager, the game state and mode, this player's controller and state, and every
        -- online session object, the game's session and the online subsystems.
        local function dump(label,object)
            if not R.valid(object) then lines[#lines+1]=label..': none';return end
            lines[#lines+1]=''
            lines[#lines+1]=label..': '..object:GetFullName()
            local class=object:GetClass()
            while R.valid(class) do
                class:ForEachProperty(function(p)
                    local name=p:GetFName():ToString()
                    local ok,v=pcall(function() return describe(object[name]) end)
                    lines[#lines+1]=('  %s = %s'):format(name,(ok and v or 'unreadable'):sub(1,300))
                end)
                local ok,super=pcall(function() return class:GetSuperStruct() end)
                class=ok and super or nil
                if R.valid(class) and class:GetFName():ToString()=='Object' then break end
            end
        end
        local gi=R.valid(s.gi)
        dump('Game instance',gi)
        -- (the game instance's own helpers for sessions, servers and Steam joins: each with all its fields)
        if gi then
            for _,field in ipairs({'SessionManager','SteamBeaconManager','SessionSearch','NewMasterServerManager','ServerStatManager','ServerQuestInterface','TournamentManager'}) do
                local ok,o=pcall(function() return gi[field] end)
                if ok then dump('Game instance '..field,o) end
            end
        end
        dump('Match manager',gi and gi.ObjectiveMatchManager)
        dump('Game state',s.gs)
        dump('Game mode',s.gm)
        dump('Player controller',s.pc)
        dump('Player state',R.valid(s.pc) and s.pc.PlayerState)
        -- (and every live object of the game whose class is about sessions, online play, Steam or EOS - found by
        -- name over all objects, so nothing has to be guessed ahead)
        local found={}
        ForEachUObject(function(o)
            local ok,name=pcall(function() return o:GetClass():GetFName():ToString() end)
            if ok and name and (name:find('Session') or name:find('Online') or name:find('Steam') or name:find('EOS') or name:find('Presence') or name:find('Lobby'))
                and not o:GetFName():ToString():find('^Default__') and not name:find('Function') and not name:find('Property') and not name:find('Class$') then
                found[#found+1]=o
            end
        end)
        lines[#lines+1]=''
        lines[#lines+1]=('Online objects: %d'):format(#found)
        for i,o in ipairs(found) do if i<=60 then dump('Online '..i,o) end end
        -- (the game's own answers about its session and its sign-in: these live behind functions, not fields - the
        -- online session subsystem and the identity subsystem, asked as the game asks them)
        local function deep(v,depth)
            if type(v)=='table' and depth<=3 then
                local parts={}
                for k,inner in pairs(v) do parts[#parts+1]=tostring(k)..'='..deep(inner,depth+1) end
                table.sort(parts)
                return '{'..table.concat(parts,', ')..'}'
            end
            local plain=describe(v)
            if type(v)~='userdata' or depth>3 then return plain end
            -- (an object the game hands back: every field of it)
            local okC,class=pcall(function() return v:GetClass() end)
            if okC and R.valid(class) and R.valid(v) then
                local parts={}
                while R.valid(class) and class:GetFName():ToString()~='Object' do
                    class:ForEachProperty(function(p)
                        local name=p:GetFName():ToString()
                        local ok,inner=pcall(function() return deep(v[name],depth+1) end)
                        parts[#parts+1]=name..'='..(ok and inner or 'unreadable')
                    end)
                    local okS,super=pcall(function() return class:GetSuperStruct() end)
                    class=okS and super or nil
                end
                return '{'..table.concat(parts,', ')..'}'
            end
            local okS,struct=pcall(function() return v:GetStruct() end)
            if not (okS and R.valid(struct)) then return plain end
            local parts={}
            struct:ForEachProperty(function(p)
                local name=p:GetFName():ToString()
                local ok,inner=pcall(function() return deep(v[name],depth+1) end)
                parts[#parts+1]=name..'='..(ok and inner or 'unreadable')
            end)
            return '{'..table.concat(parts,', ')..'}'
        end
        local function ask(label,object,fn,...)
            if not R.valid(object) then return end
            local args=table.pack(...)
            local ok,result=pcall(function() return object[fn](object,table.unpack(args,1,args.n)) end)
            lines[#lines+1]=('%s %s: %s'):format(label,fn,ok and deep(result,0):sub(1,4000) or ('failed - '..tostring(result)))
        end
        lines[#lines+1]=''
        local okSub,sessionSubsystem=pcall(FindFirstOf,'OnlineSessionSubsystem')
        sessionSubsystem=okSub and sessionSubsystem or nil
        -- (the game names its session itself: the game instance's CurrentOnlineSessionName - live 11-21 'GameSession'
        -- answered 'no session' while one ran)
        local inUse=R.valid(s.gi) and s.gi.CurrentOnlineSessionName:ToString() or ''
        lines[#lines+1]='Session name in use: '..inUse
        for _,name in ipairs({inUse,'GameSession','PartySession'}) do
            ask('Session '..name,sessionSubsystem,'GetSessionState',FName(name))
            ask('Session '..name,sessionSubsystem,'GetNamedSession',FName(name))
            ask('Session '..name,sessionSubsystem,'GetSessionSettings',FName(name))
        end
        ask('Sessions',sessionSubsystem,'GetNumSessions')
        local okId,identity=pcall(FindFirstOf,'OnlineIdentitySubsystem')
        identity=okId and identity or nil
        ask('Sign-in',identity,'GetLoginStatus',0)
        ask('Sign-in',identity,'GetUniquePlayerId',0)
        -- (each server the server list found, with everything it says of itself)
        local okList,lists=pcall(FindAllOf,'WB_ServerListBase_C')
        for _,list in ipairs(okList and lists or {}) do
            local okS,servers=pcall(function() return R.values(list.FoundServers) end)
            for i,data in ipairs(okS and servers or {}) do
                local told={}
                pcall(function() data.ExtraSettings:ForEach(function(k,v)
                    local d=v:get().Data
                    told[#told+1]=k:get():ToString()..'='..(d.Type==6 and R.text(d.AsString) or tostring(d.AsInt)..'/'..tostring(d.AsBool))
                end) end)
                table.sort(told)
                local okN,name=pcall(function() return R.text(data:GetServerName()) end)
                lines[#lines+1]=('Listed server %d: %s - %s'):format(i,okN and name or '?',table.concat(told,', '))
            end
        end
        -- Probes: Lua files in Saved/WitchItRuntime/probes run now, in this game as it is, and what they return goes
        -- in the report (user 11-21: a rare state cannot be logged ahead - a probe is written while it lasts, and
        -- this button runs it, no restart). A probe is function(R, C) -> text.
        for _,name in ipairs(R.native.file_list(R.saved_root..'probes') or {}) do
            if name:match('%.lua$') then
                local ok,result=pcall(function() return dofile(R.saved_root..'probes/'..name)(R,C) end)
                lines[#lines+1]=''
                lines[#lines+1]='Probe '..name..(ok and ':' or ' failed:')
                lines[#lines+1]=tostring(result)
            end
        end
        lines[#lines+1]=''
        lines[#lines+1]='States of every mod now:'
        local keys={}
        for key in pairs(states) do keys[#keys+1]=key end
        table.sort(keys)
        for _,key in ipairs(keys) do lines[#lines+1]=key:gsub('%z',' / ')..': '..tostring(states[key]) end
        return table.concat(lines,'\n')
    end
    return {zip=zip,crc32=crc32,save=save,describe=describe,now=now}
end
