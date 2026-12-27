-- What is packed comes back the same; repeated text gets much shorter; broken or oversized data are refused.
local L=dofile('candidate/runtime-source/WitchItRuntime/Scripts/lz.lua')
local LIMIT=4194304
local function same(text) local packed=L.pack(text);assert(L.unpack(packed,LIMIT)==text);return #packed end
for _,text in ipairs({'','a','1234567','12345678','aaaaaaaaaaaaaaaaaaaaaaaa',('\0\255'):rep(5000),('0123456789abcdef'):rep(1)..'x'}) do same(text) end
math.randomseed(430)
for i=1,400 do
    local parts={}
    for j=1,math.random(0,600) do parts[j]=string.char(97+math.random(0,i%7)) end
    same(table.concat(parts))
end
local rows={}
for i=1,3000 do rows[i]=('{"class":"/Game/Blueprints/StaticProps/Placeable/Utility/BP_CollisionWall.BP_CollisionWall_C","name":"Wall_%d","x":%d}'):format(i,i*37%9001) end
local text=table.concat(rows,',')
assert(same(text)<#text/5,'rows alike pack to a fifth or less')
local packed=L.pack(text)
assert(not pcall(L.unpack,packed,#text-1),'longer than allowed')
assert(L.unpack(packed,#text)==text)
assert(not pcall(L.unpack,packed:sub(1,#packed//2),LIMIT) or L.unpack(packed:sub(1,#packed//2),LIMIT)~=text)
for _,bad in ipairs({'\5abc','\0\8\1','\1a\8\2','\1a\8\0','\255\255\255\255\255\255','\1a\8'}) do assert(not pcall(L.unpack,bad,LIMIT),'broken data are refused') end
print('PASS packed text')
