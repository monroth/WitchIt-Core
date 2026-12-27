-- Placing a marker from the palette, by the host and by a guest (Anium 26.12: "clients place greenscreens instead of
-- tasks in creative"): the block about to be placed is each player's own; as it is placed the host gets its class and
-- its prefab colour, and makes the marker of the kind the colour names.
FText=function(s) return s end
local GREEN='GREEN'
local function machine(owns)
    local posts={}
    local hooks={post=function(path,fn) posts[path:match(':(.+)$')]=fn end}
    local none={post=function() end}
    local kind={name='task',code=6,title='Task',carriers={GREEN},defaults=function(info) info.type=info.type or 1;return info end}
    local marked={}
    local M={values=function(t) return t end,path=function(_,name,method) return name..':'..method end,CR='',
        onEditor=hooks,onEditorHost=owns and hooks or none,
        kindByCode=function(code) return code==6 and kind or nil end,placeable=function() return true end,
        asset=function(p) return p end,icon=function() end,carries=function(_,a) return a.class==GREEN end,
        marker=function(a) local info=marked[a];return info,info and kind end,
        stamp=function(a,info) marked[a]=info end,unstamp=function(a) marked[a]=nil end,look=function() end,unlook=function() end,changed=function() end}
    dofile('candidate/runtime-source/MapMarkers/palette.lua')({on=function() end,valid=function(v) return v end,log=function() end},{state=function() end},M)
    return {posts=posts,marked=marked}
end
local function param(v) return {get=function() return v end,set=function(self,n) v=n end} end
local function object(name) return {GetFullName=function() return name end} end
local function place(player,host,data)
    -- the palette shows the kind: its button's data
    local w={SelectedPropCategory=6,SearchBar={TextField={GetText=function() return {ToString=function() return '' end} end}},
        IsPropOrStructureInCategory=function(_,_,out) out.IsInCategory=true end,CurrentCategoryPropsCount=0,
        TileViewManager={GetPropButtonData=function(_,_,_,_,_,_,_,out) out.Data=data end}}
    player.posts.GetStructureTileViewDatas(w,param({}),param({}))
    local preview={class=GREEN}
    player.posts.Clicked({ItemData=data,GetOwningPlayer=function() return {ActorsToPlace={preview}} end})
    local colour=param({X=0,Y=0,Z=0})
    player.posts.GetPrefabInfo(nil,preview,nil,nil,nil,nil,nil,colour)
    local placed={class=GREEN}
    host.posts.PlaceActor(nil,GREEN,nil,nil,nil,nil,nil,nil,colour:get(),{},param(placed))
    return host.marked[placed]
end
local host,guest=machine(true),machine(false)
assert(place(host,host,object('a')).type==1,'the host places a task')
assert(place(guest,host,object('b')),'a guest places a task too')
-- an ordinary block after a marker: the mark taken off again
local preview={class=GREEN};guest.marked[preview]={type=1}
guest.posts.Clicked({ItemData=object('plain'),GetOwningPlayer=function() return {ActorsToPlace={preview}} end})
assert(guest.marked[preview]==nil,'an ordinary block is not marked')
print('PASS MapMarkers placing: the host and a guest place the same marker')
