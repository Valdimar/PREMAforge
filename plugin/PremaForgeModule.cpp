// PremaForgeModule.cpp - the whole native side of PREMAforge.
//
// Everything else (the hook, the renderer, the shared texture cache and the Lua API) comes from the
// nui library compiled in beside this file (plugin/nui, a copy of github.com/jintawk/nui 1.2.10,
// BSD 3-Clause, see NUI-LICENSE). build.sh turns the two into libs/_premaforge.dll.
#include <windows.h>

#include "host.hpp"

namespace {
// "name" is what nui's status() reports for this addon (15 characters at most); "version" is what
// nui.version() returns.
nui::HostConfig const kConfig {"premaforge", "0.1"};
}  // namespace

BOOL WINAPI DllMain(HINSTANCE, DWORD reason, LPVOID) {
    // host_detach() touches no Direct3D, takes no lock and waits on nothing, so it is safe here.
    if (reason == DLL_PROCESS_DETACH) nui::host_detach();
    return TRUE;
}

extern "C" __declspec(dllexport) int __cdecl luaopen__premaforge(lua_State* L) {
    return nui::host_open(L, kConfig);
}
