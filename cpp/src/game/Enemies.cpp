// 敌人与守卫：AI 状态机各不相同，但都走同一套移动/碰撞/受击流程。
#include "game/World.h"
#include "game/Enemies.h"
#include <algorithm>
#include <cmath>

namespace cs {

void spawnEnemy(World& w, int type, float x, float y) {
    Enemy e;
    e.id = w.nextEnemyId++;
    e.type = type;
    e.x = x; e.y = y;
    switch (type) {
        case EN_WISP:    e.r = 14; e.hp = e.maxHp = 18 + w.depth * 7; break;
        case EN_CHARGER: e.r = 15; e.hp = e.maxHp = 26 + w.depth * 9; break;
        case EN_CASTER:  e.r = 13; e.hp = e.maxHp = 16 + w.depth * 6; break;
        default:         e.r = 12; e.hp = e.maxHp = 20; break;
    }
    // 避免刷在墙里
    for (int i = 0; i < 12 && solidAtPoint(w, e.x, e.y); ++i) {
        e.x += w.rng.range(-30, 30);
        e.y += w.rng.range(-30, 30);
    }
    w.enemies.push_back(e);
}

void spawnBoss(World& w) {
    Enemy e;
    e.id = w.nextEnemyId++;
    e.type = EN_BOSS;
    e.x = ROOM_X + ROOM_W * 0.5f;
    e.y = ROOM_Y + 90.f;
    e.r = 36;
    e.hp = e.maxHp = 200 + w.depth * 70;
    w.enemies.push_back(e);
    w.shake = 10.f;
    w.flash = 0.4f;
}

void enemyDie(World& w, Enemy& e) {
    e.dead = true;
    e.dieT = 0.45f;
    ++w.p.kills;
    ++w.runKills;
    const int baseXp = (e.type == EN_BOSS) ? 55 + w.depth * 12 : 7 + w.depth * 3;
    playerGainXp(w, float(baseXp));
    const int coins = (e.type == EN_BOSS) ? 12 + w.depth * 2 : w.rng.irange(0, 3);
    w.p.coins += coins;
    addParticles(w, e.x, e.y, e.type == EN_BOSS ? 60 : 14,
                 e.type == EN_BOSS ? 0xF2C14E : 0xE2454C,
                 e.type == EN_BOSS ? 240 : 130, e.type == EN_BOSS ? 1.1f : 0.5f,
                 e.type == EN_BOSS ? 3 : 2, true);
    if (e.type == EN_BOSS) {
        w.shake = 18.f;
        w.flash = 0.6f;
        addFloatText(w, e.x, e.y - 40, "守卫已斩", 0xF2C14E, 2);
        // 通往下一层的门
        Pickup gate;
        gate.item = -3;
        gate.x = e.x; gate.y = e.y;
        w.pickups.push_back(gate);
        w.doorOpen = true;
    }
}

static void contactDamage(World& w, Enemy& e, int dmg) {
    if (e.contactCd > 0) return;
    if (dist(e.x, e.y, w.p.x, w.p.y) < e.r + w.p.r - 2) {
        playerHurt(w, dmg);
        e.contactCd = 45;
        e.vx -= std::cos(std::atan2(w.p.y - e.y, w.p.x - e.x)) * -120.f;
    }
}

void updateEnemies(World& w, float dt) {
    const float px = w.p.x, py = w.p.y;
    for (auto& e : w.enemies) {
        if (e.dead) { e.dieT -= dt; continue; }
        e.t += dt;
        e.stateT += dt;
        e.hurtT = std::max(0.f, e.hurtT - dt);
        if (e.contactCd > 0) --e.contactCd;

        // 击退阻尼
        const float damp = std::exp(-7.f * dt);
        e.vx *= damp; e.vy *= damp;

        float mx = 0, my = 0;
        const float d = dist(e.x, e.y, px, py) + 0.001f;
        const float nx = (px - e.x) / d, ny = (py - e.y) / d;

        switch (e.type) {
            case EN_WISP: {
                const float spd = 58.f + w.depth * 4.f;
                mx = nx * spd; my = ny * spd;
                contactDamage(w, e, 1);
                break;
            }
            case EN_CHARGER: {
                if (e.stateT < 1.0f) {              // 逼近
                    mx = nx * 78.f; my = ny * 78.f;
                } else if (e.stateT < 1.5f) {        // 蓄力
                    e.flash = true;
                    mx = -nx * 20.f; my = -ny * 20.f;
                    if (e.stateT >= 1.48f) { e.chargeDir = std::atan2(py - e.y, px - e.x); }
                } else if (e.stateT < 2.2f) {        // 冲撞
                    e.flash = false;
                    mx = std::cos(e.chargeDir) * 330.f;
                    my = std::sin(e.chargeDir) * 330.f;
                    contactDamage(w, e, 1);
                } else {                              // 收势
                    e.stateT = 0; e.flash = false;
                }
                break;
            }
            case EN_CASTER: {
                const float spd = 46.f;
                if (d < 190)      { mx = -nx * spd; my = -ny * spd; }
                else if (d > 280) { mx = nx * spd;  my = ny * spd; }
                else {
                    // 侧向游走
                    mx = -ny * spd * 0.7f; my = nx * spd * 0.7f;
                }
                if (e.t > 1.7f) {
                    e.t = 0;
                    const float base = std::atan2(py - e.y, px - e.x);
                    for (int i = 0; i < 3; ++i)
                        spawnBullet(w, e.x, e.y, base + (i - 1) * 0.22f, 175.f, 1, 0xFF8FC8FF);
                }
                contactDamage(w, e, 1);
                break;
            }
            case EN_BOSS: {
                const float ratio = float(e.hp) / float(e.maxHp);
                const float spd = 52.f + (1.f - ratio) * 55.f;
                if (d > 120) { mx = nx * spd; my = ny * spd; }
                else { mx = -ny * spd * 0.8f; my = nx * spd * 0.8f; }

                const float interval = ratio > 0.6f ? 3.0f : (ratio > 0.3f ? 2.1f : 1.4f);
                if (e.t > interval) {
                    e.t = 0;
                    const int n = ratio > 0.3f ? 12 : 18;
                    const float off = w.rng.range(0, PI);
                    for (int i = 0; i < n; ++i)
                        spawnBullet(w, e.x, e.y, off + i * (2 * PI / n), 140.f, 1, 0xFFE2454C);
                    addParticles(w, e.x, e.y, 20, 0xE2454C, 160, 0.5f, 3, true);
                    w.shake = std::max(w.shake, 6.f);
                }
                contactDamage(w, e, 2);
                break;
            }
            default: break;
        }

        const float vx = e.vx + mx, vy = e.vy + my;
        moveCircle(w, e.x, e.y, e.r, vx * dt, vy * dt);
    }

    // 清理尸体
    w.enemies.erase(std::remove_if(w.enemies.begin(), w.enemies.end(),
                    [](const Enemy& e) { return e.dead && e.dieT <= 0; }), w.enemies.end());
}

bool roomEmpty(const World& w) {
    for (const auto& e : w.enemies) if (!e.dead) return false;
    return true;
}
} // namespace cs
