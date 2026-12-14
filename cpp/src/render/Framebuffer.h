#pragma once
#include <vector>
#include "core/Types.h"

namespace cs {
// 软件光栅化帧缓冲：像素游戏的全部绘制都是矩形/圆/线，
// 因此不需要任何图形库，一块 ARGB 内存即可。
class Framebuffer {
public:
    Framebuffer(int w, int h);
    void resize(int w, int h);
    int width()  const { return w_; }
    int height() const { return h_; }
    const uint32_t* data() const { return px_.data(); }
    uint32_t* data() { return px_.data(); }

    void clear(uint32_t c);
    void fillRect(int x, int y, int w, int h, uint32_t c);
    void fillRectA(int x, int y, int w, int h, uint32_t c, float a);
    void fillCircle(int cx, int cy, int r, uint32_t c);
    void fillCircleA(int cx, int cy, int r, uint32_t c, float a);
    void ring(int cx, int cy, int r, uint32_t c);
    void hline(int x, int y, int w, uint32_t c);
    void vline(int x, int y, int h, uint32_t c);
    void line(int x0, int y0, int x1, int y1, uint32_t c);
    void blendPixel(int x, int y, uint32_t c, float a);
    void dimArea(int x, int y, int w, int h, float amount);      // 压暗（遮罩）
private:
    void put(int x, int y, uint32_t c) { if (x >= 0 && y >= 0 && x < w_ && y < h_) px_[y * w_ + x] = c; }
    int w_, h_;
    std::vector<uint32_t> px_;
};
} // namespace cs
