// Combat regression checks, including Release builds.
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
    const float hp0 = w.enemies[0].hp;
    std::printf("敌人初始血量 %.1f, 距离 30\n", hp0);

    if(hp0!=9 || w.enemies[0].damage!=.5f)return 1;
    spawnBullet(w,w.p.x+25,w.p.y,0,0,.5f,0);
    startSwing(w, MV_SLASH);
    if(w.swing.dir!=1)return 2;
    for (int i = 0; i < 60; ++i) {
        updateSwing(w, 1.0f / 120.0f);
    }
    std::printf("月斩后血量 %.1f (命中次数 %d)\n", w.enemies.empty() ? -1 : w.enemies[0].hp, w.swing.hitCount);

    if(w.swing.hitCount!=1 || !w.bullets.front().dead)return 3;
    // 突刺
    w.p.aim = 0.f;
    w.enemies.clear();
    spawnEnemy(w, EN_WISP, w.p.x + 60, w.p.y);
    startSwing(w, MV_THRUST);
    for (int i = 0; i < 60; ++i) updateSwing(w, 1.0f / 120.0f);
    std::printf("突刺后血量 %.1f (命中次数 %d)\n", w.enemies.empty() ? -1 : w.enemies[0].hp, w.swing.hitCount);

    if(w.swing.hitCount!=1 || w.swing.dir!=-1)return 4;
    // 剑气
    w.enemies.clear();
    spawnEnemy(w, EN_WISP, w.p.x + 200, w.p.y);
    w.p.level = 9;
    startSwing(w, MV_MOON);
    for (int i = 0; i < 40; ++i) { updateSwing(w, 1.0f / 120.0f); }
    std::printf("剑气波数量 %d\n", int(w.waves.size()));
    // Record hits before the wave reaches a wall and is removed.
    if (w.waves.size() != 1) return 5;
    w.enemies.front().hp = 1000.f;
    const float expected = 1000.f - w.waves.front().dmg;
    bool hit = false;
    for (int i = 0; i < 60; ++i) {
        updateWaves(w, 1.0f / 120.0f);
        if (w.waves.empty()) break;
        const auto& ids = w.waves.front().hitIds;
        if (ids.size() > 1) return 5;
        if (!ids.empty() && ids.front() == w.enemies.front().id) hit = true;
    }
    std::printf("剑气后血量 %.1f\n", w.enemies.empty() ? -1 : w.enemies[0].hp);
    if (!hit || w.enemies.front().hp != expected) return 5;
    w.enemies.clear();
    spawnEnemy(w,EN_SPLITTER,w.p.x+100,w.p.y);
    enemyDie(w,w.enemies.front());
    updateEnemies(w,FIXED_DT);
    updateEnemies(w,FIXED_DT);
    if(w.enemies.size()!=3 || w.enemies[1].type!=EN_MINI || w.enemies[2].type!=EN_MINI)return 6;
    w.p.invuln=0;
    playerHurt(w,.5f);
    if(w.p.hp!=2.5f)return 7;
    return 0;
}
