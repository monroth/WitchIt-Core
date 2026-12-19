-- The single answer to "which mode is this session in". Every package scope reads it.
-- modes: Core's modes of mods (C.modes), each saying whether this session is its own (spec.plays(s));
-- hostMode is the mode the host said when this guest joined (its advert): one for the whole session.
-- The mode is the game's, whatever the server: a vanilla server is not a mode (user 19.12: Creative Tools is
-- each player's own and works on a vanilla server too). What a vanilla server turns off is the mods its guests
-- would need - each of them sees 'vanilla' in its own view of the session (C.session_of) - and so the modes of
-- mods, which are such mods: none of them plays a vanilla session.
return function(s,modes,hostMode)
    if s.is_creative then return 'creative' end
    if s.role=='offline' then return 'none' end
    if s.role=='client' then return hostMode or 'vanilla' end
    if not s.is_vanilla_session then
        for _,id in ipairs(modes and modes.ids() or {}) do
            if modes.spec(id).plays(s) then return id end
        end
    end
    return s.mode_id or 'none'
end
