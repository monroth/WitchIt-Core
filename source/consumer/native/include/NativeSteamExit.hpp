#pragma once
// The game sometimes crashes as it closes (TODO 98: on the host under Proton, a read of 0xbeef on the game's Steam
// thread; 25 dumps, research/crash-on-close-98.md). The game's own Steam plugin, SteamGeneral, shuts the Steam API
// down in its ShutdownModule with no condition - while the online subsystem's Steam thread is still running its
// callbacks. The engine's SteamShared handle shuts Steam down anyway, after that thread has stopped. So SteamGeneral's
// call is taken out: its ShutdownModule frees its helper and returns. Found by its exact code shape and checked to jump
// to the delay-loaded SteamAPI_Shutdown; any other shape (a game update) leaves the game as it is.
#include <windows.h>
#include <delayimp.h>
#include <cstdint>
#include <cstring>
#include "NativeModPaks.hpp"
namespace witchit::steam_exit {
// The address of the image's delay-load slot of a function of a DLL, or null.
inline std::uint8_t* delay_slot(const char* dll,const char* function) noexcept {
    auto* base=reinterpret_cast<std::uint8_t*>(GetModuleHandleW(nullptr));
    auto* nt=reinterpret_cast<IMAGE_NT_HEADERS*>(base+reinterpret_cast<IMAGE_DOS_HEADER*>(base)->e_lfanew);
    const auto& dir=nt->OptionalHeader.DataDirectory[IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT];
    if(!dir.VirtualAddress)return nullptr;
    for(auto* d=reinterpret_cast<ImgDelayDescr*>(base+dir.VirtualAddress);d->rvaDLLName;++d){
        if(_stricmp(reinterpret_cast<const char*>(base+d->rvaDLLName),dll)!=0)continue;
        auto* names=reinterpret_cast<IMAGE_THUNK_DATA*>(base+d->rvaINT);
        auto* slots=reinterpret_cast<std::uint8_t*>(base+d->rvaIAT);
        for(std::size_t i=0;names[i].u1.AddressOfData;++i){
            if(IMAGE_SNAP_BY_ORDINAL(names[i].u1.Ordinal))continue;
            auto* by=reinterpret_cast<IMAGE_IMPORT_BY_NAME*>(base+names[i].u1.AddressOfData);
            if(std::strcmp(reinterpret_cast<const char*>(by->Name),function)==0)return slots+i*sizeof(void*);
        }
    }
    return nullptr;
}
// Takes the call out; returns why not, or null.
inline const char* keep_steam_for_its_thread() noexcept {
    // sub rsp,28; mov rcx,[helper]; test rcx,rcx; je +15; mov rax,[rcx]; mov edx,1; call [rax];
    // mov qword [helper],0; add rsp,28; jmp [SteamAPI_Shutdown]
    const auto code=mod_paks::find({0x48,0x83,0xEC,0x28, 0x48,0x8B,0x0D,-1,-1,-1,-1, 0x48,0x85,0xC9, 0x74,0x15,
        0x48,0x8B,0x01, 0xBA,0x01,0x00,0x00,0x00, 0xFF,0x10, 0x48,0xC7,0x05,-1,-1,-1,-1,0x00,0x00,0x00,0x00,
        0x48,0x83,0xC4,0x28, 0x48,0xFF,0x25,-1,-1,-1,-1});
    if(code.count!=1)return "SteamGeneral's shutdown not found in its known shape";
    std::uint8_t* jump=code.at+41;
    std::uint8_t* slot=delay_slot("steam_api64.dll","SteamAPI_Shutdown");
    if(!slot||mod_paks::relative(jump,3,7)!=slot)return "SteamGeneral's shutdown does not end in SteamAPI_Shutdown";
    const std::uint8_t ret[7]={0xC3,0xCC,0xCC,0xCC,0xCC,0xCC,0xCC};
    return mod_paks::write(jump,ret,sizeof ret)?nullptr:"its code could not be written";
}
}
