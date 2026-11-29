-- The single answer to "which mode is this session in". Every package scope reads it.
-- modes: Core's modes of mods (C.modes), each saying whether this session is its own (spec.plays(s));
-- hostMode is the mode the host said when this guest joined (its advert): one for the whole session.
return function(s,modes,hostMode)
    if s.role~='offline' and s.is_vanilla_session then return 'vanilla' end
    if s.is_creative then return s.is_vanilla_session and 'vanilla' or 'creative' end
    if s.role=='offline' then return 'none' end
    if s.role=='client' then return hostMode or 'vanilla' end
    for _,id in ipairs(modes and modes.ids() or {}) do
        if modes.spec(id).plays(s) then return id end
    end
    return s.mode_id or 'none'
end
