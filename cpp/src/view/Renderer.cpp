// 世界绘制：地砖、墙、火把、门、敌人、武士、太刀与刀光。
#include "game/World.h"
#include "view/Renderer.h"
#include "render/Framebuffer.h"
#include "render/PixelFont.h"
#include "core/MathUtils.h"
#include <cmath>
#include <algorithm>

namespace cs {

namespace {

struct RCtx {
    Framebuffer& fb;
    int ox, oy;
    void rect(int x, int y, int w, int h, u32 c)          { fb.fillRect(int(x) + ox, int(y) + oy, w, h, c); }
    void rectA(int x, int y, int w, int h, u32 c, float a){ fb.fillRectA(int(x) + ox, int(y) + oy, w, h, c, a); }
    void circle(int x, int y, int r, u32 c)               { fb.fillCircle(int(x) + ox, int(y) + oy, r, c); }
    void circleA(int x, int y, int r, u32 c, float a)     { fb.fillCircleA(int(x) + ox, int(y) + oy, r, c, a); }
    void ring(int x, int y, int r, u32 c)                 { fb.ring(int(x) + ox, int(y) + oy, r, c); }
    void line(int x0, int y0, int x1, int y1, u32 c)      { fb.line(int(x0) + ox, int(y0) + oy, int(x1) + ox, int(y1) + oy, c); }
    void px(int x, int y, u32 c)                          { fb.blendPixel(int(x) + ox, int(y) + oy, c, 1.f); }
    void lineA(float x0, float y0, float x1, float y1, u32 c, float a) {
        const float dx = x1 - x0, dy = y1 - y0;
        const int steps = std::max(1, int(std::max(std::fabs(dx), std::fabs(dy))));
        for (int i = 0; i <= steps; ++i) {
            const float t = float(i) / steps;
            fb.blendPixel(int(x0 + dx * t) + ox, int(y0 + dy * t) + oy, c, a);
        }
    }
};

u32 bodyBlend(u32 c, float a);

float hash01(int x, int y, int s) {
    uint32_t h = uint32_t(x) * 374761393u + uint32_t(y) * 668265263u + uint32_t(s) * 2246822519u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return float(h & 0xFFFF) / 65535.f;
}

// ---------------- 地形 ----------------
void drawFloor(World& w, RCtx& rc) {
    const Theme& th = THEMES[w.depth];
    rc.rect(ROOM_X, ROOM_Y, ROOM_W, ROOM_H, th.floorB);
    const int half = TILE / 2;
    for (int ty = 0; ty < ROOM_ROWS; ++ty) {
        for (int tx = 0; tx < ROOM_COLS; ++tx) {
            for (int sy = 0; sy < 2; ++sy) {
                for (int sx = 0; sx < 2; ++sx) {
                    const int x = ROOM_X + tx * TILE + sx * half;
                    const int y = ROOM_Y + ty * TILE + sy * half;
                    const float v = hash01(tx * 2 + sx, ty * 2 + sy, 11 + w.depth);
                    const u32 c = (v > 0.55f) ? th.floorA : th.floorB;
                    rc.rect(x, y, half, half, c);
                    rc.rectA(x, y, half, 1, th.floorLine, 0.16f);
                    rc.rectA(x, y + half - 1, half, 1, 0x000000, 0.30f);
                    rc.rectA(x + half - 1, y, 1, half, 0x000000, 0.22f);
                    if (v > 0.93f) rc.rect(x + 5, y + 6, 3, 2, th.floorLine);
                    if (v < 0.06f) rc.line(x + 3, y + 4, x + 12, y + 12, th.floorLine);
                }
            }
        }
    }
}

void drawWalls(World& w, RCtx& rc) {
    const Theme& th = THEMES[w.depth];
    for (int ty = 0; ty < ROOM_ROWS; ++ty) {
        for (int tx = 0; tx < ROOM_COLS; ++tx) {
            const char c = w.tiles[ty][tx];
            if (c != '#' && c != 'D') continue;
            const int x = ROOM_X + tx * TILE, y = ROOM_Y + ty * TILE;
            if (c == 'D') {
                // 门：关着是铁栅，开着是黑洞
                rc.rect(x, y, TILE, TILE, w.doorOpen ? 0x05040A : th.wallB);
                if (w.doorOpen) {
                    rc.rectA(x, y, TILE, 4, th.accent, 0.25f);
                    rc.rectA(x, y + TILE - 4, TILE, 4, th.accent, 0.2f);
                    for (int i = 0; i < 3; ++i)
                        rc.rectA(x + 6 + i * 12, y + 10 + (i % 2) * 8, 4, 12, th.glow, 0.10f);
                } else {
                    for (int i = 0; i < 4; ++i) rc.rect(x + 5 + i * 9, y + 4, 3, TILE - 8, th.wallEdge);
                    rc.rect(x, y + TILE / 2 - 2, TILE, 4, th.wallA);
                }
                continue;
            }
            rc.rect(x, y, TILE, TILE, th.wallB);
            // 交错砖块
            for (int row = 0; row < 4; ++row) {
                const int by = y + row * 10;
                const int off = (row % 2) ? -10 : 0;
                for (int col = 0; col < 3; ++col) {
                    const int bx = x + off + col * 20;
                    const int w0 = std::max(bx, x), w1 = std::min(bx + 19, x + TILE);
                    if (w1 <= w0) continue;
                    rc.rect(w0, by + 1, w1 - w0, 8, th.wallA);
                    rc.rectA(w0, by + 1, w1 - w0, 1, th.wallEdge, 0.5f);
                }
            }
            // 顶部亮边
            const bool topEdge = (ty == 0) || (w.tiles[ty - 1][tx] != '#' && w.tiles[ty - 1][tx] != 'D');
            if (topEdge) {
                rc.rect(x, y, TILE, 3, th.wallEdge);
                rc.rectA(x, y + 3, TILE, 3, 0x000000, 0.25f);
            }
            const bool botEdge = (ty == ROOM_ROWS - 1) || (w.tiles[ty + 1][tx] != '#' && w.tiles[ty + 1][tx] != 'D');
            if (botEdge) rc.rectA(x, y + TILE - 3, TILE, 3, 0x000000, 0.35f);
        }
    }
}

void drawTorches(World& w, RCtx& rc) {
    const Theme& th = THEMES[w.depth];
    for (int ty = 0; ty < ROOM_ROWS; ++ty) {
        for (int tx = 0; tx < ROOM_COLS; ++tx) {
            if (w.tiles[ty][tx] != '#') continue;
            const bool inner = (ty + 1 < ROOM_ROWS && w.tiles[ty + 1][tx] == '.') ||
                               (tx + 1 < ROOM_COLS && w.tiles[ty][tx + 1] == '.');
            if (!inner) continue;
            // 沿墙等距排布，避免扎堆
            if (((tx + ty * 2) % 4) != 0) continue;
            const float jitter = hash01(tx, ty, 31);
            if (jitter > 0.62f) continue;
            const bool onSide = (tx + 1 < ROOM_COLS && w.tiles[ty][tx + 1] == '.');
            const int x = ROOM_X + tx * TILE + (onSide ? TILE - 4 : TILE / 2);
            const int y = ROOM_Y + ty * TILE + (onSide ? TILE / 2 : TILE - 4);
            const float pulse = 0.55f + 0.45f * std::sin(w.time * 6.f + jitter * 30.f);
            rc.circleA(x, y, 30, th.glow, 0.05f + 0.03f * pulse);
            rc.circleA(x, y, 15, th.accent, 0.07f + 0.05f * pulse);
            rc.rect(x - 2, y - 2, 4, 8, 0x1A1620);
            rc.rect(x - 3, y - 4, 6, 3, 0x3A3040);
            const int fh = 7 + int(3.f * pulse);
            rc.rect(x - 3, y - 4 - fh, 6, fh, 0xFF7A3D);
            rc.rect(x - 2, y - 4 - fh + 1, 4, fh - 3, 0xFFC46B);
            rc.rect(x - 1, y - 5 - fh + 3, 2, fh - 6, 0xFFF3D0);
        }
    }
}

// ---------------- 太刀 ----------------
u32 bladeTierColor(int tier, float flick) {
    static const u32 base[5] = { 0xE8EEF7, 0x7FD8FF, 0xA6F4FF, 0xC9A0FF, 0xFFE08A };
    return base[std::max(0, std::min(4, tier))];
}

int bladeTierOf(const World& w) {
    const int lv = w.p.level;
    if (lv >= 9) return 4;
    if (lv >= 7) return 3;
    if (lv >= 5) return 2;
    if (lv >= 3) return 1;
    return 0;
}

// 细长弧刃：手部为起点，沿 ang 方向微微上弯，刀身按等级发光
void drawKatana(RCtx& rc, float hx, float hy, float ang, float len, int tier, float glowK, bool ghost) {
    const int segs = 12;
    const float curve = len * 0.06f;
    const u32 tc = bladeTierColor(tier, glowK);
    float px[16], py[16];
    for (int i = 0; i <= segs; ++i) {
        const float t = float(i) / segs;
        const float d = len * t;
        const float bend = -curve * t * t;
        px[i] = hx + std::cos(ang) * d + std::cos(ang + PI * 0.5f) * bend;
        py[i] = hy + std::sin(ang) * d + std::sin(ang + PI * 0.5f) * bend;
    }

    if (!ghost) {
        const float glow = 0.30f + 0.55f * glowK;   // 强化等级越高，呼吸越亮
        // 外发光（宽）
        for (int i = 1; i <= segs; ++i) {
            rc.lineA(px[i - 1], py[i - 1], px[i], py[i], tc, 0.10f * glow);
            rc.lineA(px[i - 1], py[i - 1] - 1, px[i], py[i] - 1, tc, 0.12f * glow);
            rc.lineA(px[i - 1], py[i - 1] + 1, px[i], py[i] + 1, tc, 0.12f * glow);
        }
        // 光点沿刃流动
        for (int i = 1; i <= segs; i += 2) {
            const float ph = std::sin(glowK * 6.f + i * 0.9f);
            rc.circleA(px[i], py[i], 2 + int(1 + ph), tc, 0.16f * glow);
        }
        rc.circleA(px[segs], py[segs], 5, tc, 0.30f * glow);
        rc.circleA(px[segs], py[segs], 2, 0xFFFFFF, 0.55f * glow);
    }

    // 刀身：根黑、中段等级色、锋口白（三层叠出厚度）
    for (int i = 1; i <= segs; ++i) {
        const u32 body = (i <= 2) ? 0x2A2430 : (i >= segs - 1 ? 0xF8FCFF : tc);
        rc.lineA(px[i - 1], py[i - 1] - 1, px[i], py[i] - 1, body, 0.55f);
        rc.lineA(px[i - 1], py[i - 1] + 1, px[i], py[i] + 1, body, 0.55f);
        rc.line(px[i - 1], py[i - 1], px[i], py[i], body);
    }
    // 红色刀柄 + 金色护手
    const float bx = hx - std::cos(ang) * 10, by = hy - std::sin(ang) * 10;
    rc.lineA(bx, by, hx, hy, 0x8F3440, 1.f);
    rc.line(bx, by, hx, hy, 0x8F3440);
    rc.line(hx - std::cos(ang + 1.57f) * 4, hy - std::sin(ang + 1.57f) * 4,
            hx + std::cos(ang + 1.57f) * 4, hy + std::sin(ang + 1.57f) * 4, 0xF2C14E);
    rc.circleA(hx, hy, 2, 0xF2C14E, 0.9f);
}

u32 bodyBlend(u32 c, float a) { return rgba(c & 0xFFFFFF, u8(clampf(a, 0, 1) * 255)); }

// ---------------- 玩家 ----------------
void drawPlayer(World& w, RCtx& rc) {
    const PlayerState& p = w.p;
    const float flick = 0.5f + 0.5f * std::sin(p.bladeGlow * 9.f);
    const int tier = bladeTierOf(w);

    // 地面影子（扁椭圆）
    for (int i = 0; i < 3; ++i)
        rc.circleA(p.x, p.y + 12 + i, 12 - i * 3, 0x000000, 0.14f);

    if (p.dead) {
        rc.rect(int(p.x) - 12, int(p.y) + 2, 24, 7, 0x8F3440);
        rc.rect(int(p.x) - 12, int(p.y) + 2, 24, 2, 0xB45A66);
        return;
    }

    const float lean = w.swing.active ? std::sin(clampf(w.swing.t / w.swing.dur, 0, 1) * PI) * 5.f : 0.f;
    const float bx = p.x + std::cos(p.aim) * lean;
    const float by = p.y + std::sin(p.aim) * lean;
    const bool hurt = p.invuln > 0 && int(p.invuln * 16) % 2 == 0;
    const u32 cloak   = hurt ? 0xE8E8F0 : 0x3B4E85;
    const u32 cloakHi = hurt ? 0xFFFFFF : 0x5D76B8;
    const u32 skin    = hurt ? 0xFFFFFF : 0xE8B98F;
    const u32 hair    = 0x14151F;

    // 腿：走动交替，出刀时弓步
    const float walk = std::sin(p.walkT * 7.f) * 2.5f;
    const int step = w.swing.active ? 4 : 0;
    rc.rect(int(bx) - 6 - step, int(by) + 2, 5, 9 + int(walk), 0x1B2138);
    rc.rect(int(bx) + 1, int(by) + 2, 5, 9 - int(walk), 0x1B2138);
    // 木屐
    rc.rect(int(bx) - 7 - step, int(by) + 10 + int(walk), 7, 2, 0x6B4A2A);
    rc.rect(int(bx) + 1, int(by) + 10 - int(walk), 7, 2, 0x6B4A2A);

    // 身体：和服（肩宽腰窄）
    rc.rect(int(bx) - 8, int(by) - 16, 16, 5, cloakHi);   // 肩
    rc.rect(int(bx) - 7, int(by) - 12, 14, 14, cloak);    // 躯干
    rc.rect(int(bx) - 7, int(by) - 12, 3, 14, cloakHi);   // 侧光
    rc.rect(int(bx) - 7, int(by) - 3, 14, 3, 0xB04450);   // 腰带
    rc.rect(int(bx) - 2, int(by) - 3, 4, 3, 0xD8B45A);    // 带扣
    rc.rect(int(bx) - 1, int(by) - 16, 2, 14, cloakHi);   // 衣襟

    // 衣摆（随挥刀甩动）
    const int hemSwing = w.swing.active ? int(3.f * std::sin(clampf(w.swing.t / w.swing.dur, 0, 1) * PI)) : 0;
    rc.rect(int(bx) - 8 - hemSwing, int(by) + 0, 5, 4, 0x243055);
    rc.rect(int(bx) + 3 + hemSwing, int(by) + 0, 5, 4, 0x243055);

    // 头与发髻
    rc.rect(int(bx) - 5, int(by) - 26, 10, 9, skin);
    rc.rect(int(bx) - 5, int(by) - 26, 10, 3, hair);
    rc.rect(int(bx) - 6, int(by) - 24, 2, 5, hair);       // 鬓
    rc.rect(int(bx) + 4, int(by) - 24, 2, 5, hair);
    rc.rect(int(bx) - 2, int(by) - 30, 4, 4, hair);       // 发髻
    rc.rect(int(bx) - 1, int(by) - 31, 2, 2, 0x2A2430);
    // 眼睛（朝向）
    const int eyeSide = std::cos(p.aim) >= 0 ? 1 : -1;
    if (eyeSide > 0) rc.rect(int(bx) + 1, int(by) - 21, 2, 2, 0x0B0A10);
    else            rc.rect(int(bx) - 3, int(by) - 21, 2, 2, 0x0B0A10);

    // 手与刀
    float ang = p.aim;
    if (w.swing.active) {
        const Swing& s = w.swing;
        const float k = clampf(s.t / s.dur, 0, 1);
        const float e = clampf((k - 0.15f) / 0.85f, 0, 1);
        ang = s.angFrom + (s.angTo - s.angFrom) * easeOutCubic(e);
    }
    float hx = bx + std::cos(ang) * 8 + std::cos(ang + PI * 0.5f) * 5;
    float hy = by + std::sin(ang) * 8 + std::sin(ang + PI * 0.5f) * 5 - 4;
    // 手臂
    rc.line(bx + std::cos(ang + PI * 0.5f) * 3, by - 10, hx, hy, cloakHi);
    rc.circle(hx, hy, 2, skin);

    const float len = KATANA_MOVES[w.swing.active ? w.swing.move : MV_SLASH].range * p.reachMul * 0.92f;
    if (w.swing.active && w.swing.move == MV_MOON && w.swing.t < w.swing.dur * 0.5f) {
        rc.circleA(hx + std::cos(ang) * 10, hy + std::sin(ang) * 10, 5 + int(flick * 4), 0xA6F4FF, 0.45f);
    }
    drawKatana(rc, hx, hy, ang, len, tier, flick, false);

    // 刀光拖尾（三层）
    for (size_t i = 0; i < w.trail.size(); ++i) {
        const TrailPt& tp = w.trail[i];
        const float a = clampf(tp.life / 0.26f, 0, 1);
        if (i > 0) {
            const TrailPt& pp = w.trail[i - 1];
            rc.lineA(pp.x, pp.y, tp.x, tp.y, 0x8F7BFF, a * 0.45f);
            rc.lineA(pp.x, pp.y - 1, tp.x, tp.y - 1, 0x8F7BFF, a * 0.30f);
            rc.lineA(pp.x, pp.y + 1, tp.x, tp.y + 1, 0x8F7BFF, a * 0.30f);
            rc.lineA(pp.x, pp.y, tp.x, tp.y, 0x66E0F2, a * 0.55f);
        }
        rc.circleA(tp.x, tp.y, 6, 0x8F7BFF, a * 0.16f);
        rc.circleA(tp.x, tp.y, 6, 0x8F7BFF, a * 0.26f);
        rc.circleA(tp.x, tp.y, 4, 0xA6F4FF, a * 0.55f);
        rc.circleA(tp.x, tp.y, 1, 0xFFFFFF, a * 0.9f);
    }
}

// ---------------- 敌人 ----------------
void drawEnemy(World& w, RCtx& rc, const Enemy& e) {
    const float t = e.t;
    const bool hurt = e.hurtT > 0;
    if (e.dead) {
        const float a = clampf(e.dieT / 0.45f, 0, 1);
        rc.circleA(e.x, e.y, int(e.r * (0.6f + a * 0.8f)), 0xE2454C, a * 0.5f);
        return;
    }
    rc.circleA(e.x, e.y + e.r * 0.7f, int(e.r * 0.9f), 0x000000, 0.3f);

    switch (e.type) {
        case EN_WISP: {
            const float bob = std::sin(t * 3.f) * 2.f;
            const float sway = std::sin(t * 2.f) * 1.5f;
            // 尾焰
            for (int i = 0; i < 4; ++i) {
                rc.circleA(e.x + sway * (i * 0.5f), e.y + bob + e.r * 0.5f + i * 4,
                           e.r - i * 2, 0x5A4A8A, 0.35f - i * 0.07f);
            }
            rc.circle(int(e.x), int(e.y + bob), int(e.r), hurt ? 0xFFFFFF : 0x41305F);
            rc.circle(int(e.x), int(e.y + bob - 2), int(e.r * 0.72f), hurt ? 0xFFFFFF : 0x5B4680);
            // 眼与嘴
            rc.circle(int(e.x) - 4, int(e.y + bob) - 2, 2, 0xFF8FA0);
            rc.circle(int(e.x) + 4, int(e.y + bob) - 2, 2, 0xFF8FA0);
            rc.rect(int(e.x) - 2, int(e.y + bob) + 4, 5, 2, 0x1A1424);
            break;
        }
        case EN_CHARGER: {
            const bool wind = e.stateT < 1.5f && e.stateT > 1.0f;
            const u32 col = hurt ? 0xFFFFFF : (wind ? 0x8A2B33 : 0x5A2A3A);
            rc.circle(int(e.x), int(e.y), int(e.r), col);
            rc.rect(int(e.x) - e.r, int(e.y) - 4, e.r * 2, 3, hurt ? 0xFFFFFF : 0x8F3440);
            // 角
            rc.line(e.x - 6, e.y - e.r + 2, e.x - 10, e.y - e.r - 6, 0xF0E6D2);
            rc.line(e.x + 6, e.y - e.r + 2, e.x + 10, e.y - e.r - 6, 0xF0E6D2);
            rc.rect(int(e.x) - 5, int(e.y) - 2, 3, 3, wind ? 0xFFC46B : 0xE2454C);
            rc.rect(int(e.x) + 2, int(e.y) - 2, 3, 3, wind ? 0xFFC46B : 0xE2454C);
            if (wind) rc.circleA(e.x, e.y, e.r + 6 + int(std::sin(t * 20) * 2), 0xE2454C, 0.18f);
            break;
        }
        case EN_CASTER: {
            const float bob = std::sin(t * 2.f) * 2.f;
            rc.rect(int(e.x) - e.r, int(e.y - e.r * 0.5f + bob), e.r * 2, int(e.r * 1.6f),
                    hurt ? 0xFFFFFF : 0x243B52);
            rc.circle(int(e.x), int(e.y - e.r * 0.6f + bob), int(e.r * 0.75f), hurt ? 0xFFFFFF : 0x2F4A66);
            rc.rect(int(e.x) - 3, int(e.y - e.r * 0.8f + bob), 2, 2, 0x8FC8FF);
            rc.rect(int(e.x) + 1, int(e.y - e.r * 0.8f + bob), 2, 2, 0x8FC8FF);
            // 法球
            rc.circleA(e.x + 12, e.y - 2 + bob, 4, 0x8FC8FF, 0.55f + 0.3f * std::sin(t * 8));
            break;
        }
        default: {
            // 守卫：巨型武士
            const float ratio = float(e.hp) / float(e.maxHp);
            const u32 armour = hurt ? 0xFFFFFF : 0x3B2A46;
            const u32 trim = hurt ? 0xFFFFFF : 0x9A3A46;
            rc.circleA(e.x, e.y + e.r * 0.8f, int(e.r), 0x000000, 0.35f);
            rc.rect(int(e.x) - e.r, int(e.y) - e.r, e.r * 2, int(e.r * 1.8f), armour);
            rc.rect(int(e.x) - e.r, int(e.y) - e.r, e.r * 2, 4, 0x5B4A7C);
            rc.rect(int(e.x) - e.r / 2, int(e.y) - 4, e.r, 6, trim);
            // 头与面甲
            rc.rect(int(e.x) - 12, int(e.y) - e.r - 16, 24, 18, armour);
            rc.rect(int(e.x) - 9, int(e.y) - e.r - 10, 18, 5, 0x120E18);
            rc.rect(int(e.x) - 8, int(e.y) - e.r - 9, 5, 3, 0xE2454C);
            rc.rect(int(e.x) + 3, int(e.y) - e.r - 9, 5, 3, 0xE2454C);
            // 巨刀
            const float ang = std::atan2(w.p.y - e.y, w.p.x - e.x);
            rc.line(e.x + std::cos(ang) * 8, e.y + std::sin(ang) * 8,
                    e.x + std::cos(ang) * 54, e.y + std::sin(ang) * 54, 0xD8D2E4);
            rc.line(e.x + std::cos(ang) * 8, e.y + std::sin(ang) * 8,
                    e.x + std::cos(ang) * 54, e.y + std::sin(ang) * 54, rgba(0xE2454C, 90));
            if (ratio < 0.4f) rc.circleA(e.x, e.y - e.r, int(e.r * 1.4f), 0xE2454C, 0.10f);
            break;
        }
    }

    // 小血条
    if (e.type != EN_BOSS && e.hp < e.maxHp) {
        const int bw = e.r * 2;
        rc.rect(int(e.x) - bw / 2, int(e.y) - e.r - 8, bw, 3, 0x1B1826);
        rc.rect(int(e.x) - bw / 2, int(e.y) - e.r - 8, int(bw * float(e.hp) / e.maxHp), 3, 0xE2454C);
    }
}

// ---------------- 剑气 ----------------
void drawWave(RCtx& rc, const Wave& wv) {
    const float pulse = 0.7f + 0.3f * std::sin(wv.t * 34.f);
    // 残影
    for (int g = 3; g >= 1; --g) {
        const float gx = wv.x - wv.vx * 0.010f * g;
        const float gy = wv.y - wv.vy * 0.010f * g;
        for (float a = -0.95f; a <= 0.95f; a += 0.1f) {
            const float ang = wv.ang + PI * 0.5f + a;
            const float rr = 30.f * std::cos(a * 0.8f);
            rc.circleA(gx + std::cos(ang) * rr, gy + std::sin(ang) * rr, 2,
                       0x66E0F2, 0.07f * (4 - g) / 3.f);
        }
    }
    // 月牙：外紫 + 内白，中间厚、两端尖
    for (float a = -0.95f; a <= 0.95f; a += 0.045f) {
        const float ang = wv.ang + PI * 0.5f + a;
        const float edge = 1.f - std::fabs(a) / 0.95f;       // 中间 1，两端 0
        const float rr = 32.f * std::cos(a * 0.8f);
        const float x = wv.x + std::cos(ang) * rr;
        const float y = wv.y + std::sin(ang) * rr;
        rc.circleA(x, y, 2 + int(edge * 3), 0x8F7BFF, 0.16f * edge * pulse);
        rc.circleA(x, y, 1 + int(edge * 2), 0x8FE8FF, 0.55f * edge * pulse);
        if (edge > 0.55f) rc.circleA(x, y, 1, 0xFFFFFF, 0.9f * (edge - 0.4f) * pulse);
    }
    // 光核
    rc.circleA(wv.x, wv.y, 14, 0xA6F4FF, 0.14f * pulse);
    rc.circleA(wv.x, wv.y, 3, 0xFFFFFF, 0.4f * pulse);
    // 火星
    for (int i = 0; i < 5; ++i) {
        const float a = wv.t * 11.f + i * 1.4f;
        rc.circleA(wv.x + std::cos(a) * (30 + i * 3), wv.y + std::sin(a) * (30 + i * 3), 1,
                   0xA6F4FF, 0.30f);
    }
}

// ---------------- 拾取 ----------------
void drawPickups(World& w, RCtx& rc) {
    for (const auto& pk : w.pickups) {
        const float bob = std::sin(pk.t * 3.f) * 3.f;
        if (pk.item == -3) {
            rc.circleA(pk.x, pk.y + bob, 22, 0x66E0F2, 0.18f);
            rc.circle(pk.x, pk.y + bob, 14, 0x66E0F2);
            rc.circle(pk.x, pk.y + bob, 8, 0x0B0A10);
            continue;
        }
        if (pk.item == -2) {
            rc.rect(int(pk.x) - 14, int(pk.y) - 10 + int(bob), 28, 18, 0x6B4A2A);
            rc.rect(int(pk.x) - 14, int(pk.y) - 10 + int(bob), 28, 5, 0x8A6234);
            rc.rect(int(pk.x) - 3, int(pk.y) - 12 + int(bob), 6, 20, 0xF2C14E);
            rc.circleA(pk.x, pk.y + bob, 26, 0xF2C14E, 0.10f);
            continue;
        }
        if (pk.item == -1) {
            // 刀冢：插在地上的刀
            rc.rectA(pk.x - 2, pk.y - 26, 4, 34, 0xD8D2E4, 0.9f);
            rc.rectA(pk.x - 8, pk.y - 4, 16, 3, 0x8A6234, 0.9f);
            rc.circleA(pk.x, pk.y, 24, 0x7FD8A8, 0.12f);
            continue;
        }
        const u32 col = ITEMS[pk.item].color;
        rc.circleA(pk.x, pk.y + bob, 20, col, 0.12f);
        rc.rect(int(pk.x) - 7, int(pk.y) - 7 + int(bob), 14, 14, col);
        rc.rect(int(pk.x) - 7, int(pk.y) - 7 + int(bob), 14, 3, 0xFFFFFF);
        rc.rect(int(pk.x) - 3, int(pk.y) - 3 + int(bob), 6, 6, 0x0B0A10);
        if (pk.shop) {
            // 价签
            rc.rect(int(pk.x) - 12, int(pk.y) + 14, 24, 12, 0x1B1826);
            rc.rect(int(pk.x) - 11, int(pk.y) + 15, 22, 10, 0x2A2438);
        }
    }
}

} // namespace

void renderFrame(World& w, Framebuffer& fb) {
    // 背景：房间外的石壁与虚空
    fb.clear(0x08070C);
    const Theme& th = THEMES[w.depth];
    fb.fillRect(0, 0, SCREEN_W, SCREEN_H, 0x0A0810);

    const int shakeX = int(w.shake * std::sin(w.time * 71.f));
    const int shakeY = int(w.shake * std::cos(w.time * 63.f));
    RCtx rc{fb, shakeX, shakeY};

    // 房间嵌在石壁里：外围一圈更暗的岩体
    rc.rect(ROOM_X - 26, ROOM_Y - 26, ROOM_W + 52, ROOM_H + 52, th.wallB);
    rc.rect(ROOM_X - 14, ROOM_Y - 14, ROOM_W + 28, ROOM_H + 28, th.wallA);
    drawFloor(w, rc);
    drawWalls(w, rc);
    drawTorches(w, rc);
    drawPickups(w, rc);
    for (const auto& a : w.arcs) {
        const float k = clampf(a.life / a.maxLife, 0, 1);
        const float half = a.arc;
        for (float t = -half; t <= half; t += 0.05f) {
            const float ang = a.ang + t;
            const float rr = a.range * (0.85f + 0.15f * (1 - k));
            rc.circleA(a.x + std::cos(ang) * rr, a.y + std::sin(ang) * rr, 2, a.color, k * 0.5f);
        }
    }
    for (const auto& e : w.enemies) drawEnemy(w, rc, e);
    for (const auto& b : w.bullets) {
        rc.circleA(b.x, b.y, int(b.r) + 3, b.color, 0.25f);
        rc.circle(b.x, b.y, int(b.r), b.color & 0xFFFFFF);
    }
    for (const auto& wv : w.waves) drawWave(rc, wv);
    drawPlayer(w, rc);

    // 粒子
    for (const auto& p : w.parts) {
        const float a = clampf(p.life / p.maxLife, 0, 1);
        if (p.glow) rc.circleA(p.x, p.y, int(p.size) + 1, p.color, a * 0.35f);
        rc.rectA(int(p.x), int(p.y), std::max(1, int(p.size)), std::max(1, int(p.size)), p.color, a);
    }
    // 飘字
    for (const auto& t : w.texts) {
        const float a = clampf(t.life / 0.9f, 0, 1);
        rc.fb.blendPixel(0, 0, 0, 0);
        drawText(fb, t.text, int(t.x + shakeX) - textWidth(t.text, t.scale) / 2, int(t.y + shakeY), t.color, t.scale, a);
    }

    // 暗角
    for (int i = 0; i < 46; ++i) {
        const float a = 0.22f * (1.f - float(i) / 46.f);
        fb.fillRectA(0, i, SCREEN_W, 1, 0x000000, a);
        fb.fillRectA(0, SCREEN_H - 1 - i, SCREEN_W, 1, 0x000000, a);
        fb.fillRectA(i, 0, 1, SCREEN_H, 0x000000, a * 0.8f);
        fb.fillRectA(SCREEN_W - 1 - i, 0, 1, SCREEN_H, 0x000000, a * 0.8f);
    }
    if (w.flash > 0.01f) fb.fillRectA(0, 0, SCREEN_W, SCREEN_H, 0x8A1F2A, clampf(w.flash * 0.22f, 0, 0.32f));
}
} // namespace cs
