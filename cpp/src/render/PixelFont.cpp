#include "render/PixelFont.h"
#include "render/Framebuffer.h"
#include <algorithm>

namespace cs {

const Glyph* findGlyph(uint32_t cp) {
    int lo = 0, hi = kGlyphCount - 1;
    while (lo <= hi) {
        const int mid = (lo + hi) / 2;
        if (kGlyphs[mid].cp == cp) return &kGlyphs[mid];
        if (kGlyphs[mid].cp < cp) lo = mid + 1; else hi = mid - 1;
    }
    return nullptr;
}

int lineHeight(int scale) { return 16 * scale; }

int textWidth(const std::string& s, int scale) {
    int total = 0;
    for (size_t i = 0; i < s.size();) {
        uint32_t cp = uint8_t(s[i]);
        int adv = 1;
        if (cp < 0x80) { ++i; }
        else if ((cp >> 5) == 0x6 && i + 1 < s.size()) { cp = ((cp & 0x1F) << 6) | (uint8_t(s[i + 1]) & 0x3F); i += 2; }
        else if ((cp >> 4) == 0xE && i + 2 < s.size()) { cp = ((cp & 0x0F) << 12) | ((uint8_t(s[i + 1]) & 0x3F) << 6) | (uint8_t(s[i + 2]) & 0x3F); i += 3; }
        else if ((cp >> 3) == 0x1E && i + 3 < s.size()) { cp = ((cp & 0x07) << 18) | ((uint8_t(s[i + 1]) & 0x3F) << 12) | ((uint8_t(s[i + 2]) & 0x3F) << 6) | (uint8_t(s[i + 3]) & 0x3F); i += 4; }
        else { cp = '?'; ++i; }
        if (cp == '\n') { continue; }
        const Glyph* g = findGlyph(cp);
        adv = g ? std::max<int>(g->w, 3) + 1 : 4;
        total += adv * scale;
    }
    return total;
}

int drawText(Framebuffer& fb, const std::string& s, int x, int baseline, uint32_t color, int scale, float alpha) {
    int pen = x;
    for (size_t i = 0; i < s.size();) {
        uint32_t cp = uint8_t(s[i]);
        if (cp < 0x80) { ++i; }
        else if ((cp >> 5) == 0x6 && i + 1 < s.size()) { cp = ((cp & 0x1F) << 6) | (uint8_t(s[i + 1]) & 0x3F); i += 2; }
        else if ((cp >> 4) == 0xE && i + 2 < s.size()) { cp = ((cp & 0x0F) << 12) | ((uint8_t(s[i + 1]) & 0x3F) << 6) | (uint8_t(s[i + 2]) & 0x3F); i += 3; }
        else if ((cp >> 3) == 0x1E && i + 3 < s.size()) { cp = ((cp & 0x07) << 18) | ((uint8_t(s[i + 1]) & 0x3F) << 12) | ((uint8_t(s[i + 2]) & 0x3F) << 6) | (uint8_t(s[i + 3]) & 0x3F); i += 4; }
        else { cp = '?'; ++i; }
        if (cp == '\n') continue;
        const Glyph* g = findGlyph(cp);
        if (!g) { pen += 4 * scale; continue; }
        const int gx = pen + g->ox * scale;
        const int gy = baseline - g->oy * scale;
        for (int row = 0; row < g->h; ++row) {
            const uint32_t bits = g->bits[row];
            if (!bits) continue;
            for (int col = 0; col < g->w; ++col) {
                if (!(bits & (1u << col))) continue;
                if (scale == 1) fb.blendPixel(gx + col, gy + row, color, alpha);
                else fb.fillRectA(gx + col * scale, gy + row * scale, scale, scale, color, alpha);
            }
        }
        pen += (std::max<int>(g->w, 3) + 1) * scale;
    }
    return pen;
}

void drawTextCentered(Framebuffer& fb, const std::string& s, int cx, int y, uint32_t color, int scale, float alpha) {
    drawText(fb, s, cx - textWidth(s, scale) / 2, y, color, scale, alpha);
}
} // namespace cs
