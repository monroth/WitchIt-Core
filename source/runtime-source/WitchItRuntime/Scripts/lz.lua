-- A long text made short: what is already in it is written as "that many bytes from that far back".
-- The mods' data between games are JSON with the same names again and again (a map's World edits: 900 KB, a
-- seventh of it packed; measured live 27.12: it filled the guest's connection for 17 s before the map's own objects came).
-- Packed: any number of [bytes as they are: count, the bytes][bytes from before: count, how far back].
local L={}
local STEP=8   -- the shortest run worth writing as a copy
local function number(n)   -- 7 bits a byte, the high bit: more follow
    local out=''
    while n>127 do out=out..string.char(n&127|128);n=n>>7 end
    return out..string.char(n)
end
function L.pack(text)
    local out,seen,size,at,from={},{},#text,1,1
    while at+STEP-1<=size do
        local key=text:sub(at,at+STEP-1)
        local was=seen[key]
        seen[key]=at
        if was then
            local count=STEP
            while at+count+63<=size and text:sub(at+count,at+count+63)==text:sub(was+count,was+count+63) do count=count+64 end
            while at+count<=size and text:byte(at+count)==text:byte(was+count) do count=count+1 end
            out[#out+1]=number(at-from)..text:sub(from,at-1)..number(count)..number(at-was)
            at=at+count;from=at
        else at=at+1 end
    end
    out[#out+1]=number(size-from+1)..text:sub(from)
    return table.concat(out)
end
-- limit: the longest text accepted (the data come from another player's game).
function L.unpack(packed,limit)
    local bytes,size,at={},0,1
    local function number()
        local n,shift=0,0
        while true do
            local b=packed:byte(at)
            assert(b and shift<=28,'Invalid packed data')
            at=at+1;n=n|(b&127)<<shift;shift=shift+7
            if b<128 then return n end
        end
    end
    while at<=#packed do
        local count=number()
        assert(at+count-1<=#packed and size+count<=limit,'Invalid packed data')
        for i=at,at+count-1 do size=size+1;bytes[size]=packed:byte(i) end
        at=at+count
        if at>#packed then break end
        local copied,back=number(),number()
        assert(back>=1 and back<=size and size+copied<=limit,'Invalid packed data')
        for _=1,copied do size=size+1;bytes[size]=bytes[size-back] end
    end
    local out={}
    for i=1,size,4096 do out[#out+1]=string.char(table.unpack(bytes,i,math.min(i+4095,size))) end
    return table.concat(out)
end
return L
