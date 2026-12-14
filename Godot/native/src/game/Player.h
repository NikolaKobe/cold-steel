#pragma once
namespace cs {
struct World;
void playerUpdate(World& w, float dt);
void playerTryAttack(World& w);
void playerHurt(World& w, float dmg);
void playerGainXp(World& w, float amount);
int  unlockedMoveCount(const World& w);
} // namespace cs
