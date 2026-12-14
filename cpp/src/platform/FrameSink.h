#pragma once
#include "render/Framebuffer.h"
namespace cs {
// 输出后端：窗口(SDL2) / 帧序列(PPM) / 空跑
class FrameSink {
public:
    virtual ~FrameSink() = default;
    virtual bool open(int w, int h, const char* title) = 0;
    virtual void present(const Framebuffer& fb) = 0;
    virtual void close() {}
    virtual bool wantsQuit() const { return false; }
};
} // namespace cs
