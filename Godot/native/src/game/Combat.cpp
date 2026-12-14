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
    const float a=s.baseAng, d=float(s.dir);
    auto quart=[](float x){x=1-x;return 1-x*x*x*x;};
    if(s.move==MV_THRUST)return a+d*(.02f*std::sin(k*PI)-.05f*(1-k));
    if(s.move==MV_SPIN)return a+d*PI*(1-std::cos(k*PI));
    if(s.move==MV_MOON){
        if(k<.12f)return a+d*(.42f+.24f*easeOutCubic(k/.12f));
        if(k<.55f)return a+d*(.66f-3.36f*quart((k-.12f)/.43f));
        float x=(k-.55f)/.45f;
        float ease=x<.5f?4*x*x*x:1-4*(1-x)*(1-x)*(1-x);
        return a+d*(-2.7f+1.35f*ease);
    }
    if(k<.05f)return a+d*.34f*easeOutCubic(k/.05f);
    if(k<.23f)return a+d*(.34f-1.42f*quart((k-.05f)/.18f));
    return a+d*(-1.08f+1.02f*easeOutCubic((k-.23f)/.77f));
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

    w.swing.dir=-w.swing.dir;
    w.trail.clear();
    addArc(w, w.p.x, w.p.y, w.p.aim, half * 2, m.range * w.p.reachMul,
           0.22f, 0x66E0F2, 3.f);
}

void updateSwing(World& w, float dt) {
    if (!w.swing.active) return;
    const MoveDef& m = KATANA_MOVES[w.swing.move];
    auto& s=w.swing;
    s.t+=dt;
    const float k=w.p.swingK=clampf(s.t/s.dur,0,1);
    const float reach=m.range*w.p.reachMul;
    auto inside=[&](float x,float y,float r){
        return dist(x,y,w.p.x,w.p.y)<=reach+r &&
            std::fabs(wrapAngle(std::atan2(y-w.p.y,x-w.p.x)-s.baseAng))<=m.arcDeg*PI/360+.12f;
    };
    if(k>.1f && k<.9f){
      for(auto& b:w.bullets) if(!b.dead && inside(b.x,b.y,b.r)){
          b.dead=true;
          addParticles(w,b.x,b.y,6,0xFFD9A0,180,.4f,2,true);
      }
      for (int i = 0; i < int(w.enemies.size()); ++i) {
        Enemy& e = w.enemies[i];
        if (e.dead) continue;
        bool already = false;
        for (int id : w.swing.hitIds) if (id == e.id) { already = true; break; }
        if (already) continue;
        if(!inside(e.x,e.y,e.r))continue;
        const float ea=std::atan2(e.y-w.p.y,e.x-w.p.x);
        const bool crit = w.rng.chance(w.p.critChance);
        const float dmg = m.dmg * w.p.dmgMul * (crit ? 2.f : 1.f)*(1+.04f*std::clamp(w.combo-1,0,10));
        const float kx = std::cos(ea) * m.kb, ky = std::sin(ea) * m.kb;
        damageEnemy(w, i, dmg, kx, ky, crit);
        w.swing.hitIds.push_back(e.id);
        ++w.swing.hitCount;
      }
    }
    if(k<.55f){
        const float step=m.lunge*std::sin(PI*k/.55f)*dt;
        moveCircle(w,w.p.x,w.p.y,w.p.r,step*std::cos(s.baseAng),step*std::sin(s.baseAng));
    }
    float a=swingAngleAt(s,s.t);
    w.trail.push_back({w.p.x+reach*.95f*std::cos(a),w.p.y+reach*.95f*std::sin(a),.15f});

    // 剑气招式的蓄力放出
    if (m.wave && !w.swing.firedWave && k > .30f) {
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
        wv.ang = w.swing.baseAng + off;
        wv.x = w.p.x + std::cos(wv.ang) * 28;
        wv.y = w.p.y + std::sin(wv.ang) * 28;
        wv.vx = std::cos(wv.ang) * WAVE_SPEED;
        wv.vy = std::sin(wv.ang) * WAVE_SPEED;
        wv.dmg = m.dmg * w.p.dmgMul * WAVE_DMG_MUL * (w.rng.chance(w.p.critChance)?2:1) * (1+.04f*std::clamp(w.combo-1,0,10));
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
            if (dist(e.x,e.y,wv.x,wv.y)<=28+e.r &&
                std::find(wv.hitIds.begin(),wv.hitIds.end(),e.id)==wv.hitIds.end()) {
                wv.hitIds.push_back(e.id);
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
    e.hp -= dmg;
    w.p.hp=std::min(w.p.maxHp,w.p.hp+dmg*w.p.lifesteal);
    e.hurtT = 1.f;
    const float mass = (e.type == EN_BOSS) ? 0.14f : (e.type==EN_CHARGER || e.type==EN_GUARDIAN)?.45f:1.f;
    e.vx += kbx * mass;
    e.vy += kby * mass;
    addFloatText(w, e.x + w.rng.range(-5, 5), e.y - e.r - 6,
                 std::to_string(amount), crit ? 0xFFE08A : 0xFFFFFF, crit ? 1 : 1);
    addParticles(w, e.x, e.y, crit ? 10 : 5, crit ? 0xFFE08A : 0xE2454C, 120, 0.32f, 2, true);
    if (e.hp <= 0) enemyDie(w, e);
}

void spawnBullet(World& w, float x, float y, float ang, float speed, float dmg, u32 color) {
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
