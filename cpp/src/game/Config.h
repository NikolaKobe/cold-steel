#pragma once
// 全部可调数值集中在这里：改平衡只动这一个文件。
#include "core/Types.h"

namespace cs {

constexpr int   SCREEN_W = 960;
constexpr int   SCREEN_H = 600;
constexpr float FIXED_DT = 1.0f / 120.0f;     // 逻辑定步长
constexpr int   MAX_STEPS_PER_FRAME = 8;

constexpr int   TILE      = 38;                // 地砖尺寸
constexpr int   ROOM_COLS = 21;
constexpr int   ROOM_ROWS = 12;
constexpr int   ROOM_W    = TILE * ROOM_COLS;  // 920
constexpr int   ROOM_H    = TILE * ROOM_ROWS;  // 560
constexpr int   ROOM_X    = (SCREEN_W - ROOM_W) / 2;
constexpr int   ROOM_Y    = (SCREEN_H - ROOM_H) / 2;

constexpr int   MAX_DEPTH = 7;
constexpr float PLAYER_R  = 13.f;
constexpr float PLAYER_SPEED = 148.f;
constexpr int   PLAYER_HP = 3;
constexpr int   MAX_HP_CAP = 10;
constexpr int   LEVEL_CAP = 9;
constexpr float XP_BASE   = 12.f;
constexpr float XP_GROW   = 1.18f;

// 连招：距上次出招 1.15s 内再次攻击则切换到下一式
constexpr float COMBO_WINDOW = 1.15f;

constexpr float WAVE_SPEED = 580.f;
constexpr float WAVE_LIFE  = 1.15f;
constexpr float WAVE_DMG_MUL = 1.15f;

// 刀身强化光：等级 -> 档位（0..4）
constexpr int   BLADE_TIERS = 5;

} // namespace cs
