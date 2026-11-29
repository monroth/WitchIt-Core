-- The online session's life in the log, on every machine (TODO 220: a quick re-host after leaving made a match with
-- no online session - its faults come rarely and cannot be made again).
return function(S)
    local R,C=S.R,S.C
    local SESSION='/Script/OnlineSubsystemBlueprints.'
    -- (the online session as a server is made: still the last one's or none - to check that a quick re-host after
    -- leaving made a match with no session, user 11-21; the cure waits for this to be proven)
    R.pre('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:HostGame',function()
        local subsystem=R.valid(FindFirstOf('OnlineSessionSubsystem'))
        if not subsystem then return end
        R.log('Core','Hosting: the online session before it is %s (0 none, 7 being removed), sessions %s',
            tostring(subsystem:GetSessionState(FName('GameSession'))),tostring(subsystem:GetNumSessions()))
    end)
    -- (every start, end and removal of an online session, with the map and the role, in the log - user 11-21: a
    -- host was found with no online session while its match went on, and when it went was unknown. The engine's own
    -- calls: their names do not change with the game. The game's ~35 Blueprint steps by their generated names, which
    -- a game update renames without a word, are gone - review 11-22)
    for _,step in ipairs({'StartSession','EndSession','DestroySession'}) do   -- (creating one is logged as 'Hosting a session')
        R.pre(SESSION..'OnlineSessionSubsystem'..step..':'..step,function(_,_,a,b)
            local s=C.session()
            local name=type(a)=='userdata' and C.report.describe(a) or type(b)=='userdata' and C.report.describe(b) or '?'
            R.log('Core','Online session %s (%s) - role %s, level %s',step,tostring(name),tostring(s.role),tostring(C.level(s.world)))
        end)
    end
    -- (how a player came to a host or failed to - TODO 221, user 11-21: some saw the host playing and could join
    -- through Steam, others not; the game's own named steps, not generated ones, with what they were given)
    for _,step in ipairs({'JoinSessionFromInvite','JoinFromServerList','DirectConnect','HandleTravelError','DestroySessionCaller'}) do
        R.pre('/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C:'..step,function(_,...)
            local s,given=C.session(),{}
            for i=1,select('#',...) do
                local a=select(i,...)
                given[#given+1]=type(a)=='userdata' and tostring(C.report.describe(a)) or tostring(a)
            end
            R.log('Core','Joining: %s (%s) - role %s, level %s',step,table.concat(given,', '),tostring(s.role),tostring(C.level(s.world)))
        end)
    end
end
