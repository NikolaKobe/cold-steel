// 入口：装配帧缓冲、输入、世界与输出后端，跑固定步长主循环。
#include <cstdio>
#include <cstring>
#include <cstdlib>
#include <string>
#include <chrono>
#include <thread>
#include <cmath>
#include <algorithm>

#include "core/Types.h"
#include "game/World.h"
#include "game/Enemies.h"
#include "game/Level.h"
#include "render/Framebuffer.h"
#include "view/Renderer.h"
#include "platform/Input.h"
#include "platform/PpmSink.h"
#include "platform/SdlSink.h"
#include "platform/Win32Sink.h"

using namespace cs;
#ifdef CS_CANVAS
int runCanvas(int seed, int frames, bool autoMode);
#endif

namespace {

// 无窗口时的自动驾驶：用于在服务器上验证画面与逻辑
void autoPlay(World& w, Input& in) {
    if (w.mode == GM_TITLE) { in.set(K_J, true); return; }
    if (w.mode == GM_OVER || w.mode == GM_WIN) { in.set(K_R, true); return; }
    if (w.mode == GM_ITEM_PICK) {
        static int t = 0;
        if (++t > 40) { t = 0; in.set(K_J, true); } else in.set(K_J, false);
        return;
    }
    Enemy* best = nullptr;
    float bestD = 1e9f;
    for (auto& e : w.enemies) {
        if (e.dead) continue;
        const float d = dist(e.x, e.y, w.p.x, w.p.y);
        if (d < bestD) { bestD = d; best = &e; }
    }
    if (best) {
        in.setMouse(best->x, best->y, false);
        const float nx = (best->x - w.p.x) / (bestD + 0.01f);
        const float ny = (best->y - w.p.y) / (bestD + 0.01f);
        const bool close = bestD < 34.f;
        in.set(K_D, nx > 0.25f && !close);
        in.set(K_A, nx < -0.25f && !close);
        in.set(K_S, ny > 0.25f && !close);
        in.set(K_W, ny < -0.25f && !close);
        if (w.p.level >= 9) w.p.moveIdx = MV_MOON;
        in.set(K_J, bestD < 72.f);
    } else {
        // 没有敌人：朝当前房间第一个相邻房间的门走
        float tx = ROOM_X + ROOM_W / 2, ty = ROOM_Y + ROOM_H / 2;
        if (!w.rooms.empty() && w.roomIndex >= 0 && w.roomIndex < int(w.rooms.size())) {
            const RoomNode& cur = w.rooms[w.roomIndex];
            if (!cur.links.empty()) {
                // 先探索没去过的房间，全都去过再回第一个
                int pick = cur.links[0];
                for (int nb : cur.links) if (!w.rooms[nb].visited) { pick = nb; break; }
                const RoomNode& nb = w.rooms[pick];
                // 走到门格中心（门在四面墙的中点）
                const float doorX = ROOM_X + (ROOM_COLS / 2) * TILE + TILE;
                const float doorY = ROOM_Y + (ROOM_ROWS / 2) * TILE + TILE;
                if (nb.gx > cur.gx)      { tx = doorX; ty = doorY; }
                else if (nb.gx < cur.gx) { tx = ROOM_X + TILE / 2; ty = doorY; }
                else if (nb.gy > cur.gy) { tx = doorX; ty = ROOM_Y + ROOM_H - TILE / 2; }
                else                     { tx = doorX; ty = ROOM_Y + TILE / 2; }
            }
        }
        const float dx = tx - w.p.x, dy = ty - w.p.y;
        in.set(K_D, dx > 6); in.set(K_A, dx < -6);
        in.set(K_S, dy > 6); in.set(K_W, dy < -6);
        in.setMouse(w.p.x + std::cos(w.p.aim) * 60, w.p.y + std::sin(w.p.aim) * 60, false);
        in.set(K_J, false);
    }
}

} // namespace

int main(int argc, char** argv) {
    int  frames = 0;
    bool headless = false;
    bool autoMode = false;
    std::string prefix = "/tmp/coldsteel_frame";
    int  every = 40;
    int  seed = 1337;
    int  dbgLevel = 0, dbgDepth = 0;
    bool forceNoSdl = false;
    bool verbose = false;

    for (int i = 1; i < argc; ++i) {
        const char* a = argv[i];
        if (!std::strcmp(a, "--headless")) headless = true;
        else if (!std::strcmp(a, "--auto")) autoMode = true;
        else if (!std::strcmp(a, "--no-sdl")) forceNoSdl = true;
        else if (!std::strcmp(a, "--verbose")) verbose = true;
        else if (!std::strcmp(a, "--frames") && i + 1 < argc) frames = std::atoi(argv[++i]);
        else if (!std::strcmp(a, "--shot") && i + 1 < argc) prefix = argv[++i];
        else if (!std::strcmp(a, "--every") && i + 1 < argc) every = std::atoi(argv[++i]);
        else if (!std::strcmp(a, "--seed") && i + 1 < argc) seed = std::atoi(argv[++i]);
        else if (!std::strcmp(a, "--level") && i + 1 < argc) dbgLevel = std::atoi(argv[++i]);
        else if (!std::strcmp(a, "--depth") && i + 1 < argc) dbgDepth = std::atoi(argv[++i]);
        else if (!std::strcmp(a, "--help")) {
            std::printf("coldsteel [--headless] [--auto] [--frames N] [--shot prefix] [--every N] [--seed S]\n");
            return 0;
        }
    }

#ifdef CS_CANVAS
    if (!headless && !forceNoSdl) return runCanvas(seed, frames, autoMode);
#endif
    Framebuffer fb(SCREEN_W, SCREEN_H);
    Input in;
    World w;
    w.in = &in;
    w.seed = seed;
    w.mode = GM_TITLE;

    FrameSink* sink = nullptr;
    if (!headless && !forceNoSdl) {
        // Windows 优先用系统原生窗口（零依赖），其余平台用 SDL2
        if (Win32Sink::available()) {
            auto* s = new Win32Sink();
            if (s->open(SCREEN_W, SCREEN_H, "Cold Steel Corridor")) sink = s;
            else { delete s; }
        }
        if (!sink && SdlSink::available()) {
            auto* s = new SdlSink();
            if (s->open(SCREEN_W, SCREEN_H, "Cold Steel Corridor")) sink = s;
            else { delete s; }
        }
        if (!sink) { std::printf("[warn] 没有可用的窗口后端，回退到 headless 模式\n"); headless = true; }
    }
    if (!sink) sink = new PpmSink(prefix, every);

    using clock = std::chrono::steady_clock;
    auto last = clock::now();
    constexpr auto framePeriod = std::chrono::nanoseconds(16'666'667);
    auto nextFrame = last;
    double acc = 0;
    int frameCount = 0;
    bool running = true;

    std::printf("[coldsteel] 启动：%dx%d  后端=%s  seed=%d\n",
                SCREEN_W, SCREEN_H, headless ? "headless(PPM)" : "SDL2", seed);

    while (running) {
        if (!headless) std::this_thread::sleep_until(nextFrame);
        auto now = clock::now();
        // Keep a steady cadence and discard missed deadlines after a stall.
        nextFrame = std::max(nextFrame + framePeriod, now + framePeriod / 2);
        double dt = std::chrono::duration<double>(now - last).count();
        last = now;
        if (dt > 0.25) dt = 0.25;

        if (headless) {
            dt = 1.0 / 60.0;
            if (autoMode || frames > 0) autoPlay(w, in);
        } else {
            if (Win32Sink::available()) {
                static_cast<Win32Sink*>(sink)->pumpEvents(in);
            } else {
                static_cast<SdlSink*>(sink)->pumpEvents(in);
            }
            if (sink->wantsQuit() || in.quit()) running = false;
        }

        acc += dt;
        int steps = 0;
        while (acc >= FIXED_DT && steps < MAX_STEPS_PER_FRAME) {
            worldUpdate(w, FIXED_DT);
            in.beginFrame();
            acc -= FIXED_DT;
            ++steps;
        }

        renderFrame(w, fb);
        renderHud(w, fb);
        sink->present(fb);

        if (headless && (dbgLevel || dbgDepth) && w.mode == GM_PLAY) {
            if (dbgLevel && w.p.level < dbgLevel) { w.p.level = dbgLevel; w.p.xpNeed = XP_BASE; }
            if (dbgDepth && w.depth != dbgDepth) { w.depth = dbgDepth; generateFloor(w); worldOpenRoom(w, 0); dbgDepth = 0; }
        }
        ++frameCount;
        if (frames > 0 && frameCount >= frames) running = false;
        if (headless) {
            if (verbose && frameCount % 120 == 0) {
                std::printf("[dbg] f=%d mode=%d room=%d pos=(%.0f,%.0f) enemy=%d links=%d door=%d depth=%d\n",
                            frameCount, int(w.mode), w.roomIndex, w.p.x, w.p.y,
                            int(w.enemies.size()),
                            (w.roomIndex >= 0 && w.roomIndex < int(w.rooms.size())) ? int(w.rooms[w.roomIndex].links.size()) : -1,
                            int(w.doorOpen), w.depth);
            }
        }
        if (!headless && sink->wantsQuit()) running = false;
    }

    sink->close();
    delete sink;
    std::printf("[coldsteel] 退出，共 %d 帧\n", frameCount);
    return 0;
}
