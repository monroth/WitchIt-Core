-- WorldKit: what the editors of a Creative level share: the creative player and its selection,
-- the level's changes and one loop for their work each frame, where objects are and the sizes the game allows (objects.lua), changing the level with the
-- game's own functions and ONE undo for every editor (actions.lua), the mouse in the level and the
-- clicks in the level an editor claims and the hint line (mouse.lua, on UIKit's layer of the mods), marks drawn in the
-- level - the one drawing of dots and lines at points (marks.lua), painting in the level - colours of meshes and decals,
-- flat colours (paint.lua) - objects' hitboxes (shapes.lua) and the math (math.lua).
local dir=debug.getinfo(1,'S').source:match('^@(.+[\\/])')
return function(R,C)
    local M=dofile(dir..'math.lua')
    local K={M=M}
    dofile(dir..'objects.lua')(R,C,K,M)
    dofile(dir..'mouse.lua')(R,C,K)   -- (first: whose a press is, which the undo's record of the game's drags follows)
    dofile(dir..'actions.lua')(R,C,K,M)
    dofile(dir..'marks.lua')(R,C,K)
    dofile(dir..'gizmo.lua')(R,C,K)
    dofile(dir..'paint.lua')(R,C,K)
    dofile(dir..'shapes.lua')(R,C,K,M)
    -- The colour window (UIKit's) is about the selection: another selection closes it, and a press on it is no click in
    -- the level (live 11-20: it deselected the object whose colour it was).
    K.on_selection(R.packages.UIKit.close_colour)
    K.blockWorld(R.packages.UIKit.over_colour)
    return K
end
