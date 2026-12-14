#pragma once
#include "platform/FrameSink.h"
namespace cs {
class Input;
#if defined(_WIN32)
// Windows 原生窗口后端：只用系统 API，零第三方依赖
class Win32Sink : public FrameSink {
public:
    bool open(int w, int h, const char* title) override;
    void present(const Framebuffer& fb) override;
    void close() override;
    bool wantsQuit() const override { return quit_; }
    void pumpEvents(Input& in);
    static bool available();
private:
    void* hwnd_ = nullptr;
    void* hdc_ = nullptr;
    void* bmp_ = nullptr;
    void* oldBmp_ = nullptr;
    void* bits_ = nullptr;
    int   w_ = 0, h_ = 0;
    bool  quit_ = false;
    bool  timerActive_ = false;
};
#else
class Win32Sink : public FrameSink {
public:
    bool open(int, int, const char*) override { return false; }
    void present(const Framebuffer&) override {}
    void close() override {}
    void pumpEvents(Input&) {}
    static bool available() { return false; }
    bool wantsQuit() const override { return false; }
};
#endif
} // namespace cs
