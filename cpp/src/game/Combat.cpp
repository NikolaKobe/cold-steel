// 出招、判定、剑气与弹幕：战斗的全部算法都在这个文件。
#include "game/World.h"
#include "game/Combat.h"
#include "core/MathUtils.h"
#include <algorithm>
#include <cmath>
#include <string>

namespace cs {

static float swingAngleAt(const Swing& s, float t) {
    const float k = clampf(t / s.dur, 0, 1);
    // 起手先往后拉 15%，然后 easeOut 抽出，收势变慢
    const float e = clampf((k - 0.15f) / 0.85f, 0, 1);
    const float eased = easeOutCubic(e);
    return lerpf(s.angFrom, s.angTo, eased);
}

void bladeTip(const World& w, float& outX, float& outY, float& outAng) {
    const MoveDef& m = KATANA_MOVES[w.swing.move];
    const float ang = w.swing.active ? swingAngleAt(w.swing, w.swing.t) : w.p.aim;
    const float len = m.range * w.p.reachMul * 0.92f;
    outAng = ang;
    outX = w.p.x + std::cos(ang) * len;
    outY = w.p.y + std::sin(ang) * len;
}

void startSwing(World& w, int move) {
    const MoveDef& m = KATANA_MOVES[move];
    w.swing.active = true;
    w.swing.move = move;
    w.swing.t = 0;
    w.swing.dur = m.swingTime;
    w.swing.baseAng = w.p.aim;
    const float half = m.arcDeg * PI / 360.f;
    w.swing.angFrom = w.p.aim - half - 0.28f;
    w.swing.angTo   = w.p.aim + half;
    w.swing.firedWave = false;
    w.swing.hitCount = 0;
    w.swing.hitIds.clear();
    w.p.cooldown = m.cd / w.p.swiftMul;
    w.p.lastAttack = w.time;
    w.p.moveIdx = (move + 1) % MV_COUNT;

    // 前冲位移：短促、立刻衰减，避免“飘”
    if (m.lunge > 0) {
        const float dur = 0.16f;
        w.p.lungeT = dur;
        w.p.lungeX = std::cos(w.p.aim) * m.lunge / dur;
        w.p.lungeY = std::sin(w.p.aim) * m.lunge / dur;
    }
    addArc(w, w.p.x, w.p.y, w.p.aim, half * 2, m.range * w.p.reachMul,
           0.22f, 0x66E0F2, 3.f);
}

void updateSwing(World& w, float dt) {
    if (!w.swing.active) return;
    const MoveDef& m = KATANA_MOVES[w.swing.move];
    const float prevAng = swingAngleAt(w.swing, w.swing.t);
    w.swing.t += dt;
    const float curAng = swingAngleAt(w.swing, w.swing.t);

    // 刀尖拖尾
    const float len = m.range * w.p.reachMul * 0.92f;
    for (int i = 0; i < 2; ++i) {
        const float a = lerpf(prevAng, curAng, i * 0.5f);
        TrailPt tp;
        tp.x = w.p.x + std::cos(a) * len;
        tp.y = w.p.y + std::sin(a) * len;
        tp.life = 0.26f;
        w.trail.push_back(tp);
    }
    w.p.swingK = clampf(w.swing.t / w.swing.dur, 0, 1);

    // 扫掠命中：只判定这两帧之间扫过的扇区
    const float x0 = w.p.x, y0 = w.p.y;
    const float reach = m.range * w.p.reachMul;
    for (int i = 0; i < int(w.enemies.size()); ++i) {
        Enemy& e = w.enemies[i];
        if (e.dead) continue;
        bool already = false;
        for (int id : w.swing.hitIds) if (id == e.id) { already = true; break; }
        if (already) continue;
        const float d = dist(e.x, e.y, x0, y0);
        if (d > reach + e.r) continue;
        const float ea = std::atan2(e.y - y0, e.x - x0);
        float rel = wrapAngle(ea - prevAng);
        if (rel < 0) rel += 2 * PI;
        const float span = std::fabs(wrapAngle(curAng - prevAng)) + 0.06f;
        if (rel > span) continue;

        const bool crit = w.rng.chance(w.p.critChance);
        const float dmg = m.dmg * w.p.dmgMul * (crit ? 1.7f : 1.f);
        const float kx = std::cos(ea) * m.kb, ky = std::sin(ea) * m.kb;
        damageEnemy(w, i, dmg, kx, ky, crit);
        w.swing.hitIds.push_back(e.id);
        ++w.swing.hitCount;
        if (w.p.lifesteal > 0 && w.p.hp < w.p.maxHp && w.rng.chance(w.p.lifesteal)) {
            w.p.hp += 1;
            addFloatText(w, w.p.x, w.p.y - 30, "吸取", 0xE2454C, 1);
        }
    }

    // 剑气招式的蓄力放出
    if (m.wave && !w.swing.firedWave && w.swing.t >= w.swing.dur * 0.42f) {
        w.swing.firedWave = true;
        fireSwordWave(w);
        w.shake = std::max(w.shake, 7.f);
    }

    if (w.swing.t >= w.swing.dur) {
        w.swing.active = false;
        w.p.swingK = 0;
    }
}

void fireSwordWave(World& w) {
    const MoveDef& m = KATANA_MOVES[MV_MOON];
    auto makeWave = [&](float off) {
        Wave wv;
        wv.ang = w.p.aim + off;
        wv.x = w.p.x + std::cos(wv.ang) * 20;
        wv.y = w.p.y + std::sin(wv.ang) * 20;
        wv.vx = std::cos(wv.ang) * WAVE_SPEED;
        wv.vy = std::sin(wv.ang) * WAVE_SPEED;
        wv.dmg = m.dmg * w.p.dmgMul * WAVE_DMG_MUL;
        wv.pierce = 99;
        wv.scale = 1.f;
        w.waves.push_back(wv);
    };
    makeWave(0.f);
    for (int i = 0; i < w.p.extraWaves; ++i) {
        const float sign = (i % 2 == 0) ? 1.f : -1.f;
        makeWave(sign * 0.17f * float(1 + i / 2));
    }
    addParticles(w, w.p.x + std::cos(w.p.aim) * 24, w.p.y + std::sin(w.p.aim) * 24,
                18, 0xA6F4FF, 180, 0.45f, 2, true);
}

void updateWaves(World& w, float dt) {
    for (auto& wv : w.waves) {
        if (wv.dead) continue;
        wv.t += dt;
        wv.life -= dt;
        wv.x += wv.vx * dt;
        wv.y += wv.vy * dt;
        if (wv.life <= 0) { wv.dead = true; continue; }

        // 沿途拖尾
        if (int(w.time * 60) % 2 == 0)
            addParticles(w, wv.x, wv.y, 1, 0xA6F4FF, 40, 0.35f, 2, true);

        // 撞墙炸开
        if (solidAtPoint(w, wv.x, wv.y)) {
            wv.dead = true;
            addParticles(w, wv.x, wv.y, 16, 0xA6F4FF, 150, 0.4f, 2, true);
            continue;
        }
        // 削弹幕
        for (auto& b : w.bullets) {
            if (b.dead) continue;
            if (dist(b.x, b.y, wv.x, wv.y) < 26) {
                b.dead = true;
                addParticles(w, b.x, b.y, 6, 0x66E0F2, 90, 0.3f, 2, true);
            }
        }
        // 穿透伤害
        for (int i = 0; i < int(w.enemies.size()); ++i) {
            Enemy& e = w.enemies[i];
            if (e.dead) continue;
            if (dist(e.x, e.y, wv.x, wv.y) < 26 + e.r) {
                damageEnemy(w, i, wv.dmg, wv.vx * 0.35f, wv.vy * 0.35f, false);
            }
        }
    }
    w.waves.erase(std::remove_if(w.waves.begin(), w.waves.end(),
                  [](const Wave& x) { return x.dead; }), w.waves.end());
}

void damageEnemy(World& w, int idx, float dmg, float kbx, float kby, bool crit) {
    if (idx < 0 || idx >= int(w.enemies.size())) return;
    Enemy& e = w.enemies[idx];
    if (e.dead) return;
    const int amount = int(std::round(dmg));
    e.hp -= amount;
    e.hurtT = 0.14f;
    const float mass = (e.type == EN_BOSS) ? 0.12f : 1.f;
    e.vx += kbx * mass;
    e.vy += kby * mass;
    addFloatText(w, e.x + w.rng.range(-5, 5), e.y - e.r - 6,
                 std::to_string(amount), crit ? 0xFFE08A : 0xFFFFFF, crit ? 1 : 1);
    addParticles(w, e.x, e.y, crit ? 10 : 5, crit ? 0xFFE08A : 0xE2454C, 120, 0.32f, 2, true);
    w.hitStop = std::max(w.hitStop, crit ? 0.045f : 0.02f);
    if (e.hp <= 0) enemyDie(w, e);
}

void spawnBullet(World& w, float x, float y, float ang, float speed, int dmg, u32 color) {
    Bullet b;
    b.x = x; b.y = y;
    b.vx = std::cos(ang) * speed;
    b.vy = std::sin(ang) * speed;
    b.dmg = dmg;
    b.color = color;
    b.life = 4.5f;
    w.bullets.push_back(b);
}

void updateBullets(World& w, float dt) {
    for (auto& b : w.bullets) {
        if (b.dead) continue;
        b.t += dt;
        b.life -= dt;
        b.x += b.vx * dt;
        b.y += b.vy * dt;
        if (b.life <= 0 || solidAtPoint(w, b.x, b.y)) { b.dead = true; continue; }
        if (dist(b.x, b.y, w.p.x, w.p.y) < b.r + w.p.r) {
            b.dead = true;
            playerHurt(w, b.dmg);
            addParticles(w, b.x, b.y, 8, b.color, 110, 0.3f, 2, true);
        }
    }
    w.bullets.erase(std::remove_if(w.bullets.begin(), w.bullets.end(),
                    [](const Bullet& b) { return b.dead; }), w.bullets.end());
}
} // namespace cs
