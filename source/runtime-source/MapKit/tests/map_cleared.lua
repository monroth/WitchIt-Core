-- Clear Map (the game mode's NewLayout) empties the map with no load and no new level (TODO 324, live VM2 23.11: the
-- Explorer's line, K.loaded and the groups data - curves, map name - stayed the last map's). The runtime tells it as
-- layout_cleared; MapKit's records of the map go, and every on_load listener hears the empty map.
local game=dofile('review-tests/reflection/game.lua')
local codec=dofile('candidate/runtime-source/MapKit/mapdata.lua')
local json=dofile('candidate/runtime-source/WitchItRuntime/Scripts/json.lua')

-- The runtime: the game's NewLayout is what emits layout_cleared.
do
    local hooked={}
    local text=io.open('candidate/runtime-source/WitchItRuntime/Scripts/runtime.lua'):read('a')
    local path,body=text:match("R%.post%('([^']+:NewLayout)',function%(%)(.-)end%)")
    assert(path,'the runtime hooks the game\'s NewLayout')
    assert(body:find("emit%('layout_cleared'"),'NewLayout emits layout_cleared')
    local class,fn=path:match('^(.+):(%w+)$')
    hooked[fn]=function() end
    game.stub(class,hooked)   -- (the game has this function: classes.txt)
end

local R={json=json,native={},events={}}
R.on=function(e,fn) R.events[e]=R.events[e] or {};table.insert(R.events[e],fn) end
local function emit(e,...) for _,fn in ipairs(R.events[e] or {}) do fn(...) end end
R.post=function() end
R.find_all=function() return {} end
R.log=function() end
R.native.on_save=function(fn) R.save=fn end
R.native.map_record_set=function(bytes) R.written=bytes end
R.native.map_record_take=function() return R.reading end
dofile('candidate/runtime-source/Core/tests/lib/mods.lua')(R)
local C={net={on_event=function() end,event=function() end}}
C.modes=dofile('candidate/runtime-source/Core/modes.lua')(R,C)
local K={}
dofile('candidate/runtime-source/MapKit/records.lua')(R,C,K,codec)
-- A module holding the map's data (as Creative Tools' groups): it keeps what on_load gives it.
local groups
K.module('anium.groups',{optional=true,save=function() return groups and 1,groups end})
local heard={}
K.on_load(function(records,manifest,info)
    groups=records['anium.groups'] and records['anium.groups'].data
    heard[#heard+1]={records=records,manifest=manifest,info=info}
end)

-- A map with groups and data of a module not installed here is loaded.
R.reading=codec.list({manifest={version=1,data=json.encode({needs={['anium.imp']=1},modes={'anium.imp'}})},
    ['anium.imp']={version=1,data='imp data'},['anium.groups']={version=1,data='{"g":1}'}})
emit('layout_loaded',{layout_id='old.pl'})
assert(groups=='{"g":1}' and K.loaded['anium.imp'],'the loaded map\'s data')

-- Clear Map.
emit('layout_cleared',{world='world'})
assert(next(K.loaded)==nil,'no records of the last map are kept')
local last=heard[#heard]
assert(#heard==2 and next(last.records)==nil,'every on_load listener hears the empty map')
assert(last.info.cleared and last.info.layout_id==nil and last.info.world=='world','a cleared map: no layout')
assert(next(last.manifest.needs)==nil and #last.manifest.modes==0,'the empty map needs nothing')
assert(groups==nil,'the groups data is the empty map\'s')
-- Saving the cleared map writes none of the last map's data.
R.save({phase='entry'})
assert(R.written=='','the cleared map saves no map record (it wrote '..#R.written..' bytes)')
print('PASS Clear Map: MapKit\'s records go and every on_load listener hears the empty map')
