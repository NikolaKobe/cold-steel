#pragma once
// 基础类型与数学常量：全局唯一的“叶子”依赖，其他模块都从这里取。
#include <cstdint>
#include <cmath>
#include <algorithm>

namespace cs {
using u8 = uint8_t; using u16 = uint16_t; using u32 = uint32_t; using i8 = int8_t;

// 帧缓冲使用 ARGB8888：0xAARRGGBB
inline u32 rgb(u32 hex)          { return 0xFF000000u | (hex & 0xFFFFFFu); }
inline u32 rgba(u32 hex, u8 a)   { return (u32(a) << 24) | (hex & 0xFFFFFFu); }
inline u8  alphaOf(u32 c)        { return u8(c >> 24); }

inline float clampf(float v, float a, float b) { return v < a ? a : (v > b ? b : v); }
inline float lerpf(float a, float b, float t)  { return a + (b - a) * t; }
inline float signf(float v)                    { return v > 0 ? 1.f : (v < 0 ? -1.f : 0.f); }
inline float dist2(float ax, float ay, float bx, float by) {
    const float dx = ax - bx, dy = ay - by; return dx * dx + dy * dy;
}
inline float dist(float ax, float ay, float bx, float by) { return std::sqrt(dist2(ax, ay, bx, by)); }
// 把角度规整到 (-PI, PI]
inline float wrapAngle(float a) {
    while (a >  3.14159265f) a -= 6.28318531f;
    while (a <= -3.14159265f) a += 6.28318531f;
    return a;
}
inline float angleDiff(float from, float to) { return wrapAngle(to - from); }
inline float approach(float cur, float target, float step) {
    if (cur < target) return std::min(cur + step, target);
    return std::max(cur - step, target);
}
constexpr float PI = 3.14159265f;

struct Vec2 {
    float x = 0, y = 0;
    Vec2() = default;
    Vec2(float x_, float y_) : x(x_), y(y_) {}
    Vec2 operator+(const Vec2& o) const { return {x + o.x, y + o.y}; }
    Vec2 operator-(const Vec2& o) const { return {x - o.x, y - o.y}; }
    Vec2 operator*(float s)       const { return {x * s, y * s}; }
    float len() const { return std::sqrt(x * x + y * y); }
};

struct RectI {
    int x = 0, y = 0, w = 0, h = 0;
    bool contains(int px, int py) const { return px >= x && py >= y && px < x + w && py < y + h; }
};

// 圆与矩形碰撞（房间墙用）
inline bool circleHitsRect(float cx, float cy, float r, const RectI& rc) {
    const float nx = clampf(cx, float(rc.x), float(rc.x + rc.w));
    const float ny = clampf(cy, float(rc.y), float(rc.y + rc.h));
    return dist2(cx, cy, nx, ny) < r * r;
}
} // namespace cs
