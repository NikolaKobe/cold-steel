// 玩家：移动、瞄准、出招节奏、受击与成长。
#include "game/World.h"
#include "game/Combat.h"
#include "game/Player.h"
#include "core/MathUtils.h"
#include <algorithm>
#include <cmath>

namespace cs {

int unlockedMoveCount(const World& w) {
    int n = 1;
    if (w.p.level >= 3) n = 2;
    if (w.p.level >= 6) n = 3;
    if (w.p.level >= 9) n = 4;
    return n;
}

void playerTryAttack(World& w) {
    PlayerState& p = w.p;
    if (p.dead || w.swing.active || p.cooldown > 0) return;

    // 超出连招窗口就回到第一式
    if (w.time - p.lastAttack > COMBO_WINDOW) p.moveIdx = 0;

    const int maxMoves = unlockedMoveCount(w);
    int move = p.moveIdx;
    if (move >= maxMoves) move = 0;
    // 环斩/剑气有前置：等级不够就回落
    if (KATANA_MOVES[move].unlockLevel > p.level) move = 0;

    // 面向鼠标/移动方向再出刀
    startSwing(w, move);
}

void playerUpdate(World& w, float dt) {
    PlayerState& p = w.p;
    Input* in = w.in;
    if (p.dead) {
        p.deadT += dt;
        if (p.deadT > 1.1f && w.mode == GM_PLAY) w.mode = GM_OVER;
        return;
    }
    p.invuln = std::max(0.f, p.invuln - dt);
    p.hurtT = std::max(0.f, p.hurtT - dt);
    p.cooldown = std::max(0.f, p.cooldown - dt);
    p.bladeGlow += dt;

    float ix = 0, iy = 0;
    if (in) {
        if (in->down(K_D) || in->down(K_RIGHT)) ix += 1;
        if (in->down(K_A) || in->down(K_LEFT))  ix -= 1;
        if (in->down(K_S) || in->down(K_DOWN))  iy += 1;
        if (in->down(K_W) || in->down(K_UP))    iy -= 1;
    }
    const float ilen = std::sqrt(ix * ix + iy * iy);
    if (ilen > 0.01f) { ix /= ilen; iy /= ilen; }

    const float spd = p.speed * p.speedMul;
    // 出刀时脚步稍慢，制造“扎马”感
    const float moveScale = w.swing.active ? 0.45f : 1.f;
    p.vx = damp(p.vx, ix * spd * moveScale, 16.f, dt);
    p.vy = damp(p.vy, iy * spd * moveScale, 16.f, dt);

    float lx = 0, ly = 0;
    if (p.lungeT > 0) {
        const float k = clampf(p.lungeT / 0.16f, 0, 1);
        lx = p.lungeX * k;
        ly = p.lungeY * k;
        p.lungeT -= dt;
    }

    moveCircle(w, p.x, p.y, p.r, (p.vx + lx) * dt, (p.vy + ly) * dt);

    // 瞄准：优先鼠标，其次移动方向
    float targetAim = p.aim;
    if (in && in->mouseSeen()) targetAim = std::atan2(in->mouseY() - p.y, in->mouseX() - p.x);
    else if (ilen > 0.01f) targetAim = std::atan2(iy, ix);
    if (!w.swing.active) {
        const float da = wrapAngle(targetAim - p.aim);
        p.aim = wrapAngle(p.aim + clampf(da, -16.f * dt, 16.f * dt));
    }

    // 走路相位
    const float speedNow = std::sqrt(p.vx * p.vx + p.vy * p.vy);
    p.walkT += dt * (speedNow / 60.f + 0.4f);

    // 出手
    if (in) {
        if (in->pressed(K_J) || in->mouseJustPressed()) {
            if (w.mode == GM_PLAY) playerTryAttack(w);
        }
    }
}

void playerHurt(World& w, int dmg) {
    PlayerState& p = w.p;
    if (p.invuln > 0 || p.dead || w.mode != GM_PLAY) return;
    p.hp -= dmg;
    p.invuln = 1.15f;
    p.hurtT = 0.32f;
    w.shake = std::max(w.shake, 11.f);
    w.flash = std::max(w.flash, 0.45f);
    w.hitStop = std::max(w.hitStop, 0.06f);
    addFloatText(w, p.x, p.y - 30, "-" + std::to_string(dmg), 0xE2454C, 1);
    addParticles(w, p.x, p.y, 14, 0xE2454C, 150, 0.45f, 2, true);
    if (p.hp <= 0) {
        p.hp = 0;
        p.dead = true;
        p.deadT = 0;
        w.shake = 20.f;
        w.flash = 0.8f;
    }
}

void playerGainXp(World& w, float amount) {
    PlayerState& p = w.p;
    p.xp += amount;
    while (p.xp >= p.xpNeed && p.level < LEVEL_CAP) {
        p.xp -= p.xpNeed;
        ++p.level;
        p.xpNeed *= XP_GROW;
        p.hp = std::min(p.maxHp, p.hp + 1);
        w.flash = std::max(w.flash, 0.35f);
        addParticles(w, p.x, p.y, 30, 0xFFE08A, 190, 0.8f, 2, true);
        addFloatText(w, p.x, p.y - 40, "等级 " + std::to_string(p.level), 0xFFE08A, 2);
        // 每三级解锁一招
        for (int i = 0; i < MV_COUNT; ++i) {
            if (KATANA_MOVES[i].unlockLevel == p.level) {
                w.banner = std::string("解锁 · ") + KATANA_MOVES[i].name;
                w.bannerT = 2.4f;
            }
        }
    }
    if (p.level >= LEVEL_CAP) p.xp = std::min(p.xp, p.xpNeed - 1.f);
}
} // namespace cs
