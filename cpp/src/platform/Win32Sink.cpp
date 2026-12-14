#include "platform/Win32Sink.h"
#if defined(_WIN32)
#ifndef WIN32_LEAN_AND_MEAN
#define WIN32_LEAN_AND_MEAN
#endif
#ifndef NOMINMAX
#define NOMINMAX
#endif
#include <windows.h>
#include <timeapi.h>
#include <cstring>
#include "platform/Input.h"
#include "game/Config.h"

namespace cs {

static Input* g_in = nullptr;
static bool   g_quit = false;
static int    g_cw = 0, g_ch = 0;   // 客户区尺寸

static LRESULT CALLBACK csWndProc(HWND hwnd, UINT msg, WPARAM wp, LPARAM lp) {
    switch (msg) {
        case WM_CLOSE:
        case WM_DESTROY:
            g_quit = true;
            PostQuitMessage(0);
            return 0;
        case WM_ERASEBKGND:
            return 1;
        case WM_KEYDOWN:
        case WM_KEYUP: {
            if (!g_in) return 0;
            const bool d = (msg == WM_KEYDOWN);
            switch (wp) {
                case 'W': g_in->set(K_W, d); break;
                case 'A': g_in->set(K_A, d); break;
                case 'S': g_in->set(K_S, d); break;
                case 'D': g_in->set(K_D, d); break;
                case VK_UP: g_in->set(K_UP, d); break;
                case VK_DOWN: g_in->set(K_DOWN, d); break;
                case VK_LEFT: g_in->set(K_LEFT, d); break;
                case VK_RIGHT: g_in->set(K_RIGHT, d); break;
                case 'J': g_in->set(K_J, d); break;
                case 'K': g_in->set(K_K, d); break;
                case 'R': g_in->set(K_R, d); break;
                case 'P': g_in->set(K_P, d); break;
                case VK_SPACE: g_in->set(K_SPACE, d); break;
                case VK_ESCAPE: g_in->set(K_ESC, d); break;
                default: break;
            }
            return 0;
        }
        case WM_MOUSEMOVE:
        case WM_LBUTTONDOWN:
        case WM_LBUTTONUP: {
            if (!g_in) return 0;
            const int mx = int(short(LOWORD(lp)));
            const int my = int(short(HIWORD(lp)));
            // 换算到 960x600 的逻辑坐标
            const float sx = g_cw > 0 ? float(SCREEN_W) / float(g_cw) : 1.f;
            const float sy = g_ch > 0 ? float(SCREEN_H) / float(g_ch) : 1.f;
            g_in->setMouse(mx * sx, my * sy, msg == WM_LBUTTONDOWN);
            return 0;
        }
        default: break;
    }
    return DefWindowProcA(hwnd, msg, wp, lp);
}

bool Win32Sink::available() { return true; }

bool Win32Sink::open(int w, int h, const char* title) {
    w_ = w; h_ = h;
    HINSTANCE inst = GetModuleHandleA(nullptr);
    WNDCLASSA wc = {};
    wc.style = CS_HREDRAW | CS_VREDRAW;
    wc.lpfnWndProc = csWndProc;
    wc.hInstance = inst;
    wc.hCursor = LoadCursorA(nullptr, (LPCSTR)IDC_ARROW);
    wc.lpszClassName = "ColdSteelWindow";
    RegisterClassA(&wc);

    // 以 1.5 倍默认尺寸开窗，保证像素清晰
    RECT rc = { 0, 0, int(w * 1.5f), int(h * 1.5f) };
    AdjustWindowRect(&rc, WS_OVERLAPPEDWINDOW, FALSE);
    HWND hwnd = CreateWindowExA(0, "ColdSteelWindow", title, WS_OVERLAPPEDWINDOW,
                                CW_USEDEFAULT, CW_USEDEFAULT,
                                rc.right - rc.left, rc.bottom - rc.top,
                                nullptr, nullptr, inst, nullptr);
    if (!hwnd) return false;

    HDC hdc = GetDC(hwnd);
    BITMAPINFO bmi = {};
    bmi.bmiHeader.biSize = sizeof(BITMAPINFOHEADER);
    bmi.bmiHeader.biWidth = w;
    bmi.bmiHeader.biHeight = -h;      // 自上而下
    bmi.bmiHeader.biPlanes = 1;
    bmi.bmiHeader.biBitCount = 32;
    bmi.bmiHeader.biCompression = BI_RGB;

    void* bits = nullptr;
    HBITMAP bmp = CreateDIBSection(hdc, &bmi, DIB_RGB_COLORS, &bits, nullptr, 0);
    HDC mem = CreateCompatibleDC(hdc);
    ReleaseDC(hwnd, hdc);
    HBITMAP old = mem && bmp ? (HBITMAP)SelectObject(mem, bmp) : nullptr;
    if (!old) {
        if (mem) DeleteDC(mem);
        if (bmp) DeleteObject(bmp);
        DestroyWindow(hwnd);
        return false;
    }

    hwnd_ = hwnd; hdc_ = mem; bmp_ = bmp; oldBmp_ = old; bits_ = bits;
    timerActive_ = timeBeginPeriod(1) == TIMERR_NOERROR;
    g_quit = false;
    return true;
}

void Win32Sink::present(const Framebuffer& fb) {
    if (!hwnd_ || !bits_) return;
    HWND hwnd = (HWND)hwnd_;
    if (IsIconic(hwnd)) return;
    RECT rc;
    GetClientRect(hwnd, &rc);
    if (rc.right <= 0 || rc.bottom <= 0) return;
    GdiFlush();
    std::memcpy(bits_, fb.data(), size_t(w_) * h_ * 4);
    if (!IsWindowVisible(hwnd)) ShowWindow(hwnd, SW_SHOW);
    HDC wdc = GetDC(hwnd);
    g_cw = rc.right; g_ch = rc.bottom;
    // 保持 16:10 比例，居中显示
    const float aspect = float(SCREEN_W) / float(SCREEN_H);
    int dw = rc.right, dh = rc.bottom;
    if (float(dw) / float(dh) > aspect) dw = int(dh * aspect);
    else dh = int(dw / aspect);
    const int ox = (rc.right - dw) / 2, oy = (rc.bottom - dh) / 2;

    SetStretchBltMode(wdc, COLORONCOLOR);
    StretchBlt(wdc, ox, oy, dw, dh, (HDC)hdc_, 0, 0, w_, h_, SRCCOPY);
    // Only clear the margins, never the visible game frame.
    if (dw < rc.right || dh < rc.bottom) {
        ExcludeClipRect(wdc, ox, oy, ox + dw, oy + dh);
        FillRect(wdc, &rc, (HBRUSH)GetStockObject(BLACK_BRUSH));
    }
    ReleaseDC(hwnd, wdc);
}

void Win32Sink::pumpEvents(Input& in) {
    g_in = &in;
    MSG msg;
    while (PeekMessageA(&msg, nullptr, 0, 0, PM_REMOVE)) {
        TranslateMessage(&msg);
        DispatchMessageA(&msg);
    }
    if (g_quit) quit_ = true;
}

void Win32Sink::close() {
    if (timerActive_) {
        timeEndPeriod(1);
        timerActive_ = false;
    }
    if (hdc_) {
        SelectObject((HDC)hdc_, (HBITMAP)oldBmp_);
        DeleteObject((HBITMAP)bmp_);
        DeleteDC((HDC)hdc_);
        hdc_ = bmp_ = oldBmp_ = bits_ = nullptr;
    }
    if (hwnd_) DestroyWindow((HWND)hwnd_);
    hwnd_ = nullptr;
}
} // namespace cs
#else
namespace cs { bool win32_sink_placeholder = false; }
#endif
