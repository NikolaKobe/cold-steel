#pragma once
#include <cstdint>
namespace cs {
// xorshift128+：确定性、可复现，seed 相同则整局相同
class Rng {
public:
    explicit Rng(uint64_t seed = 0x9E3779B97F4A7C15ull) { reseed(seed); }
    void reseed(uint64_t seed) {
        s0_ = seed ^ 0x243F6A8885A308D3ull;
        s1_ = (seed << 1) ^ 0x13198A2E03707344ull;
        if (!s0_) s0_ = 88172645463325252ull;
        if (!s1_) s1_ = 88172645463325252ull;
        for (int i = 0; i < 16; ++i) nextU32();
    }
    uint32_t nextU32() {
        uint64_t x = s0_, y = s1_;
        s0_ = y; x ^= x << 23; s1_ = x ^ y ^ (x >> 17) ^ (y >> 26);
        return uint32_t((s1_ + y) >> 32);
    }
    float next01() { return float(nextU32() >> 8) * (1.0f / 16777216.0f); }
    float range(float a, float b) { return a + (b - a) * next01(); }
    int   irange(int a, int b)    { return b <= a ? a : a + int(nextU32() % uint32_t(b - a)); }
    bool  chance(float p)         { return next01() < p; }
    template <class T> const T& pick(const T* arr, int n) { return arr[irange(0, n)]; }
private:
    uint64_t s0_, s1_;
};
} // namespace cs
