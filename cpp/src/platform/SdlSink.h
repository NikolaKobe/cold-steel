#pragma once
#include "platform/FrameSink.h"
namespace cs {
class Input;
#if defined(COLDSTEEL_WITH_SDL2)
// 真窗口后端：SDL2 只负责开窗/贴图/取键盘，画面仍由软件光栅器生成
class SdlSink : public FrameSink {
public:
    bool open(int w, int h, const char* title) override;
    void present(const Framebuffer& fb) override;
    void close() override;
    bool wantsQuit() const override { return quit_; }
    void pumpEvents(Input& in);
    static bool available() { return true; }
private:
    struct Impl;
    Impl* impl_ = nullptr;
    bool quit_ = false;
};
#else
class SdlSink : public FrameSink {
public:
    bool open(int, int, const char*) override { return false; }
    void present(const Framebuffer&) override {}
    void close() override {}
    void pumpEvents(Input&) {}
    static bool available() { return false; }
};
#endif
} // namespace cs
