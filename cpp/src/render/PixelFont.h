#pragma once
#include <cstdint>
#include <string>
#include "core/Types.h"
namespace cs {
class Framebuffer;
// 单字形：位图按行存 16 位掩码，覆盖游戏内全部中英文
struct Glyph {
    uint32_t cp;
    int8_t   w, h, ox, oy;   // oy：顶部到基线距离
    uint32_t bits[15];
};
extern const Glyph kGlyphs[];
extern const int   kGlyphCount;

const Glyph* findGlyph(uint32_t cp);
int  textWidth(const std::string& utf8, int scale = 1);
int  lineHeight(int scale = 1);
// y 为基线；返回结束 x
int  drawText(Framebuffer& fb, const std::string& utf8, int x, int y, uint32_t color, int scale = 1, float alpha = 1.f);
void drawTextCentered(Framebuffer& fb, const std::string& utf8, int cx, int y, uint32_t color, int scale = 1, float alpha = 1.f);
} // namespace cs
