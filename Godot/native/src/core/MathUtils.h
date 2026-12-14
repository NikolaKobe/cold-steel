#pragma once
#include "core/Types.h"
namespace cs {
// 极坐标工具：招式判定和刀光都用它
inline Vec2 polar(float ang, float len) { return {std::cos(ang) * len, std::sin(ang) * len}; }
inline float easeOutCubic(float t) { t = clampf(t, 0, 1); const float u = 1 - t; return 1 - u * u * u; }
inline float easeInQuad(float t)   { t = clampf(t, 0, 1); return t * t; }
inline float easeOutQuad(float t)  { t = clampf(t, 0, 1); return 1 - (1 - t) * (1 - t); }
inline float smoothstep(float t)   { t = clampf(t, 0, 1); return t * t * (3 - 2 * t); }
// 帧率无关的指数趋近
inline float damp(float cur, float target, float rate, float dt) {
    return lerpf(cur, target, 1.f - std::exp(-rate * dt));
}
} // namespace cs
