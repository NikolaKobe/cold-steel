// 主流程：一局的开始、推进、暂停、结算，以及每帧的子系统调度。
#include "game/World.h"
#include "game/Level.h"
#include "game/Player.h"
#include "game/Items.h"
#include "game/Enemies.h"
#include "game/Combat.h"
#include <algorithm>
#include <string>

namespace cs {

void worldStartRun(World& w, int seed) {
    w.seed = seed;
    w.rng.reseed(uint64_t(seed) * 2654435761ull + 12345ull);
    w.p = PlayerState();
    w.swing = Swing();
    w.trail.clear();
    w.enemies.clear();
    w.bullets.clear();
    w.waves.clear();
    w.pickups.clear();
    w.parts.clear();
    w.texts.clear();
    w.arcs.clear();
    w.offers.clear();
    w.nextEnemyId = 1;
    w.depth = 0;
    w.combo = 0; w.comboT = 0;
    w.runKills = 0;
    w.runTime = 0;
    w.time = 0;
    w.shake = 0; w.flash = 0; w.hitStop = 0;

    generateFloor(w);
    w.roomIndex = 0;
    buildRoomTiles(w, RK_START);
    w.doorOpen = w.rooms[0].cleared;
    w.p.x = ROOM_X + ROOM_W * 0.5f;
    w.p.y = ROOM_Y + ROOM_H * 0.62f;
    w.p.aim = -PI * 0.5f;
    w.mode = GM_PLAY;
    w.intro = 1.f;
    w.banner = std::string("第一层 · ") + THEMES[0].name;
    w.bannerT = 2.6f;
    spawnRoomContent(w);
}

void worldNextDepth(World& w) {
    if (w.depth + 1 >= MAX_DEPTH) {
        w.mode = GM_WIN;
        w.flash = 0.7f;
        return;
    }
    w.pickups.clear();
    ++w.depth;
    w.p.coins += 6;
    w.p.hp = std::min(w.p.maxHp, w.p.hp + 1);
    generateFloor(w);
    w.roomIndex = 0;
    buildRoomTiles(w, w.rooms[0].kind);
    w.doorOpen = true;
    w.p.x = ROOM_X + ROOM_W * 0.5f;
    w.p.y = ROOM_Y + ROOM_H * 0.62f;
    w.rooms[0].cleared = true;
    spawnRoomContent(w);
    w.banner = std::string("第") + std::to_string(w.depth + 1) + "层 · " + THEMES[w.depth].name;
    w.bannerT = 2.6f;
    w.flash = 0.4f;
}

static void pickItemStep(World& w) {
    Input* in = w.in;
    if (!in || w.offers.empty()) { w.mode = GM_PLAY; return; }
    if (in->pressed(K_A) || in->pressed(K_LEFT))  w.chosenOffer = 0;
    if (in->pressed(K_D) || in->pressed(K_RIGHT)) w.chosenOffer = 1;
    if (in->pressed(K_J) || in->pressed(K_SPACE) || in->mouseJustPressed()) {
        applyItem(w, w.offers[w.chosenOffer]);
        w.offers.clear();
        w.mode = GM_PLAY;
    }
}

void worldUpdate(World& w, float dt) {
    Input* in = w.in;

    switch (w.mode) {
        case GM_TITLE:
            if (in && (in->pressed(K_J) || in->pressed(K_SPACE))) worldStartRun(w, w.seed ? w.seed : 1337);
            return;
        case GM_ITEM_PICK:
            pickItemStep(w);
            return;
        case GM_PAUSE:
            if (in && (in->pressed(K_P) || in->pressed(K_ESC))) w.mode = GM_PLAY;
            updateEffects(w, 0.f);
            return;
        case GM_OVER:
        case GM_WIN:
            updateEffects(w, dt);
            if (in && in->pressed(K_R)) worldStartRun(w, int(w.time * 1000) ^ 0x5f3a);
            return;
        default: break;
    }

    // 暂停切换
    if (in && (in->pressed(K_P) || in->pressed(K_ESC))) { w.mode = GM_PAUSE; return; }

    w.comboT = std::max(0.f,w.comboT-dt);
    if (!w.comboT) w.combo=0;
    w.time += dt;
    w.runTime += dt;

    // 命中顿帧：短暂放慢，打击更实
    float sdt = dt;
    if (w.hitStop > 0) { w.hitStop -= dt; sdt = dt * 0.28f; }

    playerUpdate(w, sdt);
    updateSwing(w, sdt);
    updateEnemies(w, sdt);
    updateBullets(w, sdt);
    updateWaves(w, sdt);
    updatePickups(w, sdt);
    updateEffects(w, sdt);

    if (w.mode == GM_PLAY) tryUseDoor(w, sdt);

    // 清场开门
    if (w.mode == GM_PLAY && !w.doorOpen && roomEmpty(w)) {
        RoomNode& room = w.rooms[w.roomIndex];
        if (!room.cleared) {
            room.cleared = true;
            w.doorOpen = true;
            w.banner = "门已开启";
            w.bannerT = 1.3f;
            w.flash = std::max(w.flash, 0.15f);
        }
    }
}
} // namespace cs
