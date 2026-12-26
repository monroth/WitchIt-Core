#pragma once
// Players' games talk to each other directly, past the match's server: Steam's networking messages (a word to a Steam id
// on a channel; Steam carries it over its own relays). By the plain functions of the steam_api64.dll the game has loaded
// and started itself; nothing of the game's own networking is touched. A game hears only the players it accepts, and has
// to accept them again and again (accept): Steam gives a connection up when the other side does not accept it in ten
// seconds, and the word is lost with it. It refuses one too while either side has not fetched the keys of Steam's network,
// some seconds after the first use (ready).
#include <windows.h>
#include <cstdint>
#include <stdexcept>
#include <string>
#include <utility>
namespace witchit::peers {
constexpr int CHANNEL=4177;                    // (ours: the game uses none)
constexpr std::size_t MOST=512*1024;           // (Steam's largest message)
#pragma pack(push,1)
struct Identity { std::int32_t type; std::int32_t size; std::uint64_t steam; std::uint8_t rest[120]; }; // SteamNetworkingIdentity
#pragma pack(pop)
static_assert(sizeof(Identity)==136);
struct Message { void* data; std::int32_t size; std::uint32_t connection; Identity from; };             // SteamNetworkingMessage_t, its head
static_assert(offsetof(Message,from)==16);
struct Steam {
    void *messages{},*friends{};
    int (*send)(void*,const Identity&,const void*,std::uint32_t,int,int){};
    int (*receive)(void*,int,Message**,int){};
    void (*release)(Message*){};
    bool (*has_friend)(void*,std::uint64_t,int){};
    bool (*accept)(void*,const Identity&){};
    int (*session)(void*,const Identity&,struct Connection*,void*){};
    int (*relays)(void*,struct Relays*){};
    void* utils{};
};
struct Connection {   // SteamNetConnectionInfo_t
    Identity who; std::int64_t data; std::uint32_t listen; std::uint8_t address[18]; std::uint16_t pad; std::uint32_t pop,relay;
    int state,end; char why[128],what[128]; int flags; std::uint32_t rest[63];
};
static_assert(offsetof(Connection,state)==176&&sizeof(Connection)==696);
struct Relays { int available,measuring,config,any; char what[256]; };   // SteamRelayNetworkStatus_t
template<class F> bool find(HMODULE dll,const char* name,F& out) noexcept { out=reinterpret_cast<F>(GetProcAddress(dll,name));return out!=nullptr; }
// Steam as the game has it now; throws when it has none.
inline const Steam& steam() {
    static Steam s;
    if(s.messages)return s;
    HMODULE dll=GetModuleHandleW(L"steam_api64.dll");
    if(!dll)throw std::runtime_error("the game runs without Steam");
    void (*fetch)(void*)=nullptr;
    void* (*get_messages)()=nullptr;void* (*get_friends)()=nullptr;void* (*get_utils)()=nullptr;
    bool (*set)(void*,int,std::int32_t)=nullptr;
    Steam n;
    if(!(find(dll,"SteamAPI_SteamNetworkingMessages_SteamAPI_v002",get_messages)&&find(dll,"SteamAPI_SteamFriends_v017",get_friends)
        &&find(dll,"SteamAPI_SteamNetworkingUtils_SteamAPI_v004",get_utils)&&find(dll,"SteamAPI_ISteamNetworkingUtils_SetGlobalConfigValueInt32",set)
        &&find(dll,"SteamAPI_ISteamNetworkingMessages_SendMessageToUser",n.send)&&find(dll,"SteamAPI_ISteamNetworkingMessages_ReceiveMessagesOnChannel",n.receive)
        &&find(dll,"SteamAPI_SteamNetworkingMessage_t_Release",n.release)&&find(dll,"SteamAPI_ISteamFriends_HasFriend",n.has_friend)
        &&find(dll,"SteamAPI_ISteamNetworkingUtils_InitRelayNetworkAccess",fetch)&&find(dll,"SteamAPI_ISteamNetworkingMessages_AcceptSessionWithUser",n.accept)
        &&find(dll,"SteamAPI_ISteamNetworkingMessages_GetSessionConnectionInfo",n.session)&&find(dll,"SteamAPI_ISteamNetworkingUtils_GetRelayNetworkStatus",n.relays)))
        throw std::runtime_error("the game's Steam library is another one");
    void* utils=n.utils=get_utils();
    n.friends=get_friends();n.messages=get_messages();
    if(!utils||!n.friends||!n.messages)throw std::runtime_error("Steam has not started");
    constexpr int ICE=104;   // (k_ESteamNetworkingConfig_P2P_Transport_ICE_Enable) 0: over Steam's relays only - no player learns another's address
    set(utils,ICE,0);
    fetch(utils);
    return s=n;
}
inline Identity identity(const std::string& id) {
    Identity i{16,8,0,{}};   // k_ESteamNetworkingIdentityType_SteamID
    if(id.size()!=17||id.find_first_not_of("0123456789")!=std::string::npos)throw std::runtime_error("not a Steam id");
    i.steam=std::stoull(id);
    return i;
}
// A word to a player, whole and in order; Steam's result (1: on its way).
inline int send(const std::string& id,const std::string& text) {
    constexpr int RELIABLE=8,RESTART=32;   // (k_nSteamNetworkingSend_Reliable, _AutoRestartBrokenSession)
    if(text.empty()||text.size()>MOST)throw std::runtime_error("a message of 1 byte to 512 KB");
    const auto& s=steam();
    return s.send(s.messages,identity(id),text.data(),static_cast<std::uint32_t>(text.size()),RELIABLE|RESTART,CHANNEL);
}
// The next word that came: {who, text}; who is empty when there is none.
inline std::pair<std::string,std::string> receive() {
    const auto& s=steam();
    Message* m=nullptr;
    if(s.receive(s.messages,CHANNEL,&m,1)<1||!m)return {};
    struct Release { const Steam& s; Message* m; ~Release(){s.release(m);} } release{s,m};
    if(m->from.type!=16||!m->data||m->size<1)return {"-",""};
    return {std::to_string(m->from.steam),std::string(static_cast<const char*>(m->data),static_cast<std::size_t>(m->size))};
}
inline bool is_friend(const std::string& id) { const auto& s=steam();return s.has_friend(s.friends,identity(id).steam,4); }   // k_EFriendFlagImmediate
// Lets a player's words in, when that player is trying to reach this game; whether there is a connection, or one being made.
inline bool accept(const std::string& id) { const auto& s=steam();return s.accept(s.messages,identity(id)); }
// Whether Steam's network can be used by now, and Steam's words for it.
inline std::pair<bool,std::string> ready() {
    const auto& s=steam();
    Relays r{};
    constexpr int CURRENT=100;   // (k_ESteamNetworkingAvailability_Current)
    const bool now=s.relays(s.utils,&r)==CURRENT;
    r.what[sizeof r.what-1]=0;
    return {now,r.what};
}
// How it stands with the way to a player: Steam's number for it (1, 2: being made, 3: there, 4, 5: given up) and its words.
inline std::string way(const std::string& id) {
    const auto& s=steam();
    Connection c{};
    const int state=s.session(s.messages,identity(id),&c,nullptr);
    c.why[sizeof c.why-1]=0;
    return "connection "+std::to_string(state)+(c.why[0]?std::string(" (")+c.why+")":"");
}
}
