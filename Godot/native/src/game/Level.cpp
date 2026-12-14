// 楼层生成、房间瓦片、碰撞与门。
#include "game/World.h"
#include "game/Level.h"
#include <cmath>
#include <algorithm>
#include <queue>
#include <cstring>

namespace cs {

static inline bool solidTile(const World& w, int tx, int ty) {
    if (tx < 0 || ty < 0 || tx >= ROOM_COLS || ty >= ROOM_ROWS) return true;
    const char c = w.tiles[ty][tx];
    if (c == '#') return true;
    if (c == 'D' && !w.doorOpen) return true;
    return false;
}

bool tileSolid(const World& w, int tx, int ty) { return solidTile(w, tx, ty); }

static bool circleHitsWorld(const World& w, float cx, float cy, float r) {
    const int x0 = int(std::floor((cx - r - ROOM_X) / TILE));
    const int x1 = int(std::floor((cx + r - ROOM_X) / TILE));
    const int y0 = int(std::floor((cy - r - ROOM_Y) / TILE));
    const int y1 = int(std::floor((cy + r - ROOM_Y) / TILE));
    for (int ty = y0; ty <= y1; ++ty) {
        for (int tx = x0; tx <= x1; ++tx) {
            if (!solidTile(w, tx, ty)) continue;
            const RectI rc{ROOM_X + tx * TILE, ROOM_Y + ty * TILE, TILE, TILE};
            if (circleHitsRect(cx, cy, r, rc)) return true;
        }
    }
    return false;
}

bool solidAtPoint(const World& w, float x, float y) {
    const int tx = int(std::floor((x - ROOM_X) / TILE));
    const int ty = int(std::floor((y - ROOM_Y) / TILE));
    return solidTile(w, tx, ty);
}

void moveCircle(World& w, float& x, float& y, float r, float dx, float dy) {
    const float len = std::fabs(dx) + std::fabs(dy);
    const int steps = std::max(1, std::min(24, int(std::ceil(len / 4.f))));
    const float sx = dx / steps, sy = dy / steps;
    for (int i = 0; i < steps; ++i) {
        if (!circleHitsWorld(w, x + sx, y, r)) x += sx;
        if (!circleHitsWorld(w, x, y + sy, r)) y += sy;
    }
}

// ---------- 房间瓦片 ----------
static void fillRectTiles(World& w, int tx, int ty, int tw, int th, char c) {
    for (int y = ty; y < ty + th; ++y)
        for (int x = tx; x < tx + tw; ++x)
            if (x > 0 && y > 0 && x < ROOM_COLS - 1 && y < ROOM_ROWS - 1) w.tiles[y][x] = c;
}

static int neighbor(const World& w, int dx, int dy) {
    const auto& room = w.rooms[w.roomIndex];
    for (int i : room.links) {
        const auto& next = w.rooms[i];
        if (next.gx == room.gx + dx && next.gy == room.gy + dy) return i;
    }
    return -1;
}

void buildRoomTiles(World& w, int kind) {
    std::memset(w.tiles, '.', sizeof(w.tiles));
    for (int y = 0; y < ROOM_ROWS; ++y)
        for (int x = 0; x < ROOM_COLS; ++x)
            if (x == 0 || y == 0 || x == ROOM_COLS - 1 || y == ROOM_ROWS - 1) w.tiles[y][x] = '#';

    const int cx = ROOM_COLS / 2, cy = ROOM_ROWS / 2;
    for (int side : {-1, 1}) {
        if (neighbor(w, side, 0) >= 0) {
            const int x = side < 0 ? 0 : ROOM_COLS - 1;
            w.tiles[cy][x] = w.tiles[cy + 1][x] = 'D';
        }
        if (neighbor(w, 0, side) >= 0) {
            const int y = side < 0 ? 0 : ROOM_ROWS - 1;
            w.tiles[y][cx] = w.tiles[y][cx + 1] = 'D';
        }
    }
    // 每层房型不同：第一层保持原样的空旷地窟
    switch (w.depth) {
        case 0:  // 血石地窟：四角短柱
            fillRectTiles(w, 3, 2, 1, 2, '#');
            fillRectTiles(w, ROOM_COLS - 4, 2, 1, 2, '#');
            fillRectTiles(w, 3, ROOM_ROWS - 4, 1, 2, '#');
            fillRectTiles(w, ROOM_COLS - 4, ROOM_ROWS - 4, 1, 2, '#');
            break;
        case 1:  // 蛛巢深渊：两根门柱
            fillRectTiles(w, cx - 5, cy - 3, 2, 6, '#');
            fillRectTiles(w, cx + 4, cy - 3, 2, 6, '#');
            break;
        case 2:  // 枯骨祭坛：断裂十字
            fillRectTiles(w, cx - 1, 2, 2, cy - 4, '#');
            fillRectTiles(w, cx - 1, cy + 3, 2, ROOM_ROWS - 6 - cy, '#');
            fillRectTiles(w, 3, cy - 1, cx - 6, 2, '#');
            fillRectTiles(w, cx + 5, cy - 1, ROOM_COLS - 8 - cx, 2, '#');
            break;
        case 3:  // 熔铁铸庭：四座熔炉
            fillRectTiles(w, 4, 3, 2, 2, '#');
            fillRectTiles(w, ROOM_COLS - 6, 3, 2, 2, '#');
            fillRectTiles(w, 4, ROOM_ROWS - 5, 2, 2, '#');
            fillRectTiles(w, ROOM_COLS - 6, ROOM_ROWS - 5, 2, 2, '#');
            break;
        case 4:  // 丝网回廊：环形柱廊
            for (int i = 0; i < 6; ++i) {
                w.tiles[3][4 + i * 3] = '#';
                w.tiles[ROOM_ROWS - 4][4 + i * 3] = '#';
            }
            break;
        case 5:  // 无冠王庭：对称四柱 + 中央高台
            fillRectTiles(w, cx - 4, cy - 3, 2, 2, '#');
            fillRectTiles(w, cx + 3, cy - 3, 2, 2, '#');
            fillRectTiles(w, cx - 4, cy + 2, 2, 2, '#');
            fillRectTiles(w, cx + 3, cy + 2, 2, 2, '#');
            fillRectTiles(w, cx - 1, cy - 1, 2, 2, '#');
            break;
        default: // 残刃之底：切角
            for (int i = 1; i <= 3; ++i) {
                for (int j = 1; j <= 3; ++j) {
                    if (i + j <= 4) {
                        w.tiles[i][j] = '#';
                        w.tiles[i][ROOM_COLS - 1 - j] = '#';
                        w.tiles[ROOM_ROWS - 1 - i][j] = '#';
                        w.tiles[ROOM_ROWS - 1 - i][ROOM_COLS - 1 - j] = '#';
                    }
                }
            }
            break;
    }
    // 保底：把中央 3x3 清空，玩家永远有落脚点
    fillRectTiles(w, cx - 1, cy - 1, 3, 3, '.');
}

// ---------- 楼层图 ----------
void generateFloor(World& w) {
    w.rooms.clear();
    const int COLS = 5, ROWS = 3;
    auto idxOf = [](int gx, int gy) { return gy * 5 + gx; };
    std::vector<int> cell(COLS * ROWS, -1);

    auto addRoom = [&](int gx, int gy, int kind) {
        RoomNode n;
        n.gx = gx; n.gy = gy; n.kind = kind;
        w.rooms.push_back(n);
        cell[idxOf(gx, gy)] = int(w.rooms.size()) - 1;
        return int(w.rooms.size()) - 1;
    };

    const int startGx = 2, startGy = 1;
    addRoom(startGx, startGy, RK_START);

    const int targetRooms = std::min(9, 5 + w.depth);
    int cx = startGx, cy = startGy;
    int guard = 0;
    while (int(w.rooms.size()) < targetRooms && guard++ < 400) {
        const int dir = w.rng.irange(0, 4);
        int nx = cx, ny = cy;
        if (dir == 0) nx++; else if (dir == 1) nx--; else if (dir == 2) ny++; else ny--;
        if (nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS) continue;
        if (cell[idxOf(nx, ny)] < 0) addRoom(nx, ny, RK_FIGHT);
        cx = nx; cy = ny;
    }
    // 连边：四邻接
    for (int i = 0; i < int(w.rooms.size()); ++i) {
        RoomNode& a = w.rooms[i];
        for (int d = 0; d < 4; ++d) {
            const int nx = a.gx + (d == 0) - (d == 1);
            const int ny = a.gy + (d == 2) - (d == 3);
            if (nx < 0 || ny < 0 || nx >= COLS || ny >= ROWS) continue;
            const int j = cell[idxOf(nx, ny)];
            if (j >= 0 && j != i) {
                bool dup = false;
                for (int k : a.links) if (k == j) dup = true;
                if (!dup) a.links.push_back(j);
            }
        }
    }
    // BFS 找最远房间做 Boss 房
    std::vector<int> d(w.rooms.size(), -1);
    std::queue<int> q;
    d[0] = 0; q.push(0);
    int far = 0;
    while (!q.empty()) {
        const int cur = q.front(); q.pop();
        for (int nb : w.rooms[cur].links)
            if (d[nb] < 0) { d[nb] = d[cur] + 1; q.push(nb); if (d[nb] > d[far]) far = nb; }
    }
    w.rooms[far].kind = RK_BOSS;

    // 特殊房：宝箱 / 商店 / 休息
    std::vector<int> pool;
    for (int i = 1; i < int(w.rooms.size()); ++i)
        if (w.rooms[i].kind == RK_FIGHT) pool.push_back(i);
    if (!pool.empty()) {
        const int ti = pool[w.rng.irange(0, int(pool.size()))];
        w.rooms[ti].kind = RK_TREASURE;
    }
    if (w.depth >= 1 && pool.size() >= 2) {
        int si = pool[w.rng.irange(0, int(pool.size()))];
        if (w.rooms[si].kind == RK_FIGHT) w.rooms[si].kind = RK_SHOP;
    }
    if (pool.size() >= 3) {
        int ri = pool[w.rng.irange(0, int(pool.size()))];
        if (w.rooms[ri].kind == RK_FIGHT) w.rooms[ri].kind = RK_REST;
    }
    w.rooms[0].visited = true;
    w.rooms[0].cleared = w.depth > 0;
}

// ---------- 房间内容 ----------
void spawnRoomContent(World& w) {
    RoomNode& room = w.rooms[w.roomIndex];
    if (room.spawned) return;
    room.spawned = true;

    const int cx = ROOM_X + ROOM_W / 2, cy = ROOM_Y + ROOM_H / 2;
    switch (room.kind) {
        case RK_START:
            if (room.cleared) break;
            [[fallthrough]];
        case RK_FIGHT: {
            const int n = 3 + w.depth + w.rng.irange(0, 2);
            for (int i = 0; i < n; ++i) {
                static constexpr int pool[] = {EN_CORPSE,EN_WISP,EN_CORPSE,EN_WISP,
                    EN_CASTER,EN_CHARGER,EN_SPLITTER,EN_GUARDIAN,EN_CHARGER,EN_GUARDIAN};
                const int sizes[] = {4,5,7,8,10};
                int type = pool[w.rng.irange(0,sizes[std::min(w.depth,4)])];
                float ex=cx, ey=cy;
                for(int tries=0;tries<60;++tries){
                    ex=cx+w.rng.range(-300,300);
                    ey=cy+w.rng.range(-130,130);
                    const float py = room.kind == RK_START ? w.p.y : float(cy);
                    if (dist(ex,ey,cx,py) < 170 || circleHitsWorld(w,ex,ey,21)) continue;
                    if (std::none_of(w.enemies.begin(),w.enemies.end(),[&](const Enemy& e){
                        return dist(ex,ey,e.x,e.y)<e.r+21;
                    })) break;
                }
                spawnEnemy(w,type,ex,ey);
            }
            break;
        }
        case RK_BOSS:
            spawnBoss(w);
            break;
        case RK_TREASURE: {
            Pickup p; p.item = -2; p.x = cx; p.y = cy; p.t = 0;
            w.pickups.push_back(p);
            break;
        }
        case RK_SHOP: {
            for (int i = 0; i < 3; ++i) {
                Pickup p;
                p.item = w.rng.irange(0, IT_COUNT);
                p.price = ITEMS[p.item].price;
                p.x = cx + (i - 1) * 90;
                p.y = cy - 20;
                p.shop = true;
                w.pickups.push_back(p);
            }
            break;
        }
        case RK_REST: {
            Pickup p; p.item = -1; p.x = cx; p.y = cy;
            w.pickups.push_back(p);
            break;
        }
        default: break;
    }
}

void worldOpenRoom(World& w, int roomIndex) {
    if (roomIndex < 0 || roomIndex >= int(w.rooms.size())) return;
    w.roomIndex = roomIndex;
    RoomNode& room = w.rooms[roomIndex];
    room.visited = true;

    w.enemies.clear();
    w.bullets.clear();
    w.waves.clear();
    w.pickups.clear();
    w.parts.clear();
    w.texts.clear();
    w.arcs.clear();
    w.swing.active = false;
    w.trail.clear();

    buildRoomTiles(w, room.kind);
    w.doorOpen = room.cleared;
    spawnRoomContent(w);

    // 从哪个方向来就站在哪一侧
    w.p.x = ROOM_X + ROOM_W * 0.5f;
    w.p.y = ROOM_Y + ROOM_H * 0.5f;
    w.p.vx = w.p.vy = 0;

    switch (room.kind) {
        case RK_BOSS:     w.banner = "守卫房间"; w.bannerT = 2.2f; break;
        case RK_TREASURE: w.banner = "宝箱"; w.bannerT = 1.6f; break;
        case RK_SHOP:     w.banner = "行商"; w.bannerT = 1.6f; break;
        case RK_REST:     w.banner = "刀冢 · 休整"; w.bannerT = 1.6f; break;
        default: break;
    }
}

void tryUseDoor(World& w, float dt) {
    (void)dt;
    if (!w.doorOpen) return;
    const int tx = int(std::floor((w.p.x - ROOM_X) / TILE));
    const int ty = int(std::floor((w.p.y - ROOM_Y) / TILE));
    char here = '.';
    if (tx >= 0 && ty >= 0 && tx < ROOM_COLS && ty < ROOM_ROWS) here = w.tiles[ty][tx];
    if (here != 'D') return;

    const int dx = (tx == ROOM_COLS - 1) - (tx == 0);
    const int dy = (ty == ROOM_ROWS - 1) - (ty == 0);
    const int next = neighbor(w, dx, dy);
    if (next >= 0) worldOpenRoom(w, next);
}
} // namespace cs
