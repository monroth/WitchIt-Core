-- Mod data between the host and its guests, by topic. The host publishes values to
-- every guest; a guest sends requests to the host. A message is one JSON value,
-- base64 encoded (a long one packed first: lz.lua) and cut into chunks, one native RPC per chunk:
-- ClientSetRevisionNumber to a guest, ExecuteConsoleCommandFromClient to the host.
-- A short message goes out at once. A long one goes out in bursts paced to a share
-- of the connection's rate, and its receiver acknowledges what arrived: at most WINDOW
-- chunks are on their way unacknowledged (the engine drops a connection holding too many
-- reliable calls unacknowledged, as a guest busy loading a map does); short messages pass
-- it meanwhile.
-- Two kinds of topic. A state topic - C.net.publish(topic, value) / C.net.watch(topic, fn) - is a value that holds
-- until the next one: the latest is kept and given to a guest who joins later, and a newer one replaces an older one
-- still on its way. An event topic - C.net.event(topic, value) / C.net.on_event(topic, fn) - is something that happened
-- once (a blink, a rewind): it goes to the guests there now, each one whole (a short one passes a long one on its way,
-- as messages do); it is never kept, never given to a guest who joins later and never replaced by a later one (review
-- 11-22: one-shot moves sent as state reached joiners again, and each mod guessed an age past which to drop them).
-- A mod of each player's own (not synced) that both the host and a guest have talks apart from all this, on a vanilla
-- server too, where the host sends its guests nothing: the guest asks - C.net.ask(topic, value), of a host that plays
-- with mods - and the host answers that guest alone: C.net.tell(ps, topic, value), an event (Fair teams' history).
-- A value from the host is for the host's level: it names it, and a guest not yet there (still in the
-- travel level, live 11-20) keeps it and hands it to the mods only on arriving there - a value given
-- early was forgotten with the travel level (the guest played the next map as vanilla). One place, for
-- every topic: no mod keeps or re-asks anything for this.
-- A value the host publishes is the value on every machine, the host's own included (its watchers hear it as it
-- publishes): a watcher does the same everywhere and asks nothing about roles (user 11-21: watchers that asked
-- the role took the host for a guest at each map's begin).
return function(R,C)
    local N,T={},{}
    local PC='/Game/Blueprints/Player/B_PlayerController.B_PlayerController_C:'
    local PREFIX='WIR4:'
    local EVENT_PREFIX='WIR4E:'   -- (an event's chunks: the same layout under their own mark)
    N.LIMIT=4194304   -- largest JSON value of one message
    local CHUNK=700   -- base64 characters per RPC; with the header a chunk stays under 800
    local MAX_CHUNKS=math.ceil(math.ceil(N.LIMIT/3)*4/CHUNK)
    local BURST=12    -- chunks sent together, about 8 KB
    local SHARE=.75   -- of the connection's rate a long message may use
    local WINDOW=96   -- chunks on their way unacknowledged (the engine allows 256 reliable calls)
    local PACKED,MARK=BURST*CHUNK//4*3,'Z'   -- a value longer than one burst goes packed, under a mark no JSON begins with
    local ACK=24      -- a receiver acknowledges every ACK chunks and the last
    local ACK_PREFIX='WIR4A:'
    local latest,watchers,events,requests,peers={},{},{},{},{}
    local packs={}    -- [controller address] = a guest whose Core reads packed values (since 0.5.7)
    local waiting={}  -- [topic] = {level, value, pc}: sent for a level this guest has not reached yet
    local incoming={} -- [controller address][topic] = message being assembled
    local outgoing={} -- [controller address] = {pc=, messages={}, cancel=}
    local serial=0

    -- (a value of the host's is for a game at its level that has its game state: a guest's game state comes by
    -- replication after the level begins - live VM1 11-22, a mid-match joiner was handed the shield's and the sensor's
    -- state before it, their match clock read nothing and Example mod stopped)
    local function here(level) local s=C.session();return level==C.level(s.world) and s.gs~=nil end
    local function deliver(pc,down,text)
        if down then pc:ClientSetRevisionNumber(text) else pc:ExecuteConsoleCommandFromClient(text) end
    end
    local drain
    -- (a world's level name, as the log names it)
    local function send(pc,down,topic,value,event,own)
        serial=serial+1
        if down then value={level=C.level(C.session().world),value=value,own=own} end
        local bytes=R.json.encode(value,N.LIMIT)
        if down and #bytes>PACKED and packs[pc:GetAddress()] then bytes=MARK..R.lz.pack(bytes) end
        local body=R.base64.encode(bytes)
        local count=math.ceil(#body/CHUNK)
        local chunks={}
        local prefix=event and EVENT_PREFIX or PREFIX
        for i=1,count do
            chunks[i]=prefix..serial..':'..i..':'..count..':'..topic..':'..body:sub((i-1)*CHUNK+1,i*CHUNK)
        end
        local key=pc:GetAddress()
        local queue=outgoing[key]
        if queue and not event then
            for i,message in ipairs(queue.messages) do
                if message.topic==topic and not message.event then table.remove(queue.messages,i);break end
            end
        end
        if count<=BURST then
            for _,text in ipairs(chunks) do deliver(pc,down,text) end
            return
        end
        if not queue then queue={pc=pc,messages={}};outgoing[key]=queue end
        queue.messages[#queue.messages+1]={id=serial,topic=topic,down=down,event=event,chunks=chunks,next=1,acked=0}
        if not queue.cancel then drain(key) end
    end
    drain=function(key)
        local queue=outgoing[key]
        queue.cancel=nil
        local full=false
        for _=1,BURST do
            local message=queue.messages[1]
            if not message then break end
            if message.next-1-message.acked>=WINDOW then full=true;break end
            deliver(queue.pc,message.down,message.chunks[message.next])
            message.next=message.next+1
            if message.next>#message.chunks then table.remove(queue.messages,1) end
        end
        if not queue.messages[1] then outgoing[key]=nil;return end
        -- A full window goes on with the next acknowledgement (a guest loading a map sends none
        -- until it has loaded: the calls already sent wait in the engine meanwhile).
        queue.full=full
        if full then return end
        local rate=queue.pc.NetConnection.CurrentNetSpeed*SHARE
        queue.cancel=R.after(math.ceil(BURST*CHUNK*1000/rate),function() drain(key) end)
    end
    -- An acknowledgement: chunks of message id up to index arrived.
    local function acknowledged(pc,text)
        local id,index=text:match('^'..ACK_PREFIX..'(%d+):(%d+)$')
        local queue=outgoing[pc:GetAddress()]
        if not id or not queue then return end
        for _,message in ipairs(queue.messages) do
            if message.id==tonumber(id) then message.acked=math.max(message.acked,tonumber(index)) end
        end
        if queue.full then drain(pc:GetAddress()) end
    end

    local function notify(topic,value,pc)
        latest[topic]=value
        for _,fn in ipairs(watchers[topic] or {}) do
            if latest[topic]~=value then return end
            fn(value,pc)
        end
    end
    function N.watch(topic,fn)
        watchers[topic]=watchers[topic] or {};table.insert(watchers[topic],fn)
        if latest[topic]~=nil then fn(latest[topic]) end
    end
    function N.on_request(topic,fn) requests[topic]=fn end
    function N.publish(topic,value)
        notify(topic,value)
        for _,pc in pairs(peers) do
            if latest[topic]~=value then return end
            send(pc,true,topic,value)
        end
    end
    -- An event: fn(value, pc) on every machine there now, the host's own included (it hears it as it sends it).
    local function happened(topic,value,pc)
        for _,fn in ipairs(events[topic] or {}) do fn(value,pc) end
    end
    function N.on_event(topic,fn) events[topic]=events[topic] or {};table.insert(events[topic],fn) end
    function N.event(topic,value)
        happened(topic,value)
        for _,pc in pairs(peers) do send(pc,true,topic,value,true) end
    end
    -- (a guest of a vanilla session asks only once the host has sent it something: a vanilla
    -- host never gets mod data)
    local heard=false
    R.on('world_end',function() heard=false end)
    -- A request is answered by the machine that runs the match: the host, or this one alone (Creative, its Playtest -
    -- review 11-22: offline requests went the guest's way and were dropped without a word).
    function N.request(topic,value)
        local s=C.session()
        if C.owns(s) then
            if requests[topic] then requests[topic](s.pc and s.pc.PlayerState,value) end
        elseif s.pc and (not s.is_vanilla_session or heard) then
            send(s.pc,false,topic,value)
        end
    end
    function N.ask(topic,value)
        local s=C.session()
        if s.role~='client' or not s.pc or not C.mods.modded_host() then return false end
        send(s.pc,false,topic,value)
        return true
    end
    function N.tell(ps,topic,value)
        local pc=R.valid(ps) and R.valid(ps:GetOwner())
        if pc then send(pc,true,topic,value,true,true) end
    end
    -- A guest's connection at the most the game lets a host send (its own setting: 100 KB a second). The game begins
    -- with 20, which a mod's data, or a map sent object by object, fills for many seconds.
    function N.fast(connection)
        local driver=connection.Driver
        connection.CurrentNetSpeed=math.max(connection.CurrentNetSpeed,math.min(100000,driver.MaxClientRate,driver.MaxInternetClientRate))
    end
    -- Core's connection handling: the guest's per-world inventory, and the host's peers.
    function T.request(pc,topic,value) send(pc,false,topic,value) end
    function T.add(pc,reads_packed) peers[pc:GetAddress()],packs[pc:GetAddress()]=pc,reads_packed end
    function T.remove(pc)
        local key=pc:GetAddress()
        local queue=outgoing[key]
        if queue and queue.cancel then queue.cancel() end
        peers[key],packs[key],incoming[key],outgoing[key]=nil,nil,nil,nil
    end
    function T.replay(pc)
        for topic,value in pairs(latest) do send(pc,true,topic,value) end
    end
    function T.send(pc,topic,value) send(pc,true,topic,value) end

    -- (HasAuthority here is the controller's own: which end of THAT connection this copy is - the server's copy of a
    -- guest's controller, or the guest's of its own - not the session's role; audit 11-20)
    local function receive(pc,text,down)
        text=type(text)=='string' and text or text:ToString()
        if not down and text:sub(1,#ACK_PREFIX)==ACK_PREFIX then
            if pc:HasAuthority() and not pc:IsLocalPlayerController() then acknowledged(pc,text) end
            return
        end
        local event=text:sub(1,#EVENT_PREFIX)==EVENT_PREFIX
        if not event and text:sub(1,#PREFIX)~=PREFIX or #text>800 then return end
        if down then
            if pc:HasAuthority() or not pc:IsLocalPlayerController() then return end
        elseif not pc:HasAuthority() or pc:IsLocalPlayerController() then return end
        local id,index,count,topic,payload=text:match('^'..(event and EVENT_PREFIX or PREFIX)..'(%d+):(%d+):(%d+):([%w._]+):([%w+/=]*)$')
        id,index,count=tonumber(id),tonumber(index),tonumber(count)
        if not id or count>MAX_CHUNKS or index<1 or index>count then R.log('Core','Mod data dropped: bad chunk header');return end
        -- The host assembles only requests it answers.
        if not down and not requests[topic] then return end
        local key=pc:GetAddress()
        local open=incoming[key] or {};incoming[key]=open
        -- (a state topic's newer value takes the place of one still being assembled; each event is its own)
        local slot=event and topic..'#'..id or topic
        local message=open[slot]
        if index==1 then message={id=id,count=count,parts={}};open[slot]=message
        elseif not message or message.id~=id or message.count~=count or #message.parts~=index-1 then
            R.log('Core','Mod data %s dropped: chunk %d of %d out of order',topic,index,count)
            open[slot]=nil;return
        end
        message.parts[index]=payload
        if down and count>BURST and (index%ACK==0 or index==count) then deliver(pc,false,ACK_PREFIX..id..':'..index) end
        if index<count then return end
        open[slot]=nil
        local ok,value=pcall(function()
            local bytes=R.base64.decode(table.concat(message.parts))
            if bytes:sub(1,1)==MARK then bytes=R.lz.unpack(bytes:sub(2),N.LIMIT) end
            return R.json.decode(bytes,N.LIMIT)
        end)
        if not ok then R.log('Core','Ignored malformed mod data: %s',topic);return end
        if not down then requests[topic](pc.PlayerState,value);return end
        -- (an answer to one player's own mod says nothing of the session's: the synced mods stay silent on a vanilla server)
        if not (type(value)=='table' and value.own) then heard=true end
        local level=type(value)=='table' and value.level or nil
        value=type(value)=='table' and value.value or nil
        if event then
            -- (an event of another level is over by the time this game gets there: never kept)
            if not here(level) then R.log('Core','From the host: event %s for %s - not here (now %s)',topic,tostring(level),tostring(C.level(C.session().world)));return end
            happened(topic,value,pc);return
        end
        if level and not here(level) then
            R.log('Core','From the host: %s for %s - kept until this game is there (now %s%s)',topic,level,tostring(C.level(C.session().world)),
                C.session().gs and '' or ', no game state yet')
            waiting[topic]={level=level,value=value,pc=pc};return
        end
        waiting[topic]=nil
        notify(topic,value,pc)
    end
    -- The session changed (Core, each real change: a level begun, its game state come): what the host sent for the
    -- level this game is now at, with its game state, is handed over now.
    function T.flush()
        for topic,w in pairs(waiting) do
            if here(w.level) then
                R.log('Core','From the host: %s handed over on arriving in %s',topic,w.level)
                waiting[topic]=nil;notify(topic,w.value,w.pc)
            end
        end
    end
    R.post(PC..'ClientSetRevisionNumber',function(pc,text) receive(pc,text,true) end)
    R.post(PC..'ExecuteConsoleCommandFromClient',function(pc,text) receive(pc,text,false) end)
    -- Pending bursts are world timers; the runtime cancels them with the world.
    -- (what waits for a level stays through the travel; off a server it is nobody's)
    R.on('world_end',function() latest,peers,packs,incoming,outgoing={},{},{},{},{} end)
    function T.left() waiting={} end
    return N,T
end
