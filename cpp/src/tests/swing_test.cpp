// 单元测试：验证挥砍扫掠能命中正前方的敌人
#include <cstdio>
#include "game/World.h"
#include "game/Level.h"
#include "game/Combat.h"
#include "game/Enemies.h"

using namespace cs;

int main() {
    World w;
    Input in;
    w.in = &in;
    w.mode = GM_PLAY;
    worldStartRun(w, 42);
    w.enemies.clear();
    w.p.x = ROOM_X + ROOM_W * 0.5f;
    w.p.y = ROOM_Y + ROOM_H * 0.5f;
    w.p.aim = 0.f;                        // 朝右
    spawnEnemy(w, EN_WISP, w.p.x + 30, w.p.y);
    const int hp0 = w.enemies[0].hp;
    std::printf("敌人初始血量 %d, 距离 30\n", hp0);

    startSwing(w, MV_SLASH);
    for (int i = 0; i < 60; ++i) {
        updateSwing(w, 1.0f / 120.0f);
    }
    std::printf("月斩后血量 %d (命中次数 %d)\n", w.enemies.empty() ? -1 : w.enemies[0].hp, w.swing.hitCount);

    // 突刺
    w.p.aim = 0.f;
    w.enemies.clear();
    spawnEnemy(w, EN_WISP, w.p.x + 60, w.p.y);
    startSwing(w, MV_THRUST);
    for (int i = 0; i < 60; ++i) updateSwing(w, 1.0f / 120.0f);
    std::printf("突刺后血量 %d (命中次数 %d)\n", w.enemies.empty() ? -1 : w.enemies[0].hp, w.swing.hitCount);

    // 剑气
    w.enemies.clear();
    spawnEnemy(w, EN_WISP, w.p.x + 200, w.p.y);
    w.p.level = 9;
    startSwing(w, MV_MOON);
    for (int i = 0; i < 40; ++i) { updateSwing(w, 1.0f / 120.0f); }
    std::printf("剑气波数量 %d\n", int(w.waves.size()));
    for (int i = 0; i < 60; ++i) { updateWaves(w, 1.0f / 120.0f); }
    std::printf("剑气后血量 %d\n", w.enemies.empty() ? -1 : w.enemies[0].hp);
    return 0;
}
