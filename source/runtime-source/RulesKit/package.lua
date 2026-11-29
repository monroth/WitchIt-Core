-- RulesKit: the mods' rules from their declaration to the screen (CORE-DESIGN.md). A mod declares its
-- rules; the values (the host's edits, those in force, a guest's copy and own rules) are the rulebook's,
-- saved with the game's rules files (files.lua) and kept per game mode in Core's memory; they show on the
-- game's rules pages and the Custom Match screen (screens.lua) and on the mods' tabs of Game Rules
-- (tabs.lua), which RulesKit owns. Mods reach it as R.packages.RulesKit.
local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
return function(R,C,U)
    local K={}
    dofile(dir..'rulebook.lua')(R,C,K)
    dofile(dir..'files.lua')(R,C,K)
    dofile(dir..'tabs.lua')(R,C,U,U.parts,K)
    dofile(dir..'screens.lua')(R,C,U,U.parts,K)
    dofile(dir..'match_mods.lua')(R,C,U,U.parts,K)
    return K
end
