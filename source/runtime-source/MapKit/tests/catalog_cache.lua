-- A map is read with the game's reader once while its file stays the same, across sessions;
-- what modules keep about it lives in the same entry; entries of deleted maps are dropped.
local json=dofile('candidate/runtime-source/WitchItRuntime/Scripts/json.lua')
local game=dofile('review-tests/reflection/game.lua')
local MAP_LIST='/Game/UserInterface/Maps/WB_MapList.WB_MapList_C'
local TILES='/Game/UserInterface/UIElements/MenuTileView/B_MenuTileViewManager.B_MenuTileViewManager_C'
local BUTTON_DATA='/Game/UserInterface/Maps/B_MapButtonData.B_MapButtonData_C'
local CUSTOM_MATCH='/Game/UserInterface/Play/WB_Custommatch.WB_Custommatch_C'
local MAP_MANAGER='/Game/Blueprints/Match/B_MapManager.B_MapManager_C'
local GAME_INSTANCE='/Game/Blueprints/Core/B_GameInstance.B_GameInstance_C'
local VERSION_LIBRARY='/Script/PropWitchHuntModule.ProjectVersionBlueprint'
local VERSION_LIBRARY_CDO='/Script/PropWitchHuntModule.Default__ProjectVersionBlueprint'
local CLASS='/Script/CoreUObject.Class'
local function modeClass(name) return game.stub(CLASS,{GetFName=function() return {ToString=function() return name end} end}) end
local file,other=os.tmpname(),os.tmpname()
local function put(path,bytes) local f=assert(io.open(path,'wb'));f:write(bytes);f:close() end
put(file,'plain layout one');put(other,'another layout')
local disk,reads,listed={},0,{}
local names={}   -- file -> the layout's name (the game's saved maps)
local NAME,FILE='LayoutName_8_C5C516E347406BABDAF0F59A6150BC5A','FileName_6_F3CC8069497D007AD2E96A9AE00D2700'
local MAP_FILE,MAP_NAME='FileName_10_98BC71FF40A2DA9A28FA21B92157D6D9','InterfaceName_12_C1C05170469A93A0C7D243A1F45D7B13'
local cardHook,cards=nil,0
local screen={}   -- the Custom Match screen's hooks (path tail -> fn)
local K,list
local modes,specs,chosen={},{},nil   -- mode modules, their specs, the chosen one
local vanilla=false
local plain=file..'~plain-map';put(plain,'a map with markers')   -- needs a module (listed after file)
local function session()
    -- (a timer of the world ends with it, unrun, as the runtime's do; one that outlives the world runs)
    local frames,worldTimers={},{}
    local V=dofile('candidate/runtime-source/WitchItRuntime/Scripts/values.lua')
    local R={log=function() end,values=V.values,text=V.text,json=json,valid=function(o) if o and not o.gone then return o end end,on=function() end,pre=function(path,fn) if path:find('WB_Custommatch',1,true) then screen[path:match(':(.+)$')]=fn end end,next_frame=function(fn) worldTimers[#worldTimers+1]=fn end,
        after=function(_,fn,survive) local list=survive and frames or worldTimers;list[#list+1]=fn end,
        post=function(path,fn)
            if path:find('WB_Custommatch',1,true) then screen[path:match(':(.+)$')..' (after)']=fn end
            if path:find('GetIndividualItemDataAndFocus') then list=fn end
            if path:find('GetMapButtonData') then cardHook=fn end
        end,
        native={map_record_take=function(f) return f end}}
    local function records(f)
        if f==plain then return {manifest={data='{"needs":{"markers":1},"modes":[]}'}} end
        return {manifest={data='{"needs":{},"modes":["fap"]}'}}
    end
    local C={state=function() end,files={read_json=function(rel) return disk[rel] and json.decode(disk[rel]) end,
            write_json=function(rel,v) disk[rel]=json.encode(v) end},
        modes={ids=function() return modes end,spec=function(id) return specs[id] end,
            selected=function(id) return id==chosen end,chosen=function() return chosen end},
        mods={vanilla=function() return vanilla end}}
    dofile('candidate/runtime-source/Core/game.lua')(R,C)
    -- The game's reader: a module hears it and keeps its count.
    local reader=game.stub(VERSION_LIBRARY,{LoadPropLayoutFromFile=function(_,path) reads=reads+1;K.keep(path,'module',reads) end})
    local buttonClass=game.stub(CLASS,{GetCDO=function() return game.stub(BUTTON_DATA,{}) end})
    local instance=game.stub(GAME_INSTANCE,{MapManager=game.stub(MAP_MANAGER,{AutoSaveSuffix='',LayoutDataByFileName={ForEach=function(_,fn)
        for _,f in ipairs(listed) do fn({get=function() return f end},{get=function() return {[NAME]=names[f] or f,[FILE]=f} end}) end end}})})
    StaticFindObject=function(path)
        if path:find('GameplayStatics') then return game.stub('/Script/Engine.GameplayStatics',{GetGameInstance=function() return instance end}) end
        if path==BUTTON_DATA then return buttonClass end
        assert(path==VERSION_LIBRARY_CDO,path)
        return reader
    end
    -- (MapKit's records: K.read - the game's reader opens the file, then its record)
    K={LAYOUT={file=FILE,name=NAME},MAP={file=MAP_FILE,name=MAP_NAME},
        ids=function() return modes end,spec=function(id) return specs[id] end,has=function() return true end,
        read=function(f) reader:LoadPropLayoutFromFile(f);return records(f) end}
    dofile('candidate/runtime-source/MapKit/catalog.lua')(R,C,K)
    -- flush(true): the world ends first
    return function(worldEnds)
        if worldEnds then worldTimers={} end
        local due=frames;frames={}
        for _,fn in ipairs(due) do fn() end
        for _,fn in ipairs(worldTimers) do fn() end
    end
end
local flush=session()
assert(K.manifest(file).modes[1]=='fap' and reads==1)
assert(K.kept(file,'module')==1,'The module kept its count while the game read the file')
K.manifest(file);K.kept(file,'module');assert(reads==1,'Once per session')
assert(K.kept(other,'module')==2)
-- The map ends right after a read: the cache is still written, and later reads are written too (review 11-22:
-- a write planned on a timer of the world was dropped with it, and a flag kept every later one back).
flush(true)
assert(json.decode(disk['MapKit/maps.json'])[other],'Written although the world ended')
disk['MapKit/maps.json']=nil
K.keep(other,'module',2);flush(true)
assert(disk['MapKit/maps.json'],'... and every later change is written')
flush=session()
assert(K.manifest(file).modes[1]=='fap' and K.kept(file,'module')==1 and reads==2,'A new session takes both from disk')
assert(K.kept(file,'missing')==nil and reads==3,'Nothing kept: the map is read once')
assert(K.kept(file,'missing')==nil and reads==3,'... and only once a session')
put(file,'plain layout two, longer')
flush=session()
K.manifest(file);assert(reads==4 and K.kept(file,'module')==4,'A changed file is read again')
-- The list: a map the game no longer lists and whose file is gone loses its entry.
os.remove(other);listed={file}
local function box(v) return {get=function() return v end,set=function(_,x) v=x end} end
list(game.stub(MAP_LIST,{CurrentMapCategory=0,NextMatchOptions={},GetAddress=function() return 7 end}),nil,nil,box({}),box({}))
flush()
local saved=json.decode(disk['MapKit/maps.json'])
assert(saved[file] and not saved[other],'Deleted maps leave the cache')
-- The list: maps of a mode not chosen are left out unless all are asked for (then dimmed); the
-- search takes every word, in any case, from the name or the file name.
local tiles={}
-- A card is made for a map when it is shown (the game's own function, its card out).
local w=game.stub(MAP_LIST,{CurrentMapCategory=1,NextMatchOptions={},GetAddress=function() return 8 end,MenuState=0,ShowAutoSave=false,
    MapListTileView=game.stub('/Script/UMG.ListView',{BP_SetListItems=function(_,items) tiles=items end}),
    TileViewManager=game.stub(TILES,{GetMapButtonData=function(_,on,_,_,layout)
        cards=cards+1
        local n=cards
        cardHook(nil,nil,nil,nil,nil,nil,{get=function() return game.stub(BUTTON_DATA,{LayoutData=layout,GetAddress=function() return n end}) end})
    end})})
local function titles(items)
    local out={}
    for _,item in ipairs(items) do out[#out+1]=item.LayoutData[NAME]..(K.dimmed(item) and '*' or '') end
    return table.concat(out,',')
end
-- The game builds the list; a change of the view narrows the shown rows without a new build.
-- The game's own Custom tab: filled for most modes (its cards are not used), empty for its Fill a Pot.
local gameList={'a game card'}
local function shown()
    local out=box(gameList)
    list(w,nil,nil,out,box({}))
    local built=titles(out:get())
    K.narrow(w)
    assert(titles(tiles)==built,'Narrowing again shows what the build showed')
    return built
end
listed={file,plain};names[file],names[plain]='Town Night','Plain'
local got=shown();assert(got=="Plain","A map of a mode not chosen is left out: "..got)
K.view.all=true
got=shown();assert(got=='Town Night*,Plain','All maps: the incompatible one is dimmed: '..got)
K.view.search='NIGHT  town'
assert(shown()=='Town Night*','Every word, any case and order')
K.view.search=plain:match('[^/]+$'):upper()
assert(shown()=='Plain','The file name is searched too')
K.view.search='%a';assert(shown()=='','Plain text, not a pattern')
K.view.search='night';K.narrow(w);assert(titles(tiles)=='Town Night*','The view narrows the rows of the last build')
K.view.search='';K.narrow(w)
local made=cards
K.view.search='night';K.narrow(w);K.view.search='';K.narrow(w)
assert(cards==made,'A map shown once keeps its card')
-- Only the game's list keeps a card: one the view left out may be gone, and is made again.
K.view.search='night';K.narrow(w)
for _,item in ipairs(tiles) do item.gone=true end
K.view.search='';local was=cards;K.narrow(w)
assert(cards==was+1,'A gone card is made again: '..(cards-was))
K.view.all=false;K.view.search='';local before=cards;shown()
assert(cards==before+1,'A new build makes cards only for the maps it shows: '..(cards-before))
-- Creative opens every map: none is dimmed, and the view picks one kind (all, no mode, a mode's).
w.NextMatchOptions={GameMode=modeClass('B_CreativeGameMode_C')}
K.view.all,K.view.search=false,''
assert(shown()=='Town Night,Plain','Creative: every map, none dimmed')
K.view.genre='';K.narrow(w);assert(titles(tiles)=='Plain','Normal: maps of no mode')
K.view.genre='fap';K.narrow(w);assert(titles(tiles)=='Town Night','A mode: its maps')
K.view.genre=nil
-- A game mode whose Custom tab the game keeps empty (its Fill a Pot) plays no saved map.
w.NextMatchOptions={};K.view.all=true;gameList={}
assert(shown()=='','No saved maps where the game plays none')
gameList={'a game card'};K.view.all=false
-- A vanilla server plays no map that needs a module: no list shows it, Creative's neither.
w.NextMatchOptions={};vanilla=true
local got=shown();assert(got=='','Vanilla: a map that needs a module is left out: '..got)
K.view.all=true;assert(shown()=='Town Night*','... also with all maps shown')
w.NextMatchOptions={GameMode=modeClass('B_CreativeGameMode_C')}
assert(shown()=='Town Night','... and in Creative')
-- The official tab: a mode's own maps (put in the game's list) only while that mode is chosen.
local function official(name) return game.stub(BUTTON_DATA,{MapData={[MAP_FILE]=name,[MAP_NAME]=name},LayoutData={[NAME]='',[FILE]=''},GetAddress=function() return 'o:'..name end}) end
modes,specs={'fap'},{fap={own=function(f) return f=='FAPB:bundled' end}}
w.NextMatchOptions={};w.CurrentMapCategory=0;vanilla=false;K.view.all=false
local gameList2=box({official('Snowbreeze'),official('FAPB:bundled')})
local function names() local o={} for _,it in ipairs(tiles) do o[#o+1]=it.MapData[MAP_NAME] end return table.concat(o,',') end
list(w,nil,nil,gameList2,box({false,false}));K.narrow(w)
assert(names()=='Snowbreeze','Another mode chosen: the mode\'s own map is left out: '..names())
chosen='fap';gameList2=box({official('Snowbreeze'),official('FAPB:bundled')})
list(w,nil,nil,gameList2,box({false,false}));K.narrow(w)
assert(names()=='Snowbreeze,FAPB:bundled','Its mode chosen: shown')
-- A map missing a module of this game (user 11-21): left out of every tab, dimmed with all maps shown, and
-- it may be chosen (the list's pick is not taken back).
K.has=function(id) return id~='markers' end
assert(table.concat(K.missing(plain),',')=='markers' and #K.missing(file)==0,'What a map misses')
chosen=nil;w.NextMatchOptions={};w.CurrentMapCategory=0;K.view.all=false
local function layoutCard(f) return game.stub(BUTTON_DATA,{MapData={[MAP_FILE]='Level',[MAP_NAME]='Level'},LayoutData={[NAME]='Plain',[FILE]=f},GetAddress=function() return 'l:'..f end}) end
list(w,nil,nil,box({official('Snowbreeze'),layoutCard(plain)}),box({false,false}));K.narrow(w)
assert(#tiles==1 and tiles[1].MapData[MAP_NAME]=='Snowbreeze','Official tab: the map missing a module is left out')
K.view.all=true;list(w,nil,nil,box({official('Snowbreeze'),layoutCard(plain)}),box({false,false}));K.narrow(w)
assert(#tiles==2 and K.dimmed(tiles[2]) and not K.dimmed(tiles[1]),'... dimmed with all maps shown')
assert(K.plays({CustomMapSelected=true,LayoutData={[FILE]=plain}}),'... and it may be chosen')
K.view.all=false
-- One verdict (review 11-22: three spellings): what a list shows is what plays, on every tab and in the choice.
local other=file..'~other';put(other,'a map of fap')   -- (a map of the fap mode, which fap's own test refuses)
K.has=function() return true end
modes,specs={'fap'},{fap={playable=function(f) return f~=other end}}
chosen='fap';vanilla=false
local fapOptions={GameMode=modeClass('B_ObjectiveGameMode_C')}
local function where() return K.where(fapOptions) end
assert(K.verdict(file,where())=='plays' and K.verdict(other,where())=='other','The mode\'s own test decides')
assert(K.verdict(plain,where())=='plays','A map of no mode plays in any')
chosen=nil;assert(K.verdict(file,where())=='other','A mode\'s map in another mode')
chosen='fap';K.has=function(id) return id~='markers' end
assert(K.verdict(plain,where())=='missing' and K.plays({CustomMapSelected=true,LayoutData={[FILE]=plain}}),'Missing a module: dimmed, and it may be chosen')
vanilla=true;assert(K.verdict(plain,where())=='hidden','A vanilla server reads no module: hidden')
vanilla=false;K.has=function() return true end
-- The game's official tab holds a saved map the mode's own test refuses: dimmed there too (it was shown as
-- playable: that tab did not ask the mode).
w.CurrentMapCategory=0;w.NextMatchOptions=fapOptions;K.view.all=true;specs.fap.list=nil
list(w,nil,nil,box({layoutCard(other),layoutCard(file)}),box({false,false}));K.narrow(w)
assert(#tiles==2 and K.dimmed(tiles[1]) and not K.dimmed(tiles[2]),'Official tab: the refused map is dimmed, the other not')
K.view.all=false
-- Taking a chosen map back is MapKit's alone: before the game puts its objective map in, and after the
-- screen's events.
local function custom(f)
    local o={GameMode=fapOptions.GameMode,CustomMapSelected=true,LayoutData={[FILE]=f}}
    return game.stub(CUSTOM_MATCH,{NextMatchOptions=o,SetGameModeDefaultValues=function(self) self.defaults=true end,UpdateWidgetVisibility=function() end})
end
local s=custom(other)
assert(screen.ForceObjectiveMap(s)==nil and not s.NextMatchOptions.CustomMapSelected,'Taken back before the game\'s map; the game\'s own runs')
s=custom(other);screen['UpdateWidgetVisibility (after)'](s)
assert(not s.NextMatchOptions.CustomMapSelected and s.defaults,'Taken back after the screen\'s event, the mode\'s default map put in')
s=custom(file);screen.ForceObjectiveMap(s);screen['UpdateWidgetVisibility (after)'](s)
assert(s.NextMatchOptions.CustomMapSelected and not s.defaults,'A map that plays stays')
os.remove(other)
os.remove(file);os.remove(plain)
print('PASS map catalogue: read once per version of the file, module values kept, deleted maps dropped')
