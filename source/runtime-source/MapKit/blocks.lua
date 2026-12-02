-- What a map file holds, each time the game's reader reads it (any reading: a map list's, MapKit's own):
--   K.on_blocks(fn)   fn(file, blocks, props): blocks {name (its asset, no _C), records} of its static blocks and
--                     its prefabs' ones; props, the asset names of its props. (One reading for every mod - Fill a
--                     Pot+ and Map Markers each read the bytes of every block.)
return function(R,K,codec)
    local blockers={}
    function K.on_blocks(fn) blockers[#blockers+1]=fn end
    local function scanned(_,success,path,props,workshop,statics,lights,switches,prefabs)
        if not success or #blockers==0 then return end
        local blocks,names={},{}
        local function scan(rows)
            rows:ForEach(function(_,value)
                local row=value:get()
                local mat=row.MaterialIndices
                local n=mat.GetArrayNum and mat:GetArrayNum() or nil
                local records
                -- (any WIP1 record tail is at least 8 bytes; skip the per-byte bridge loop on plain blocks)
                if n==nil or n>=8 then
                    local bytes={}
                    mat:ForEach(function(_,byte) bytes[#bytes+1]=string.char(byte:get()) end)
                    local _,r=codec.split(table.concat(bytes))
                    records=r
                end
                blocks[#blocks+1]={name=(R.text(row.PrimaryAssetId.PrimaryAssetName):gsub('_C$','')),records=records or {}}
            end)
        end
        scan(statics:get())
        prefabs:get():ForEach(function(_,value) scan(value:get().Structures) end)
        props:get():ForEach(function(_,value) names[#names+1]=R.text(value:get().PrimaryAssetId.PrimaryAssetName) end)
        local file=R.text(path)
        for _,fn in ipairs(blockers) do fn(file,blocks,names) end
    end
    for _,name in ipairs({'LoadPropLayoutFromFile','LoadPropLayoutFromFileCompressed'}) do
        R.post('/Script/PropWitchHuntModule.ProjectVersionBlueprint:'..name,scanned)
    end
end
