#define NOMINMAX
#include <windows.h>
#include <shlobj.h>
#include <wrl.h>
#include <WebView2.h>
#include <chrono>
#include <sstream>
#include <fstream>
#include <filesystem>
#include "game/World.h"
using namespace Microsoft::WRL;
using namespace cs;
namespace cs { std::string canvasScene(const World&); }

namespace {
HWND window;
ComPtr<ICoreWebView2Controller> controller;
ComPtr<ICoreWebView2> view;
World world;
Input input;
int limit, count;
bool demo;
std::filesystem::path folder;
int bestDepth=0, bestKills=0;
std::wstring wide(const std::string& text) {
    std::wstring result(text.size(),0);
    result.resize(MultiByteToWideChar(CP_UTF8,0,text.data(),int(text.size()),result.data(),int(result.size())));
    return result;
}
void fail(const wchar_t* msg) {
    if (!limit) MessageBoxW(window,msg,L"冷刃回廊",MB_ICONERROR);
    else std::fwprintf(stderr,L"%ls\n",msg);
    PostQuitMessage(2);
}
void bounds() {
    RECT r{};
    GetClientRect(window,&r);
    if(controller) controller->put_Bounds(r);
}
LRESULT CALLBACK proc(HWND h,UINT m,WPARAM a,LPARAM b) {
    if(m==WM_SIZE && controller) {
        controller->put_IsVisible(a!=SIZE_MINIMIZED);
        if(a!=SIZE_MINIMIZED) bounds();
    }
    if(m==WM_SETFOCUS && controller) controller->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
    if(m==WM_TIMER) { KillTimer(h,1); fail(L"Canvas 启动超时"); return 0; }
    if(m==WM_CLOSE) { PostQuitMessage(0); return 0; }
    return DefWindowProcW(h,m,a,b);
}
void tick(const std::wstring& msg) {
    if(msg.compare(0,5,L"error")==0) { fail(msg.c_str()); return; }
    if(limit && count>=limit) {
        PostQuitMessage(demo && limit>=60 && world.p.inventory.empty() ? 3 : 0);
        return;
    }
    unsigned mask,command;
    float x,y;
    int button;
    std::wistringstream fields(msg);
    if(!(fields>>mask>>x>>y>>button>>command)) return;
    KillTimer(window,1);
    using Clock=std::chrono::steady_clock;
    static auto last=Clock::now();
    static double acc=0;
    auto now=Clock::now();
    acc=std::min(double(FIXED_DT)*MAX_STEPS_PER_FRAME,acc+std::chrono::duration<double>(now-last).count());
    last=now;
    if(command==1 && (world.mode==GM_TITLE || world.mode==GM_WIN || world.mode==GM_OVER))
        worldStartRun(world,world.seed);
    if(command==2 && world.mode==GM_PAUSE) world.mode=GM_TITLE;
    if(command>=3 && command<=4 && world.mode==GM_ITEM_PICK) {
        world.chosenOffer=command-3;
        mask|=1u<<K_SPACE;
    }
    if(demo && count==1) {
        worldStartRun(world,world.seed);
        world.p.level=9;
    }
    if(demo && count==24) offerItems(world);
    if(demo && count==32) mask|=1u<<K_SPACE;
    if(demo && (count==40 || count==48)) mask|=1u<<K_P;
    if(demo && count>=60 && count%30==0 && count<270) {
        world.depth=(count-60)/30;
        generateFloor(world);
        for(int i=0;i<int(world.rooms.size());++i)
            if(world.rooms[i].kind==RK_BOSS) { worldOpenRoom(world,i); break; }
    }
    if(demo && count>1) { mask|=1u<<K_D; button=1; x=750; y=300; }
    for(int i=0;i<K_COUNT;++i) input.set(Key(i),(mask>>i)&1);
    if(button>=0) input.setMouse(x,y,button!=0);
    while(acc>=FIXED_DT) {
        worldUpdate(world,FIXED_DT);
        input.beginFrame();
        acc-=FIXED_DT;
    }
    if(world.mode!=GM_TITLE && (world.depth+1>bestDepth || world.runKills>bestKills)) {
        bestDepth=std::max(bestDepth,world.depth+1);
        bestKills=std::max(bestKills,world.runKills);
        if(!limit) std::ofstream(folder/L"records.txt") << bestDepth << ' ' << bestKills;
    }
    auto json=canvasScene(world);
    json.pop_back();
    json+=",\"best\":["+std::to_string(bestDepth)+","+std::to_string(bestKills)+"]}";
    if(FAILED(view->PostWebMessageAsJson(wide(json).c_str()))) fail(L"Canvas 数据传输失败");
    ++count;
}
HRESULT setup(HRESULT hr,ICoreWebView2Controller* c) {
    if(FAILED(hr)||!c) { fail(L"WebView2 窗口初始化失败"); return S_OK; }
    controller=c;
    bounds();
    c->get_CoreWebView2(&view);
    ComPtr<ICoreWebView2Settings> settings;
    view->get_Settings(&settings);
    settings->put_AreDefaultContextMenusEnabled(FALSE);
    settings->put_IsZoomControlEnabled(FALSE);
    settings->put_AreDevToolsEnabled(FALSE);
    settings->put_IsStatusBarEnabled(FALSE);
    EventRegistrationToken token{};
    view->add_WebMessageReceived(Callback<ICoreWebView2WebMessageReceivedEventHandler>(
        [](ICoreWebView2*,ICoreWebView2WebMessageReceivedEventArgs* args)->HRESULT {
            LPWSTR msg=nullptr;
            if(SUCCEEDED(args->TryGetWebMessageAsString(&msg))) { tick(msg); CoTaskMemFree(msg); }
            return S_OK;
        }).Get(),&token);
    auto res=FindResourceW(nullptr,MAKEINTRESOURCEW(101),MAKEINTRESOURCEW(10));
    if(!res) { fail(L"缺少内嵌页面"); return S_OK; }
    auto data=static_cast<const char*>(LockResource(LoadResource(nullptr,res)));
    if(FAILED(view->NavigateToString(wide(std::string(data,SizeofResource(nullptr,res))).c_str()))) fail(L"无法加载游戏页面");
    ShowWindow(window,SW_SHOW);
    c->MoveFocus(COREWEBVIEW2_MOVE_FOCUS_REASON_PROGRAMMATIC);
    return S_OK;
}
}

int runCanvas(int seed,int frames,bool autoMode) {
    if(FAILED(CoInitializeEx(nullptr,COINIT_APARTMENTTHREADED))) return 1;
    SetProcessDPIAware();
    world.in=&input;
    world.seed=seed;
    limit=frames;
    demo=autoMode && frames>0;
    wchar_t local[MAX_PATH]{};
    if(FAILED(SHGetFolderPathW(nullptr,CSIDL_LOCAL_APPDATA,nullptr,0,local))) return 1;
    folder=std::filesystem::path(local)/L"ColdSteel";
    std::error_code ec;
    std::filesystem::create_directories(folder,ec);
    std::ifstream(folder/L"records.txt") >> bestDepth >> bestKills;
    WNDCLASSW wc{};
    wc.lpfnWndProc=proc;
    wc.hInstance=GetModuleHandleW(nullptr);
    wc.lpszClassName=L"ColdSteelCanvas";
    wc.hCursor=LoadCursorW(nullptr,MAKEINTRESOURCEW(32512));
    wc.hbrBackground=(HBRUSH)GetStockObject(BLACK_BRUSH);
    RegisterClassW(&wc);
    RECT work{};
    SystemParametersInfoW(SPI_GETWORKAREA,0,&work,0);
    int width=std::min({1440,int(work.right-work.left)-60,int((work.bottom-work.top-100)*1.6)});
    RECT r{0,0,width,width*5/8};
    AdjustWindowRect(&r,WS_OVERLAPPEDWINDOW,FALSE);
    window=CreateWindowW(wc.lpszClassName,L"冷刃回廊",WS_OVERLAPPEDWINDOW,CW_USEDEFAULT,CW_USEDEFAULT,
                         r.right-r.left,r.bottom-r.top,nullptr,nullptr,wc.hInstance,nullptr);
    if(!window) return 1;
    SetTimer(window,1,20000,nullptr);
    auto hr=CreateCoreWebView2EnvironmentWithOptions(nullptr,(folder/L"WebView").c_str(),nullptr,
        Callback<ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
        [](HRESULT result,ICoreWebView2Environment* env)->HRESULT {
            if(FAILED(result)||!env||FAILED(env->CreateCoreWebView2Controller(window,
                Callback<ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(setup).Get())))
                fail(L"请安装或修复 Microsoft Edge WebView2 运行时");
            return S_OK;
        }).Get());
    if(FAILED(hr)) fail(L"请安装 Microsoft Edge WebView2 运行时");
    MSG msg{};
    while(GetMessageW(&msg,nullptr,0,0)>0) { TranslateMessage(&msg); DispatchMessageW(&msg); }
    if(controller) controller->Close();
    view.Reset();
    controller.Reset();
    DestroyWindow(window);
    CoUninitialize();
    return int(msg.wParam);
}
