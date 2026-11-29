-- The mods of this game and of its session (C.mods): what is installed (mods_installed.lua), what a hosted session
-- advertises in the server lists (mods_advert.lua), the join handshake and the host's view (mods_join.lua), the
-- online session's steps in the log (mods_diagnostics.lua) and the updater's work for a host's mods (mods_updater.lua).
local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
return function(R,C,T,changed)
    local M={}
    -- A host whose Core this one cannot read (its mods cannot be told, so not downloaded).
    M.INCOMPATIBLE="The host's Witch It+ Core is incompatible with yours, so its mods cannot be downloaded."
    local P=dofile(dir..'modpack.lua')(R.json,R.manifests)
    M.wires,M.wire_name,M.parse_advert,M.console_only=P.wires,P.wire_name,P.parse_advert,P.console_only
    -- The Vanilla server boxes (Custom Match, Creative): their defaults and their one writer (audit
    -- 11-20: UIKit's boxes and Core's memory wrote the settings themselves, the defaults repeated).
    M.VANILLA={match={key='VanillaServer',default=true},creative={key='CreativeVanillaServer',default=false}}
    local config=R.settings('Core',{VanillaServer=M.VANILLA.match.default,CreativeVanillaServer=M.VANILLA.creative.default,RememberSettings=true,RulesPerMode=true})
    function M.set_vanilla(which,value) config[M.VANILLA[which].key]=value;R.save_settings('Core') end
    M.config=config
    -- The parts share one state (S): what is installed and this game's packages, the session's identity when hosting
    -- or its host's (remote) when joined, whether it hosts, an official server, and the helpers.
    local S={R=R,C=C,T=T,M=M,P=P,dir=dir,config=config,changed=changed,gp=StaticFindObject('/Script/Engine.Default__GameplayStatics')}
    for _,part in ipairs({'installed','advert','join','diagnostics','updater'}) do dofile(dir..'mods_'..part..'.lua')(S) end
    return M
end
