// HUD：生命、金币、经验、招式、小地图、横幅与各类面板。
#include "game/World.h"
#include "view/Renderer.h"
#include "render/Framebuffer.h"
#include "render/PixelFont.h"
#include "render/Palette.h"
#include <cmath>
#include <string>
#include <cstdio>

namespace cs {

namespace {

void drawHeart(Framebuffer& fb, int x, int y, bool filled, int scale) {
    static const char* shape[6] = {
        " ## ## ",
        "#######",
        "#######",
        " ##### ",
        "  ###  ",
        "   #   ",
    };
    for (int r = 0; r < 6; ++r)
        for (int c = 0; c < 7; ++c)
            if (shape[r][c] == '#')
                fb.fillRect(x + c * scale, y + r * scale, scale, scale,
                            filled ? 0xE2454C : 0x3A2430);
    if (filled) fb.fillRect(x + 2 * scale, y + scale, scale, scale, 0xFF8A8A);
}

void drawCoin(Framebuffer& fb, int x, int y, int r) {
    fb.fillCircle(x, y, r, 0xF2C14E);
    fb.fillCircle(x, y, r - 2, 0xC79A34);
    fb.fillCircle(x, y, r - 3, 0xF2C14E);
    fb.fillRect(x - 1, y - 2, 2, 4, 0xC79A34);
}

void drawMinimap(const World& w, Framebuffer& fb) {
    const int px = SCREEN_W - 62, py = ROOM_Y + 2;
    const int cell = 8, gap = 2;
    fb.fillRectA(px - 5, py - 5, 5 * (cell + gap) + 8, 3 * (cell + gap) + 8, 0x0E0C14, 0.75f);
    for (int i = 0; i < int(w.rooms.size()); ++i) {
        const RoomNode& r = w.rooms[i];
        const int x = px + r.gx * (cell + gap);
        const int y = py + r.gy * (cell + gap);
        u32 col = 0x2A2438;
        switch (r.kind) {
            case RK_START:    col = 0x5BA7F7; break;
            case RK_TREASURE: col = 0xF2C14E; break;
            case RK_SHOP:     col = 0x7FD8A8; break;
            case RK_REST:     col = 0xA6F4FF; break;
            case RK_BOSS:     col = 0xE2454C; break;
            default:          col = r.visited ? 0x6B5F8A : 0x2A2438; break;
        }
        if (i == w.roomIndex) col = 0xFFFFFF;
        fb.fillRect(x, y, cell, cell, col);
        if (!r.visited && i != w.roomIndex) fb.fillRectA(x, y, cell, cell, 0x000000, 0.35f);
    }
}

std::string timeText(float sec) {
    const int s = int(sec);
    char buf[16];
    std::snprintf(buf, sizeof(buf), "%02d:%02d", s / 60, s % 60);
    return std::string(buf);
}

// 招式栏：四格，未解锁压暗
void drawMoves(const World& w, Framebuffer& fb) {
    const int boxW = 96, boxH = 30, gap = 7;
    const int totalW = boxW * 4 + gap * 3;
    const int x0 = SCREEN_W - totalW - 28;
    const int y0 = SCREEN_H - 58;
    const int unlocked = unlockedMoveCount(w);
    for (int i = 0; i < MV_COUNT; ++i) {
        const int x = x0 + i * (boxW + gap);
        const bool on = i < unlocked;
        const bool cur = on && (int)w.p.moveIdx == i;
        fb.fillRectA(x, y0, boxW, boxH, on ? 0x1B1826 : 0x121018, on ? 0.9f : 0.6f);
        if (cur) fb.fillRect(x, y0, boxW, 2, 0x66E0F2);
        fb.fillRectA(x, y0 + boxH - 1, boxW, 1, 0x3A3450, 0.8f);
        drawText(fb, KATANA_MOVES[i].name, x + 7, y0 + 14, on ? 0xE8E4F2 : 0x4A4460, 1, on ? 1.f : 0.7f);
        char lv[16];
        std::snprintf(lv, sizeof(lv), "Lv%d", KATANA_MOVES[i].unlockLevel);
        drawText(fb, lv, x + boxW - 24, y0 + 14, on ? 0x9A93B0 : 0x3A3450, 1, 1.f);
    }
}

void drawItemOffers(const World& w, Framebuffer& fb) {
    fb.fillRectA(0, 0, SCREEN_W, SCREEN_H, 0x05040A, 0.72f);
    drawTextCentered(fb, "二 选 一", SCREEN_W / 2, 150, 0xF2C14E, 2);
    drawTextCentered(fb, "左右选择 · J 确认", SCREEN_W / 2, 182, 0x9A93B0, 1);

    const int cardW = 300, cardH = 210, gap = 40;
    const int totalW = cardW * 2 + gap;
    const int x0 = (SCREEN_W - totalW) / 2;
    const int y0 = 220;
    for (int i = 0; i < int(w.offers.size()) && i < 2; ++i) {
        const ItemDef& it = ITEMS[w.offers[i]];
        const bool sel = (w.chosenOffer == i);
        const int x = x0 + i * (cardW + gap);
        fb.fillRect(x, y0, cardW, cardH, sel ? 0x241E33 : 0x16131F);
        if (sel) {
            fb.fillRect(x, y0, cardW, 3, it.color);
            fb.fillRect(x, y0 + cardH - 3, cardW, 3, it.color);
            fb.fillRect(x, y0, 3, cardH, it.color);
            fb.fillRect(x + cardW - 3, y0, 3, cardH, it.color);
        } else {
            fb.fillRectA(x, y0, cardW, cardH, 0x000000, 0.3f);
        }
        // 道具图标
        fb.fillCircle(x + cardW / 2, y0 + 62, 26, it.color);
        fb.fillCircle(x + cardW / 2, y0 + 62, 18, 0x0B0A10);
        fb.fillRect(x + cardW / 2 - 8, y0 + 54, 16, 16, it.color);
        drawTextCentered(fb, it.name, x + cardW / 2, y0 + 118, 0xFFFFFF, 2);
        drawTextCentered(fb, it.effect, x + cardW / 2, y0 + 146, it.color, 1);
        drawTextCentered(fb, it.flavor, x + cardW / 2, y0 + 172, 0x9A93B0, 1);
    }
}

void drawPause(const World& w, Framebuffer& fb) {
    (void)w;
    fb.fillRectA(0, 0, SCREEN_W, SCREEN_H, 0x05040A, 0.65f);
    drawTextCentered(fb, "暂 停", SCREEN_W / 2, SCREEN_H / 2 - 20, 0xE8E4F2, 3);
    drawTextCentered(fb, "P / ESC 继续", SCREEN_W / 2, SCREEN_H / 2 + 20, 0x9A93B0, 1);
}

void drawGameOver(const World& w, Framebuffer& fb, bool win) {
    fb.fillRectA(0, 0, SCREEN_W, SCREEN_H, 0x05040A, 0.78f);
    if (win) {
        drawTextCentered(fb, "登 顶", SCREEN_W / 2, 190, 0xF2C14E, 3);
        drawTextCentered(fb, "刀锋所指，再无来者。", SCREEN_W / 2, 226, 0xE8E4F2, 1);
    } else {
        drawTextCentered(fb, "刀 折", SCREEN_W / 2, 190, 0xE2454C, 3);
        drawTextCentered(fb, "回廊尽头，只剩一截断刃。", SCREEN_W / 2, 226, 0x9A93B0, 1);
    }
    char buf[128];
    const int baseY = 290;
    std::snprintf(buf, sizeof(buf), "到达层数  第 %d 层", w.depth + 1);
    drawTextCentered(fb, buf, SCREEN_W / 2, baseY, 0xE8E4F2, 1);
    std::snprintf(buf, sizeof(buf), "斩杀敌人  %d", w.runKills);
    drawTextCentered(fb, buf, SCREEN_W / 2, baseY + 26, 0xE8E4F2, 1);
    std::snprintf(buf, sizeof(buf), "最终等级  Lv.%d", w.p.level);
    drawTextCentered(fb, buf, SCREEN_W / 2, baseY + 52, 0xE8E4F2, 1);
    const std::string tt = timeText(w.runTime);
    drawTextCentered(fb, "用时 " + tt, SCREEN_W / 2, baseY + 78, 0xE8E4F2, 1);
    drawTextCentered(fb, "按 R 重来", SCREEN_W / 2, baseY + 128, 0xFFE08A, 1);
}
} // namespace

void renderTitle(World& w, Framebuffer& fb) {
    fb.clear(0x0A0810);
    // 背景：飘动的刀光
    for (int i = 0; i < 9; ++i) {
        const float t = w.time * 0.25f + i * 0.7f;
        const int y = int((std::sin(t) * 0.5f + 0.5f) * SCREEN_H);
        const int x0 = int((std::cos(t * 0.7f) * 0.5f + 0.5f) * SCREEN_W);
        for (int k = 0; k < 160; ++k) {
            const float a = 0.05f * (1.f - std::fabs(k - 80) / 80.f);
            fb.fillRectA((x0 + k * 3) % SCREEN_W, y, 2, 1, 0xA6F4FF, a);
        }
    }
    drawTextCentered(fb, "冷刃回廊", SCREEN_W / 2, 200, 0xE8E4F2, 4);
    drawTextCentered(fb, "COLD  STEEL  CORRIDOR", SCREEN_W / 2, 236, 0x66E0F2, 1);
    fb.fillRect(SCREEN_W / 2 - 130, 254, 260, 2, 0x3A3450);

    drawTextCentered(fb, "WASD 移动   ·   鼠标瞄准   ·   J 出刀", SCREEN_W / 2, 330, 0x9A93B0, 1);
    drawTextCentered(fb, "连续出刀会切换招式，每三级解锁一式", SCREEN_W / 2, 352, 0x9A93B0, 1);
    drawTextCentered(fb, "P 暂停   ·   R 重来", SCREEN_W / 2, 374, 0x5A5470, 1);

    const float pulse = 0.55f + 0.45f * std::sin(w.time * 4.f);
    drawTextCentered(fb, "按 J 开始", SCREEN_W / 2, 450, 0xFFE08A, 2, pulse);
}

void renderHud(World& w, Framebuffer& fb) {
    if (w.mode == GM_TITLE) { renderTitle(w, fb); return; }

    // 顶部层名
    {
        char buf[64];
        std::snprintf(buf, sizeof(buf), "DEPTH %02d", w.depth + 1);
        drawTextCentered(fb, buf, SCREEN_W / 2, 22, 0x8A82A0, 1);
        drawTextCentered(fb, THEMES[w.depth].name, SCREEN_W / 2, 46, 0xE8E4F2, 2);
    }

    // 生命与金币
    for (int i = 0; i < w.p.maxHp && i < 10; ++i)
        drawHeart(fb, 18 + i * 21, 14, i < w.p.hp, 2);
    drawCoin(fb, 26, 46, 6);
    drawText(fb, std::to_string(w.p.coins), 38, 51, 0xF2C14E, 1);

    // 等级与经验条
    {
        const int x = 24, y = SCREEN_H - 24, wbar = 320;
        fb.fillRectA(x, y, wbar, 10, 0x121018, 0.85f);
        const float ratio = clampf(w.p.xp / w.p.xpNeed, 0, 1);
        fb.fillRect(x, y, int(wbar * ratio), 10, 0x5BE0A0);
        fb.fillRectA(x, y, wbar, 1, 0x2A2438, 0.9f);
        char buf[32];
        std::snprintf(buf, sizeof(buf), "Lv.%d", w.p.level);
        drawText(fb, buf, x, y - 5, 0xE8E4F2, 1);
        if (w.p.level >= LEVEL_CAP)
            drawText(fb, "极意", x + 42, y - 5, 0xFFE08A, 1);
    }

    // 击杀与用时
    {
        char buf[64];
        std::snprintf(buf, sizeof(buf), "斩杀 %d", w.runKills);
        drawText(fb, buf, 24, SCREEN_H - 42, 0x9A93B0, 1);
        drawText(fb, timeText(w.runTime), 24, SCREEN_H - 60, 0x5A5470, 1);
    }

    drawMoves(w, fb);
    drawMinimap(w, fb);

    // 横幅
    if (w.bannerT > 0 && !w.banner.empty()) {
        const float a = clampf(w.bannerT, 0, 1);
        fb.fillRectA(SCREEN_W/2-190, 96, 380, 40, 0x05040A, 0.5f * a);
        drawTextCentered(fb, w.banner, SCREEN_W / 2, 122, 0xFFE08A, 2, a);
    }

    // 拾取提示
    {
        const float px = w.p.x, py = w.p.y;
        for (const auto& pk : w.pickups) {
            const float d = dist(pk.x, pk.y, px, py);
            if (d > 70) continue;
            std::string title, sub;
            u32 col = 0xFFFFFF;
            if (pk.item >= 0) {
                title = ITEMS[pk.item].name;
                sub = ITEMS[pk.item].effect;
                col = ITEMS[pk.item].color;
                if (pk.shop) sub += "   " + std::to_string(pk.price) + " 金币 · J 购买";
                else sub += "   走近拾取";
            } else if (pk.item == -2) {
                title = "宝箱"; sub = "靠近打开，两件中选一件"; col = 0xF2C14E;
            } else if (pk.item == -1) {
                title = "刀冢"; sub = "回复 1 点生命"; col = 0x7FD8A8;
            } else if (pk.item == -3) {
                title = "深渊"; sub = "走进通往下一层"; col = 0x66E0F2;
            }
            if (title.empty()) continue;
            const int bw = 250, bh = 46;
            const int bx = SCREEN_W / 2 - bw / 2, by = SCREEN_H - 150;
            fb.fillRectA(bx, by, bw, bh, 0x0E0C14, 0.85f);
            fb.fillRectA(bx, by, bw, 1, col, 0.8f);
            drawText(fb, title, bx + 12, by + 20, col, 1);
            drawText(fb, sub, bx + 12, by + 38, 0x9A93B0, 1);
            break;
        }
    }

    switch (w.mode) {
        case GM_ITEM_PICK: drawItemOffers(w, fb); break;
        case GM_PAUSE:     drawPause(w, fb); break;
        case GM_OVER:      drawGameOver(w, fb, false); break;
        case GM_WIN:       drawGameOver(w, fb, true); break;
        default: break;
    }
}
} // namespace cs
