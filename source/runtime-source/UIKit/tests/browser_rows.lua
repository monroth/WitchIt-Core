-- A mid-match row must be selectable for details without calling native Join.
local game=dofile('review-tests/reflection/game.lua')
local DATA='/Game/UserInterface/Play/B_ServerRowData.B_ServerRowData_C'
local ROW='/Game/UserInterface/Play/WB_ServerRow.WB_ServerRow_C'
local LIST='/Game/UserInterface/Play/WB_ServerList.WB_ServerList_C'
-- What a widget stands for: the server list's panels, buttons and tab buttons.
local WIDGETS={'/Script/UMG.UserWidget','/Script/UMG.PanelWidget','/Script/UMG.ListView','/Script/UMG.Button',
    '/Game/UserInterface/UIElements/WB_TabButton.WB_TabButton_C'}
local function with(class) local list={table.unpack(WIDGETS)};list[#list+1]=class;return list end
local posts,pres={},{ }
local R={log=function() end,post=function(p,fn)posts[p]=fn end,pre=function(p,fn)pres[p]=fn end,valid=function(x) return x and not x.dead and x or nil end}
dofile('candidate/runtime-source/Core/tests/lib/mods.lua')(R)
R.json=dofile('candidate/runtime-source/WitchItRuntime/Scripts/json.lua')
local serial=0
local function object()
 serial=serial+1
 local o={id=serial}
 function o:GetAddress()return self.id end
 function o:SetIsEnabled(value)self.enabled=value end
 function o:SetVisibility(value)self.visibility=value end
 function o:SetActiveState(value)self.active=value end
 return o
end
-- (a server's data object has no widget methods; the others are widgets)
local function data_object()
 local o=object();o.SetIsEnabled,o.SetVisibility,o.SetActiveState=nil,nil,nil
 return o
end
local function widget() return game.stub(WIDGETS,object()) end
FName=function(v)return v end
local data=data_object()
local host={protocol=3,packages={core='5.0.0'},required={},vanilla=false}
data.ExtraSettings={ForEach=function() end,Contains=function(_,key)return key=='WitchItModpack'end,
 Find=function()return {get=function()return {Data={AsString=R.json.encode(host)}}end}end}
function data:GetServerName()return 'Server'end
game.stub(DATA,data)
local screen=widget();screen.FoundServers={data};screen.ServerListView=widget()
game.stub(with(LIST),screen)
local info
local state={screen=screen,modded=true,panel=widget(),tab=widget(),body=game.stub(WIDGETS,{Slot=game.stub('/Script/UMG.CanvasPanelSlot',{SetOffsets=function(self,value)self.offsets=value end})}),
 wide={},join=widget(),info=function(rows)local t={};for _,r in ipairs(rows) do t[#t+1]=(r.red and '!' or '')..r.text end;info=table.concat(t,'\n') end}
local I={play='/Game/UserInterface/Play/',screens={[screen.id]={browser=state}},resets={},destructors={},
 id=function(v)return v.id end,values=function(v)return v end,string=function(v)return v end,object=function(path)return path end}
local kept={}
local C={state=function() end,mods=dofile('candidate/runtime-source/Core/modpack.lua')(R.json,R.manifests),memory={keep=function(k,v) kept[k]=v end,kept=function(k) return kept[k] end}}
C.mods.status=function() return {packages={{id='Core',enabled=true,version='5.0.0'}}} end
dofile('candidate/runtime-source/UIKit/browser.lua')(R,C,{},I)
local listpath=I.play..'WB_ServerList.WB_ServerList_C:'
local function filtered(item,native)
 local value=native
 posts[listpath..'ServerPassesCurrentFilter'](screen,item,{get=function()return value end,set=function(_,v)value=v end})
 return value
end
assert(filtered(data,true),'Modded keeps advertised native rows')
local vanilla=data_object();vanilla.ExtraSettings={ForEach=function() end,Contains=function()return false end};game.stub(DATA,vanilla)
assert(not filtered(vanilla,true),'Modded excludes vanilla rows at the native filter boundary')
assert(not filtered(data,false),'Modded preserves native filter refusals')
-- (user) Console-only servers come back in Core's searches (to find modded servers, which say
-- they are): unmodded ones never show, modded ones do.
local ps5=data_object();ps5.ExtraSettings={ForEach=function() end,Contains=function(_,k) return k=='PS5Exclusive' end,Find=function() return {get=function() return {Data={AsBool=true}} end} end};game.stub(DATA,ps5)
assert(not filtered(ps5,true),'a real PS5-only server is left out')
local cross=data_object();cross.ExtraSettings={ForEach=function() end,Contains=function(_,k) return k=='PS5Exclusive' end,Find=function() return {get=function() return {Data={AsBool=false}} end} end};game.stub(DATA,cross)
state.modded=false
assert(filtered(cross,true),'an ordinary server stays in the game tabs')
state.modded=true
state.selected=data
posts[listpath..'RemoveAllServers'](screen)
assert(state.selected==nil and not state.join.enabled,'native refresh clears selection without repopulating stale results')
-- A native refresh can retire FoundServers immediately after clearing its rows.
-- The view must never own ClearListItems/AddItem during that native lifetime.
local gone=widget();gone.ServerRowDataObject=data;gone.SelectServer=widget()
function gone:Get_SelectServer_bIsEnabled_0()return false end
game.stub(with(ROW),gone)
posts[I.play..'WB_ServerRow.WB_ServerRow_C:SetWidgetValues'](gone)
gone.dead=true;gone.ServerRowDataObject=nil
setmetatable(gone,{__index=function() error('Native object expired') end})
screen.FoundServers={vanilla,data}
posts[listpath..'AddServersSorted'](screen)
local path=I.play..'WB_ServerRow.WB_ServerRow_C:'
local row=widget();row.ServerRowDataObject=data;row.SelectServer=widget()
function row:Get_SelectServer_bIsEnabled_0()return false end
game.stub(with(ROW),row)
posts[path..'SetWidgetValues'](row)
assert(row.SelectServer.enabled,'mid-match rows activate the details selector')
assert(pres[path..'ClickedServer'](row)==true and state.compatible and not info:find(': host ',1,true) and state.join.enabled,
 'row activation selects compatibility details and consumes the native join route')
posts[I.play..'WB_ServerList.WB_ServerList_C:ChangeFilter'](screen)
assert(not row.SelectServer.enabled and not state.modded,'native tab exit restores the original disabled decision')
assert(kept.servers and kept.servers.modded==false,'the servers looked for are remembered')
state.modded=true;posts[path..'SetWidgetValues'](row)
posts[path..'BP_OnEntryReleased'](row)
assert(not row.SelectServer.enabled,'pooled row release restores the native decision')
-- (user 04.12) A pooled row's name goes back to its own colour when released: the next server shown in it, a
-- plain one, took the modded green as the name's own and stayed green.
local PLAIN={SpecifiedColor={R=1,G=1,B=1,A=1}}
local name={id=-1,ColorAndOpacity=PLAIN,shown='Server'}
function name:IsA(class)return class=='/Script/UMG.TextBlock'end
function name:GetText()return self.shown end
function name:SetColorAndOpacity(c)self.ColorAndOpacity=c end
local pooled=widget();pooled.ServerRowDataObject=data;pooled.SelectServer=widget();pooled.WidgetTree={RootWidget=name}
function pooled:Get_SelectServer_bIsEnabled_0()return false end
game.stub(with(ROW),pooled)
posts[path..'SetWidgetValues'](pooled)
assert(name.ColorAndOpacity~=PLAIN and name.ColorAndOpacity.SpecifiedColor.G==1 and name.ColorAndOpacity.SpecifiedColor.R<1,'a modded server whose mods are here: green')
posts[path..'BP_OnEntryReleased'](pooled)
assert(name.ColorAndOpacity==PLAIN,'a released row: the name in its own colour')
function vanilla:GetServerName()return 'Plain'end
name.shown='Plain';pooled.ServerRowDataObject=vanilla
posts[path..'SetWidgetValues'](pooled)
assert(name.ColorAndOpacity==PLAIN,'a plain server in a reused row: not green')
row.SelectServer:SetIsEnabled(true)
for _,reset in ipairs(I.resets)do reset()end
posts[I.play..'WB_ServerList.WB_ServerList_C:ChangeFilter'](screen)
assert(row.SelectServer.enabled,'world reset forgets rows without touching expired objects')
print('PASS mid-match native browser row details, compatibility, tab exit, pooled release (its name colour too) and world reset')
