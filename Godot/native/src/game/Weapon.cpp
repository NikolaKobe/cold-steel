#include "game/World.h"
namespace cs {
// 霜月太刀四式：伤害/冷却/挥砍弧度/距离/击退/动作时长/前冲距离
const MoveDef KATANA_MOVES[MV_COUNT] = {
    { "月斩", "前方大弧度横斩",        16.f, 0.50f, 150.f, 46.f, 96.f, 0.32f,  96.f, false, 1 },
    { "突刺", "收刀极短距离的直刺",    24.f, 0.58f,  26.f, 84.f, 130.f, 0.30f, 380.f, false, 3 },
    { "环斩", "以身为轴的整圈回旋斩",  13.f, 0.70f, 340.f, 50.f, 76.f,  0.46f,   0.f, false, 6 },
    { "剑气", "蓄力后放出穿透气刃",    32.f, 1.05f, 200.f, 66.f, 150.f, 0.52f,  70.f, true,  9 },
};
} // namespace cs
