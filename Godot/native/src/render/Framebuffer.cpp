#include "render/Framebuffer.h"
#include <algorithm>
#include <cstring>

namespace cs {

Framebuffer::Framebuffer(int w, int h) : w_(w), h_(h), px_(size_t(w) * h, 0xFF000000u) {}
void Framebuffer::resize(int w, int h) { w_ = w; h_ = h; px_.assign(size_t(w) * h, 0xFF000000u); }

void Framebuffer::clear(uint32_t c) { std::fill(px_.begin(), px_.end(), c); }

void Framebuffer::fillRect(int x, int y, int w, int h, uint32_t c) {
    const int x0 = std::max(0, x), y0 = std::max(0, y);
    const int x1 = std::min(w_, x + w), y1 = std::min(h_, y + h);
    if (x0 >= x1 || y0 >= y1) return;
    for (int yy = y0; yy < y1; ++yy) {
        uint32_t* row = px_.data() + size_t(yy) * w_;
        std::fill(row + x0, row + x1, c);
    }
}

void Framebuffer::fillRectA(int x, int y, int w, int h, uint32_t c, float a) {
    if (a <= 0.001f) return;
    if (a >= 0.999f) { fillRect(x, y, w, h, c); return; }
    const int x0 = std::max(0, x), y0 = std::max(0, y);
    const int x1 = std::min(w_, x + w), y1 = std::min(h_, y + h);
    if (x0 >= x1 || y0 >= y1) return;
    const int ia = int(a * 256.f);
    const int sr = int((c >> 16) & 0xFF), sg = int((c >> 8) & 0xFF), sb = int(c & 0xFF);
    for (int yy = y0; yy < y1; ++yy) {
        uint32_t* row = px_.data() + size_t(yy) * w_;
        for (int xx = x0; xx < x1; ++xx) {
            const uint32_t d = row[xx];
            const int dr = int((d >> 16) & 0xFF), dg = int((d >> 8) & 0xFF), db = int(d & 0xFF);
            const int r = dr + (((sr - dr) * ia) >> 8);
            const int g = dg + (((sg - dg) * ia) >> 8);
            const int b = db + (((sb - db) * ia) >> 8);
            row[xx] = 0xFF000000u | (uint32_t(r) << 16) | (uint32_t(g) << 8) | uint32_t(b);
        }
    }
}

void Framebuffer::fillCircle(int cx, int cy, int r, uint32_t c) {
    if (r <= 0) { put(cx, cy, c); return; }
    const int r2 = r * r;
    for (int dy = -r; dy <= r; ++dy) {
        const int span = int(std::sqrt(float(r2 - dy * dy)));
        hline(cx - span, cy + dy, span * 2 + 1, c);
    }
}

void Framebuffer::fillCircleA(int cx, int cy, int r, uint32_t c, float a) {
    if (r <= 0 || a <= 0.001f) return;
    const int r2 = r * r;
    for (int dy = -r; dy <= r; ++dy) {
        const int span = int(std::sqrt(float(r2 - dy * dy)));
        fillRectA(cx - span, cy + dy, span * 2 + 1, 1, c, a);
    }
}

void Framebuffer::ring(int cx, int cy, int r, uint32_t c) {
    if (r <= 0) return;
    int x = r, y = 0, err = 1 - r;
    while (x >= y) {
        put(cx + x, cy + y, c); put(cx + y, cy + x, c);
        put(cx - y, cy + x, c); put(cx - x, cy + y, c);
        put(cx - x, cy - y, c); put(cx - y, cy - x, c);
        put(cx + y, cy - x, c); put(cx + x, cy - y, c);
        ++y;
        if (err < 0) err += 2 * y + 1;
        else { --x; err += 2 * (y - x) + 1; }
    }
}

void Framebuffer::hline(int x, int y, int w, uint32_t c) {
    if (y < 0 || y >= h_) return;
    const int x0 = std::max(0, x), x1 = std::min(w_, x + w);
    if (x0 >= x1) return;
    uint32_t* row = px_.data() + size_t(y) * w_;
    std::fill(row + x0, row + x1, c);
}

void Framebuffer::vline(int x, int y, int h, uint32_t c) {
    if (x < 0 || x >= w_) return;
    const int y0 = std::max(0, y), y1 = std::min(h_, y + h);
    for (int yy = y0; yy < y1; ++yy) px_[size_t(yy) * w_ + x] = c;
}

void Framebuffer::line(int x0, int y0, int x1, int y1, uint32_t c) {
    int dx = std::abs(x1 - x0), sx = x0 < x1 ? 1 : -1;
    int dy = -std::abs(y1 - y0), sy = y0 < y1 ? 1 : -1;
    int err = dx + dy;
    for (;;) {
        put(x0, y0, c);
        if (x0 == x1 && y0 == y1) break;
        const int e2 = 2 * err;
        if (e2 >= dy) { err += dy; x0 += sx; }
        if (e2 <= dx) { err += dx; y0 += sy; }
    }
}

void Framebuffer::blendPixel(int x, int y, uint32_t c, float a) {
    if (x < 0 || y < 0 || x >= w_ || y >= h_ || a <= 0.002f) return;
    uint32_t& d = px_[size_t(y) * w_ + x];
    const int ia = int(clampf(a, 0, 1) * 256.f);
    const int sr = int((c >> 16) & 0xFF), sg = int((c >> 8) & 0xFF), sb = int(c & 0xFF);
    const int dr = int((d >> 16) & 0xFF), dg = int((d >> 8) & 0xFF), db = int(d & 0xFF);
    d = 0xFF000000u | (uint32_t(dr + (((sr - dr) * ia) >> 8)) << 16)
                   | (uint32_t(dg + (((sg - dg) * ia) >> 8)) << 8)
                   |  uint32_t(db + (((sb - db) * ia) >> 8));
}

void Framebuffer::dimArea(int x, int y, int w, int h, float amount) {
    fillRectA(x, y, w, h, 0x00000000u, clampf(amount, 0, 1));
}
} // namespace cs
