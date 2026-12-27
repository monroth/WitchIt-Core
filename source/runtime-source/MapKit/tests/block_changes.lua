-- TODO 316: a record changed on a block that is already there reaches the other machines' readers. The game sends
-- the bytes but tells nothing when they arrive; the machine that changed them tells which block and what the record
-- is now, and each other machine puts it on its block and has the game take the bytes in as on arrival.
-- TODO 322: which block is told by the block's id (MapKit's record core.block), not by its class, place and bytes.
local codec=dofile('candidate/runtime-source/MapKit/mapdata.lua')
local base64=dofile('candidate/runtime-source/WitchItRuntime/Scripts/base64.lua')
local game=dofile('review-tests/reflection/game.lua')
local CLASS='/Game/Blueprints/StaticProps/Placeable/BP_PlaceableStaticProp.BP_PlaceableStaticProp_C'
local addresses=0
-- A block on one machine; it takes its bytes in (the game's InitMaterialsBySavedIndices) as it begins there.
local function block(machine,text,replicates,own)
    addresses=addresses+1
    local b={arr={},inits=0,machine=machine,address=addresses,own=own}
    for i=1,#text do b.arr[i]=text:byte(i) end
    local list={ForEach=function(_,fn) for i,v in ipairs(b.arr) do fn(i,{get=function() return v end}) end end}
    setmetatable(b,{__index=function(_,k) if k=='SavedMaterialIndices' then return list end end,
        __newindex=function(t,k,v) if k=='SavedMaterialIndices' then t.arr=v else rawset(t,k,v) end end})
    function b:GetFullName() return 'BP_PlaceableStaticProp_C /Game/L.L:PersistentLevel.B' end
    function b:GetAddress() return self.address end
    function b:HasAuthority() return self.machine.host or self.own==true end   -- (own: a guest's, made on its machine)
    b.bReplicates=replicates~=false
    function b:InitMaterialsBySavedIndices()
        self.inits=self.inits+1
        for _,fn in ipairs(self.machine.posts[CLASS..':InitMaterialsBySavedIndices'] or {}) do fn(self) end
    end
    function b:FlushNetDormancy() end
    function b:ForceNetUpdate() end
    game.stub(CLASS,b)
    b:InitMaterialsBySavedIndices();b.inits=0
    return b
end
local function text(b) local s={};for i,v in ipairs(b.arr) do s[i]=string.char(v) end;return table.concat(s) end
local function idOf(b) local _,records=codec.split(text(b));return records['core.block'] and records['core.block'].data end
-- The engine's replication of a block's bytes to a guest's copy (it tells the guest's game nothing).
local function replicate(from,to) to.arr={};for i,v in ipairs(from.arr) do to.arr[i]=v end end
-- Two machines: one net between them (an event: every machine hears it, the host's own included).
local handlers,logs={},{}
local net={on_event=function(t,fn) handlers[#handlers+1]=fn end,event=function(t,v) for _,fn in ipairs(handlers) do fn(v) end end}
local function machine(host)
    local m={host=host,posts={},events={}}
    local R={base64=base64,log=function(_,f,...) logs[#logs+1]=string.format(f,...) end,native={on_save=function() end},valid=function(o) return o end}
    function R.post(path,fn) m.posts[path]=m.posts[path] or {};table.insert(m.posts[path],fn) end
    function R.on(event,fn) m.events[event]=m.events[event] or {};table.insert(m.events[event],fn) end
    local C={net=net,replicate=function(o,field,value) o[field]=value end,owns=function() return host end}
    m.K={}
    dofile('candidate/runtime-source/MapKit/records.lua')(R,C,m.K,codec)
    function m.ended(b) for _,fn in ipairs(m.events.actor_end or {}) do fn(b,0) end end
    return m
end
local host,guest=machine(true),machine(false)
local before=codec.join('\1\2',{['anium.imp']={version=1,data='type A'}})

-- A block that holds records gets an id from the host as it begins there; its copies get their own.
local hostBlock=block(host,before)
local original=idOf(hostBlock)
assert(original,'the host gives a block holding records an id as it begins')
local plain=block(host,'\1\2')
assert(text(plain)=='\1\2','a block without records stays as the game has it')
local copy=block(host,text(hostBlock))
assert(idOf(copy) and idOf(copy)~=original,'a copy begins with its own id, not its original\'s')
-- The guests' copies come whole, with the ids.
local guestBlock=block(guest,text(hostBlock))
local guestCopy=block(guest,text(copy))
assert(idOf(guestBlock)==original,'the guest\'s block has the host\'s id')

-- The host changes the type: the guest's block gets the record and the game's arrival, once; the copy stays.
host.K.write(hostBlock,'anium.imp',1,'type B')
assert(host.K.records(hostBlock)['anium.imp'].data=='type B','the host has the change')
assert(text(guestBlock)==text(hostBlock),'the guest has the same bytes')
assert(guestBlock.inits==1,'the guest\'s game takes them in as on arrival (its readers hear it)')
assert(hostBlock.inits==0,'the host, which made the change, is not told again')
assert(guestCopy.inits==0 and guest.K.records(guestCopy)['anium.imp'].data=='type A','the copy on its original is left alone')

-- The engine's bytes come after the word or before it: the same bytes either way.
host.K.write(hostBlock,'anium.imp',1,'type C')
assert(guestBlock.inits==2 and text(guestBlock)==text(hostBlock),'told before the engine\'s bytes')
replicate(hostBlock,guestBlock)
assert(text(guestBlock)==text(hostBlock),'the engine brings the same bytes')
host.K.write(hostBlock,'anium.imp',1,'type D')
replicate(hostBlock,guestBlock)
assert(guestBlock.inits==3,'told after the engine\'s bytes')

-- No change, nothing told.
host.K.write(hostBlock,'anium.imp',1,'type D')
assert(guestBlock.inits==3,'no change, nothing told')

-- A record taken off reaches the guest too; the block keeps its id.
host.K.write(hostBlock,'anium.imp',nil,nil)
assert(guestBlock.inits==4 and guest.K.records(guestBlock)['anium.imp']==nil,'a removed record is removed there')
assert(idOf(guestBlock)==original,'the block keeps its id')

-- A block placed plain gets its first record as it is placed: its id with it, and it comes to the guest whole.
local placed=block(host,'\1\2')
host.K.write(placed,'anium.imp',1,'type A')
assert(idOf(placed),'the first record brings the block\'s id')
assert(host.K.block(idOf(placed))==placed and host.K.block_id(placed)==idOf(placed),'the host finds it by that id: a guest\'s change of it comes by it')
local guestPlaced=block(guest,text(placed))
host.K.write(placed,'anium.imp',1,'type B')
assert(guestPlaced.inits==1 and guest.K.records(guestPlaced)['anium.imp'].data=='type B','found by the id it came with')

-- A block that has not come to the guest yet: nothing there (it comes whole, with the record).
local away=block(host,before)
host.K.write(away,'anium.imp',1,'type B')
assert(#logs==0,'nothing guessed, nothing logged')

-- A guest's block that ended is no longer found by its id.
guest.ended(guestBlock)
host.K.write(hostBlock,'anium.imp',1,'type E')
assert(guestBlock.inits==4,'an ended block is not told')

-- An aiming preview does not replicate: its records go with the block placed from it, nothing told.
local preview=block(host,'\1\2',false)
local inits=guestPlaced.inits
host.K.write(preview,'anium.imp',1,'type B')
assert(guestPlaced.inits==inits and guestCopy.inits==0,'nothing told for a preview')
-- What a guest is about to place is its own (Anium 26.12: guests place markers too): marked there, with no id, nobody
-- told; a copy of the host's block does not answer to its original's id.
local changed=guestPlaced.inits
local own=block(guest,'\1\2',true,true)
guest.K.write(own,'anium.imp',1,'type C')
assert(guest.K.records(own)['anium.imp'].data=='type C' and not idOf(own),'marked, without an id')
local ownCopy=block(guest,text(guestCopy),true,true)
assert(guest.K.block(idOf(guestCopy))==guestCopy and guest.K.block_id(ownCopy)==nil,'the host\'s block keeps its id there')
assert(guestPlaced.inits==changed and guestCopy.inits==0,'nobody told')
-- Every machine finds a block by the id both know: a guest names a block to the host by it (TODO 316).
assert(host.K.block(host.K.block_id(hostBlock))==hostBlock and host.K.block_id(hostBlock)==original,'the host finds its block by the id')
print('PASS MapKit: a changed block reaches the other machines as an arrival, found by its id')
