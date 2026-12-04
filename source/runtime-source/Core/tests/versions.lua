-- The version grammar: Core reads exactly what the launcher writes (review 22.11 A1: a local build's
-- "0.6.0-dev.…" was refused, and a host with one looked incompatible). The cases are the launcher's too
-- (tests/versions.txt; launcher/src/resolve.rs grammar_shared_with_core).
local R={}
dofile('candidate/runtime-source/Core/tests/lib/mods.lua')(R)
R.json=dofile('candidate/runtime-source/WitchItRuntime/Scripts/json.lua')
local P=dofile('candidate/runtime-source/Core/modpack.lua')(R.json,R.manifests)
local cases=0
for line in io.lines('candidate/runtime-source/Core/tests/versions.txt') do
    local words={}
    for word in line:gmatch('%S+') do words[#words+1]=word end
    if #words>0 and not words[1]:find('^#') then
        cases=cases+1
        if words[1]=='kind' then
            local v=P.version(words[2])
            assert((v and v.kind or 'none')==words[3],line)
            -- (what the game publishes and takes from others: the grammar, nothing else)
            assert(P.public_map({core=words[2]})==(v~=nil),line)
        elseif words[1]=='base' then
            assert(P.version(words[2]).base==words[3],line)
        elseif words[1]=='order' then
            local want=({['<']=-1,['=']=0,['>']=1})[words[3]]
            assert(P.compare(words[2],words[4])==want and P.compare(words[4],words[2])==-want,line)
        elseif words[1]=='same' then
            assert(P.same(words[2],words[3])==(words[4]=='yes') and P.same(words[3],words[2])==(words[4]=='yes'),line)
        else error('unknown case: '..line) end
    end
end
assert(cases>20,'the shared cases are read')
-- The version a build publishes: the record's when the grammar reads it and it is of the manifest's release.
local B='0.6.0-dev.202611221530+ab12cd34'
assert(P.published(B,'0.6.0')==B,'a local build publishes its date and content')
assert(P.published('0.6.0-nightly.7','0.6.0')=='0.6.0-nightly.7','a nightly its stamp')
assert(P.published('0.5.0-dev.202611221530+ab12cd34','0.6.0')=='0.6.0','a record of another release is stale: the manifest')
assert(P.published('0.6.0-dev.ab12cd34','0.6.0')=='0.6.0','a record outside the grammar: the manifest')
assert(P.published(nil,'0.6.0')=='0.6.0','no record: the manifest')
assert(P.published(nil,'0.6.0-nightly.7')=='0.6.0-nightly.7','a copied nightly: its manifest')
assert(P.published(B,'0.6.0-nightly.7')=='0.6.0-nightly.7','a nightly manifest outranks a local-build record of its folder')
-- A host on a local build of Core is a readable host, and the same build matches - also recorded on the
-- guest's machine at another time (host + VM2 on one build).
local F='0.6.0-dev.202611221530+0000abcd'
local advert=P.parse_advert(R.json.encode({protocol=3,packages={core=B,fillapotplus=F},
    required={fillapotplus=F},vanilla=false}))
assert(advert,'a host with local builds is readable')
assert(P.mismatch(advert.required,{core='0.6.0',fillapotplus=F})==nil,'the same build matches')
assert(P.mismatch(advert.required,{fillapotplus='0.6.0-dev.202611230800+0000abcd'})==nil,'the same content dated otherwise matches')
for _,guest in ipairs({'0.6.0-dev.202611221530+ffffffff','0.6.0-dev.202611230800+ffffffff','0.6.0-dev.202611010000+ffffffff'}) do
    local differ=P.mismatch(advert.required,{fillapotplus=guest})
    assert(differ and differ:find('different builds',1,true),'two builds of one release: neither must update - '..tostring(differ))
end
assert(P.mismatch({fillapotplus='0.6.0'},{fillapotplus='0.5.0'}):find('^Guest must update'),'an older guest updates')
print('PASS version grammar ('..cases..' shared cases)')
