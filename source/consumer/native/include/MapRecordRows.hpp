// The map record (MAPDATA.md) in a layout's block rows, without the engine: the tail codec, the carrier
// row of ours that holds the record, and taking the record off the rows as the game reads a layout.
// Block bytes: game bytes | records | u32 tail size | "WIP1".
#pragma once
#include <cstdint>
#include <cstring>
#include <map>
#include <optional>
#include <stdexcept>
#include <string>
#include <utility>

namespace witchit::map_record {
// Records of one tail: id -> (version, data), in id order.
using Records=std::map<std::string,std::pair<std::uint8_t,std::string>>;

// The carrier: one row the writer appends to the block rows of every save that has a map record, so a map
// without blocks keeps it too. The reader takes it off before anything spawns, so with our native part it
// never exists in the world. A game without it spawns what the row says: a wall hook (BP_MetalWallHook: a
// plain placeable static, one 9x22x18 cm mesh, no script of its own, the smallest of the game's 246 single-mesh
// placeable statics) 1 km under the map's origin, with no switch id (-1: the loader links ids above -1 only), rotation
// zero, scale 1, and material option 0 for its one material slot (the game's byte, as a fresh hook saves it).
inline constexpr wchar_t carrier_class[]=L"BP_MetalWallHook";
inline constexpr double carrier_location[3]{0,0,-100000};
inline constexpr std::int32_t carrier_id=-1;
inline const std::string carrier_game_bytes(1,'\0');

inline std::optional<std::size_t> tail_start(const std::string& b) {
    const std::size_t n=b.size();
    if(n<8 || b.compare(n-4,4,"WIP1")!=0)return {};
    std::uint32_t size{};std::memcpy(&size,b.data()+n-8,4);
    if(size<8 || size>n)throw std::runtime_error("map data tail size out of range");
    return n-size;
}
inline Records records(const std::string& b,std::size_t at,std::size_t end) {
    Records out;
    while(at<end) {
        const std::size_t n=std::uint8_t(b[at]);
        if(at+1+n+5>end)throw std::runtime_error("truncated map data record");
        std::string id=b.substr(at+1,n);at+=1+n;
        const auto version=std::uint8_t(b[at]);std::uint32_t length{};std::memcpy(&length,b.data()+at+1,4);at+=5;
        if(at+length>end)throw std::runtime_error("truncated map data record");
        out[id]={version,b.substr(at,length)};at+=length;
    }
    return out;
}
inline std::string tail(const Records& records) {
    if(records.empty())return {};
    std::string body;
    for(const auto& [id,value]:records) {
        body+=char(id.size());body+=id;body+=char(value.first);
        const std::uint32_t length=std::uint32_t(value.second.size());body.append(reinterpret_cast<const char*>(&length),4);
        body+=value.second;
    }
    const std::uint32_t size=std::uint32_t(body.size()+8);body.append(reinterpret_cast<const char*>(&size),4);body+="WIP1";
    return body;
}
// The carrier's bytes for a map record.
inline std::string carrier_bytes(const std::string& record) {
    return carrier_game_bytes+tail({{"map",{1,record}}});
}
// As the game writes a layout: a map record goes onto a carrier appended after the game's rows, which stay
// as they are. Rows: append_carrier() -> its index, set_bytes(i,bytes).
template<class Rows> void put(Rows& rows,const std::string& record) {
    if(record.empty())return;
    rows.set_bytes(rows.append_carrier(),carrier_bytes(record));
}
// As the game reads a layout: the map record comes off every row and the carrier rows go. Rows: size(),
// bytes(i), set_bytes(i,bytes), carrier(i), remove(i). The carrier's record wins over one on a block (maps
// saved before the carrier had it on their first block row).
template<class Rows> std::optional<std::string> take(Rows& rows) {
    std::optional<std::string> found;
    for(int i=int(rows.size());i-->0;) {
        const std::string bytes=rows.bytes(i);
        const auto start=tail_start(bytes);
        auto held=start?records(bytes,*start,bytes.size()-8):Records{};
        const auto map=held.find("map");
        const bool had=map!=held.end();
        if(had) {
            if(!found || rows.carrier(i))found=map->second.second;
            held.erase(map);
        }
        if(rows.carrier(i))rows.remove(i);
        else if(had)rows.set_bytes(i,bytes.substr(0,*start)+tail(held));
    }
    return found;
}
}
