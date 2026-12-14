#include "game/World.h"
#include "game/Level.h"
#include <cstdio>
using namespace cs;

int main() {
    World w;
    int checks = 0;
    for (int seed = 1; seed <= 32; ++seed) {
        worldStartRun(w,seed);
        if (w.doorOpen || w.rooms[0].cleared || w.enemies.size()<3 || w.enemies.size()>4) return 4;
        for (auto& e : w.enemies) {
            if (e.type!=EN_CORPSE && e.type!=EN_WISP) return 5;
            if (dist(e.x,e.y,w.p.x,w.p.y)<170 || solidAtPoint(w,e.x,e.y)) return 6;
            e.dead=true;
        }
        worldUpdate(w,FIXED_DT);
        if (!w.doorOpen || !w.rooms[0].cleared) return 7;
        worldOpenRoom(w,0);
        if (!w.enemies.empty() || !w.doorOpen) return 8;
        worldNextDepth(w);
        if (!w.enemies.empty() || !w.doorOpen) return 9;
        w.rng.reseed(seed);
        for (w.depth = 0; w.depth < MAX_DEPTH; ++w.depth) {
            generateFloor(w);
            for (int i = 0; i < int(w.rooms.size()); ++i) {
                const auto& room = w.rooms[i];
                for (int d = 0; d < 4; ++d) {
                    int dx = (d == 0) - (d == 1), dy = (d == 2) - (d == 3);
                    int dest = i;
                    for (int j : room.links)
                        if (w.rooms[j].gx == room.gx + dx && w.rooms[j].gy == room.gy + dy)
                            dest = j;
                    for (int k = 0; k < 2; ++k) {
                        worldOpenRoom(w, i);
                        int x = dx ? (dx < 0 ? 0 : ROOM_COLS - 1) : ROOM_COLS / 2 + k;
                        int y = dy ? (dy < 0 ? 0 : ROOM_ROWS - 1) : ROOM_ROWS / 2 + k;
                        if (w.tiles[y][x] != (dest == i ? '#' : 'D')) return 1;
                        w.p.x = ROOM_X + (x - dx + 0.5f) * TILE;
                        w.p.y = ROOM_Y + (y - dy + 0.5f) * TILE;
                        w.doorOpen = false;
                        if (!tileSolid(w, x, y)) return 2;
                        w.doorOpen = true;
                        moveCircle(w, w.p.x, w.p.y, w.p.r, dx * TILE, dy * TILE);
                        tryUseDoor(w, FIXED_DT);
                        if (w.roomIndex != dest) return 3;
                        ++checks;
                    }
                }
            }
        }
    }
    std::printf("%d checks passed\n", checks);
}
