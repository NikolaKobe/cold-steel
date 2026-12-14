// 粒子、飘字、刀光弧记录：纯表现，不影响判定。
#include "game/World.h"
#include <algorithm>
#include <cmath>

namespace cs {

void addParticles(World& w, float x, float y, int count, u32 color, float speed, float life, float size, bool glow) {
    for (int i = 0; i < count; ++i) {
        const float a = w.rng.range(0, 2 * PI);
        const float s = speed * w.rng.range(0.35f, 1.0f);
        Particle pt;
        pt.x = x; pt.y = y;
        pt.vx = std::cos(a) * s; pt.vy = std::sin(a) * s;
        pt.life = pt.maxLife = life * w.rng.range(0.6f, 1.3f);
        pt.size = size * w.rng.range(0.7f, 1.6f);
        pt.color = color;
        pt.glow = glow;
        pt.drag = 2.2f;
        w.parts.push_back(pt);
    }
}

void addFloatText(World& w, float x, float y, const std::string& s, u32 color, int scale) {
    FloatText t;
    t.x = x; t.y = y; t.text = s; t.color = color; t.scale = scale;
    t.life = 0.9f; t.vy = -26;
    w.texts.push_back(t);
}

void addArc(World& w, float x, float y, float ang, float arc, float range, float life, u32 color, float width) {
    ArcFx a;
    a.x = x; a.y = y; a.ang = ang; a.arc = arc; a.range = range;
    a.life = a.maxLife = life; a.color = color; a.width = width;
    w.arcs.push_back(a);
}

void updateEffects(World& w, float dt) {
    for (auto& p : w.parts) {
        p.life -= dt;
        p.x += p.vx * dt;
        p.y += p.vy * dt;
        const float k = std::exp(-p.drag * dt);
        p.vx *= k; p.vy *= k;
    }
    w.parts.erase(std::remove_if(w.parts.begin(), w.parts.end(),
                  [](const Particle& p) { return p.life <= 0; }), w.parts.end());

    for (auto& t : w.texts) { t.life -= dt; t.y += t.vy * dt; t.vy *= 0.92f; }
    w.texts.erase(std::remove_if(w.texts.begin(), w.texts.end(),
                  [](const FloatText& t) { return t.life <= 0; }), w.texts.end());

    for (auto& a : w.arcs) a.life -= dt;
    w.arcs.erase(std::remove_if(w.arcs.begin(), w.arcs.end(),
                 [](const ArcFx& a) { return a.life <= 0; }), w.arcs.end());

    // 刀尖拖尾衰减
    for (auto& tp : w.trail) tp.life -= dt;
    w.trail.erase(std::remove_if(w.trail.begin(), w.trail.end(),
                  [](const TrailPt& t) { return t.life <= 0; }), w.trail.end());

    w.shake = std::max(0.f, w.shake - dt * 26.f);
    w.flash = std::max(0.f, w.flash - dt * 3.2f);
    if (w.bannerT > 0) w.bannerT -= dt;
}
} // namespace cs
