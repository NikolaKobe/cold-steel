#pragma once
// 世界状态与各子系统接口：所有 struct 集中于此，各 .cpp 只实现其中一块。
#include <string>
#include <vector>
#include "core/Types.h"
#include "core/Rng.h"
#include "game/Config.h"
#include "platform/Input.h"

namespace cs {

class Framebuffer;

// ---------------- 招式 ----------------
enum MoveId { MV_SLASH, MV_THRUST, MV_SPIN, MV_MOON, MV_COUNT };
struct MoveDef {
    const char* name;
    const char* desc;
    float dmg, cd, arcDeg, range, kb, swingTime, lunge;
    bool  wave;
    int   unlockLevel;
};
extern const MoveDef KATANA_MOVES[MV_COUNT];

// ---------------- 楼层主题 ----------------
struct Theme {
    const char* name;
    u32 wallA, wallB, wallEdge;
    u32 floorA, floorB, floorLine;
    u32 accent, glow;
};
extern const Theme THEMES[MAX_DEPTH];

// ---------------- 道具 ----------------
enum ItemId { IT_LIFESTEAL, IT_REACH, IT_BLADE, IT_HEART, IT_CRIT, IT_SWIFT, IT_BOOTS, IT_FROST, IT_COUNT };
struct ItemDef { const char* name; const char* effect; const char* flavor; u32 color; int price; };
extern const ItemDef ITEMS[IT_COUNT];

enum EnemyType { EN_WISP, EN_CHARGER, EN_CASTER, EN_BOSS, EN_CORPSE, EN_SPLITTER, EN_GUARDIAN, EN_MINI };
enum RoomKind  { RK_START, RK_FIGHT, RK_TREASURE, RK_SHOP, RK_BOSS, RK_REST };
enum GameMode  { GM_TITLE, GM_PLAY, GM_PAUSE, GM_ITEM_PICK, GM_OVER, GM_WIN };

struct TrailPt { float x, y, life; };

struct Swing {
    bool  active = false;
    int   move = 0;
    float t = 0, dur = 0.32f;
    int dir = -1;
    float baseAng = 0;
    float angFrom = 0, angTo = 0;
    bool  firedWave = false;
    bool  resolved = false;
    int   hitCount = 0;
    std::vector<int> hitIds;
};

struct PlayerState {
    float x = 0, y = 0, vx = 0, vy = 0, r = PLAYER_R;
    float hp = PLAYER_HP, maxHp = PLAYER_HP;
    float speed = PLAYER_SPEED;
    float invuln = 0, hurtT = 0;
    float aim = -PI * 0.5f;
    int   level = 1;
    float xp = 0, xpNeed = XP_BASE;
    int   coins = 0, kills = 0;
    int   moveIdx = 0;
    float lastAttack = -99.f;
    float cooldown = 0;
    float lungeT = 0, lungeX = 0, lungeY = 0;
    float swingK = 0;         // 0..1 挥刀进度(用于身体动画)
    float walkT = 0;
    float bladeGlow = 0;      // 刀身闪烁相位
    // 被动
    float lifesteal = 0, reachMul = 1, dmgMul = 1, speedMul = 1, critChance = 0.1f, swiftMul = 1;
    std::vector<int> inventory;
    int   extraWaves = 0;
    bool  dead = false;
    float deadT = 0;
};

struct Enemy {
    int   id = 0, type = EN_WISP;
    float x = 0, y = 0, vx = 0, vy = 0, r = 12;
    float hp = 20, maxHp = 20;
    float t = 0, stateT = 0, ang = 0;
    float hurtT = 0, dieT = 0;
    bool  dead = false;
    float contactCd = 0, speed = 0, damage = 1, tele = 0, sub = 5.5f, shoot = 2.2f, teleport = 4;
    int phase = 0;
    float chargeDir = 0, chargeSpeed = 0;
    float aim = 0;
    int   shots = 0;
    bool  flash = false;
};

struct Bullet { float x = 0, y = 0, vx = 0, vy = 0, r = 6, t = 0; float dmg = 1; float life = 3; bool dead = false; u32 color = 0xFF66E0F2; };
struct Wave   { std::vector<int> hitIds; float x = 0, y = 0, vx = 0, vy = 0, ang = 0, t = 0; float life = WAVE_LIFE; float dmg = 20; int pierce = 99; float scale = 1; bool dead = false; };
struct Pickup { int item = 0; float x = 0, y = 0, t = 0; int price = 0; bool shop = false; bool taken = false; };
struct Particle { float x = 0, y = 0, vx = 0, vy = 0, life = 0.5f, maxLife = 0.5f, size = 2, drag = 2; u32 color = 0xFFFFFFFF; bool glow = false; };
struct FloatText { float x = 0, y = 0, vy = -22, life = 0.8f; std::string text; u32 color = 0xFFFFFFFF; int scale = 1; };
struct ArcFx { float x = 0, y = 0, ang = 0, arc = 0, range = 0, life = 0.2f, maxLife = 0.2f, width = 2; u32 color = 0xFFFFFFFF; };

struct RoomNode {
    int gx = 0, gy = 0, kind = RK_FIGHT;
    std::vector<int> links;
    bool cleared = false, visited = false, spawned = false;
};

struct World {
    Rng   rng{1337};
    Input* in = nullptr;
    float time = 0;
    GameMode mode = GM_TITLE;
    float shake = 0, flash = 0, hitStop = 0;
    float intro = 0;
    std::string banner; float bannerT = 0;

    PlayerState p;
    Swing swing;
    std::vector<TrailPt> trail;

    std::vector<Enemy> enemies;
    int nextEnemyId = 1;
    std::vector<Bullet>   bullets;
    std::vector<Wave>     waves;
    std::vector<Pickup>   pickups;
    std::vector<Particle> parts;
    std::vector<FloatText> texts;
    std::vector<ArcFx>    arcs;

    int depth = 0;
    std::vector<RoomNode> rooms;
    int roomIndex = 0;
    char tiles[ROOM_ROWS][ROOM_COLS] = {};
    bool doorOpen = false;
    float roomClearT = 0;

    std::vector<int> offers;
    int chosenOffer = 0;

    int combo = 0;
    float comboT = 0;
    int runKills = 0;
    float runTime = 0;
    int seed = 1337;
};

// ---------------- 流程 ----------------
void worldStartRun(World& w, int seed);
void worldUpdate(World& w, float dt);
void worldNextDepth(World& w);
void worldOpenRoom(World& w, int roomIndex);

// ---------------- 楼层 ----------------
void generateFloor(World& w);
void buildRoomTiles(World& w, int kind);
void spawnRoomContent(World& w);
bool tileSolid(const World& w, int tx, int ty);
bool solidAtPoint(const World& w, float x, float y);
void moveCircle(World& w, float& x, float& y, float r, float dx, float dy);
void tryUseDoor(World& w, float dt);

// ---------------- 玩家 ----------------
void playerUpdate(World& w, float dt);
void playerTryAttack(World& w);
void playerHurt(World& w, float dmg);
void playerGainXp(World& w, float amount);
int  unlockedMoveCount(const World& w);

// ---------------- 战斗 ----------------
void startSwing(World& w, int move);
void updateSwing(World& w, float dt);
void applySwingDamage(World& w);
void fireSwordWave(World& w);
void updateWaves(World& w, float dt);
void damageEnemy(World& w, int idx, float dmg, float kbx, float kby, bool crit);
void bladeTip(const World& w, float& outX, float& outY, float& outAng);

// ---------------- 敌人 ----------------
void spawnEnemy(World& w, int type, float x, float y);
void updateEnemies(World& w, float dt);
void spawnBoss(World& w);
void enemyDie(World& w, Enemy& e);

// ---------------- 弹幕 ----------------
void spawnBullet(World& w, float x, float y, float ang, float speed, float dmg, u32 color);
void updateBullets(World& w, float dt);

// ---------------- 道具 ----------------
void applyItem(World& w, int itemId);
void offerItems(World& w);
void updatePickups(World& w, float dt);

// ---------------- 特效 ----------------
void addParticles(World& w, float x, float y, int count, u32 color, float speed, float life, float size, bool glow);
void addFloatText(World& w, float x, float y, const std::string& s, u32 color, int scale = 1);
void addArc(World& w, float x, float y, float ang, float arc, float range, float life, u32 color, float width);
void updateEffects(World& w, float dt);

// ---------------- 渲染 ----------------
void renderFrame(World& w, Framebuffer& fb);
void renderTitle(World& w, Framebuffer& fb);
} // namespace cs
