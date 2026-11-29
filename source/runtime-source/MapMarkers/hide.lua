-- Parts of blocks hidden on this machine only (how it shows them: nothing is changed, saved or sent): the one helper
-- of the markers' 'objects' view and of any mod's view of the map (Imposturous' map preview) - review 23.11: two
-- copies of it. A hidden part is unseen and met by nothing; each one who hid it (why) gives it back, and it shows as
-- it was once the last of them has. A part that was hidden by itself is not ours to show.
--   M.hide(actor, why, parts)   hides the parts of the block (again for parts added since: a part hidden is skipped)
--   M.show(actor, why, part)    gives back what why hid of the block (only that part when given)
--   M.hidden(part)              is it hidden here now?
return function(R,M)
    local PRIMITIVE='/Script/Engine.PrimitiveComponent'
    local rows,blocks={},{}   -- part address -> {part, collision, by = {why = true}}; block address -> {part address = true}
    function M.hide(actor,why,parts)
        local block=actor:GetAddress()
        for _,part in ipairs(parts) do
            local key=part:GetAddress();local row=rows[key]
            if row then row.by[why]=true
            elseif part.bVisible then
                row={part=part,collision=part:IsA(M.asset(PRIMITIVE)) and part:GetCollisionEnabled() or nil,by={[why]=true}}
                rows[key]=row;blocks[block]=blocks[block] or {};blocks[block][key]=true
                part:SetVisibility(false,false);if row.collision then part:SetCollisionEnabled(0) end
            end
        end
    end
    function M.show(actor,why,only)
        local mine=blocks[actor:GetAddress()] or {}
        for key in pairs(mine) do
            local row=rows[key]
            if row.by[why] and (not only or key==only:GetAddress()) then
                row.by[why]=nil
                if not next(row.by) then
                    rows[key],mine[key]=nil,nil
                    row.part:SetVisibility(true,false);if row.collision then row.part:SetCollisionEnabled(row.collision) end
                end
            end
        end
    end
    function M.hidden(part) return rows[part:GetAddress()]~=nil end
    -- (a block that ends takes its parts along; a new level has none of the old)
    R.on('actor_end',function(actor)
        for key in pairs(blocks[actor:GetAddress()] or {}) do rows[key]=nil end
        blocks[actor:GetAddress()]=nil
    end)
    R.on('world_end',function() rows,blocks={},{} end)
end
