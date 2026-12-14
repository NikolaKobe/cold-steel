#pragma once
#include <string>
#include "platform/FrameSink.h"
namespace cs {
// 无窗口后端：把每帧写成 PPM，用于在服务器上验证画面
class PpmSink : public FrameSink {
public:
    PpmSink(const std::string& prefix, int everyNFrames = 0) : prefix_(prefix), every_(everyNFrames) {}
    bool open(int w, int h, const char* title) override;
    void present(const Framebuffer& fb) override;
    int  written() const { return written_; }
private:
    std::string prefix_;
    int every_ = 0;
    int frame_ = 0;
    int written_ = 0;
};
} // namespace cs
