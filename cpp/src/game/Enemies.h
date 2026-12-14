#pragma once
namespace cs {
struct World;
void spawnEnemy(World& w, int type, float x, float y);
void spawnBoss(World& w);
void updateEnemies(World& w, float dt);
void enemyDie(World& w, class Enemy& e);
bool roomEmpty(const World& w);
} // namespace cs
