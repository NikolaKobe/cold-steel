#pragma once
#include "game/World.h"
namespace cs {
// 道具系统对外只暴露这三个（实现见 Items.cpp）
void applyItem(World& w, int id);
void offerItems(World& w);
void updatePickups(World& w, float dt);
} // namespace cs
