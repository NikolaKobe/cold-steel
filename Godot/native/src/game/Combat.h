#pragma once
namespace cs {
struct World;
void startSwing(World& w, int move);
void updateSwing(World& w, float dt);
void fireSwordWave(World& w);
void updateWaves(World& w, float dt);
void damageEnemy(World& w, int idx, float dmg, float kbx, float kby, bool crit);
void bladeTip(const World& w, float& outX, float& outY, float& outAng);
void spawnBullet(World& w, float x, float y, float ang, float speed, float dmg, u32 color);
void updateBullets(World& w, float dt);
} // namespace cs
