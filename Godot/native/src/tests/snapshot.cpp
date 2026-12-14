// 场景快照：用于在无窗口环境下检查关键画面
#include <cstdio>
#include <string>
#include "game/World.h"
#include "game/Level.h"
#include "game/Combat.h"
#include "game/Enemies.h"
#include "render/Framebuffer.h"
#include "view/Renderer.h"
#include "platform/PpmSink.h"

using namespace cs;

int main(int argc, char** argv) {
    const std::string out = (argc > 1) ? argv[1] : "/tmp/snap";
    World w; Input in; w.in = &in;
    worldStartRun(w, 7);
    w.mode = GM_PLAY;
    w.bannerT = 0;
    w.enemies.clear(); w.bullets.clear(); w.pickups.clear();
    w.p.x = ROOM_X + ROOM_W * 0.4f;
    w.p.y = ROOM_Y + ROOM_H * 0.5f;
    w.p.aim = 0.f;
    w.p.level = 9;
    w.p.hp = w.p.maxHp = 5;
    w.p.coins = 37;
    w.p.xp = w.p.xpNeed * 0.6f;

    spawnEnemy(w, EN_WISP,   w.p.x + 120, w.p.y - 40);
    spawnEnemy(w, EN_CHARGER,w.p.x + 170, w.p.y + 50);
    spawnEnemy(w, EN_CASTER, w.p.x + 240, w.p.y - 10);

    // 剑气在飞
    Wave wv;
    wv.x = w.p.x + 130; wv.y = w.p.y;
    wv.ang = 0; wv.vx = WAVE_SPEED; wv.vy = 0;
    wv.dmg = 40; wv.t = 0.12f;
    w.waves.push_back(wv);

    // 挥砍进行中，留下刀光
    startSwing(w, MV_SLASH);
    for (int i = 0; i < 10; ++i) updateSwing(w, 1.0f / 120.0f);

    for (int i = 0; i < 6; ++i) addParticles(w, w.p.x + 60 + i * 12, w.p.y + (i % 3 - 1) * 14,
                                             4, 0xA6F4FF, 90, 0.5f, 2, true);
    addFloatText(w, w.p.x + 90, w.p.y - 30, "47", 0xFFE08A, 1);

    Framebuffer fb(SCREEN_W, SCREEN_H);
    renderFrame(w, fb);
    renderHud(w, fb);
    PpmSink sink(out, 1);
    sink.open(SCREEN_W, SCREEN_H, "snap");
    sink.present(fb);
    std::printf("saved %s_0000.ppm\n", out.c_str());
    return 0;
}
