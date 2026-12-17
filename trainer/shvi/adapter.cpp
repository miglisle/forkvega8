#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stdint.h>
#include <string>
#include <fstream>
struct TitleInfo {uint32_t size, version; void* base; uint64_t bytes; const wchar_t* path;};
static_assert(sizeof(TitleInfo)==32);
extern "C" __declspec(dllexport) int victory_on_title_mapped(const TitleInfo* info) noexcept {
    if(!info || info->size<32 || info->version!=1 || !info->base || !info->path) return 1;
    try {
        std::wstring root(info->path);
        auto slash=root.find_last_of(L"\\/");
        if(slash==std::wstring::npos) return 2;
        root.resize(slash+1);
        root+=L"shvi\\";
        std::ofstream log((root+L"kerosene-loader.log").c_str(),std::ios::app);
        if(GetModuleHandleW(L"ViceHook.dll")) {log<<"ViceHook already present\n"; return 0;}
        auto dll=root+L"ViceHook.dll";
        HMODULE h=LoadLibraryExW(dll.c_str(),nullptr,LOAD_LIBRARY_SEARCH_DLL_LOAD_DIR|LOAD_LIBRARY_SEARCH_DEFAULT_DIRS);
        DWORD error=h?0:GetLastError();
        log<<"ViceHook load result (0 = loaded): "<<error<<"\n";
        return h?0:3;
    } catch(...) {return 4;}
}
