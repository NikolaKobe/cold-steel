#include "game/World.h"
#include "game/Items.h"
#include <algorithm>

namespace cs {

const ItemDef ITEMS[IT_COUNT] = {
    // name          effect                  flavor                                  color        price
    { "吸血指环",   "命中吸血 5%",          "戒面永远擦不干净。",                   0xE2454C, 12 },
    { "长臂护腕",   "攻击距离 +16%",        "多出半寸，就是生与死的距离。",         0xF0C56B, 12 },
    { "霜纹玉",     "伤害 +15%",            "刀锋过处，寒气凝成白线。",             0x8FC8FF, 14 },
    { "铁护心",     "生命上限 +1 并回满",   "沉甸甸的，但值得戴着。",               0xE2454C, 16 },
    { "暴虐之瞳",   "暴击率 +8%",           "它一直睁着，从不眨眼。",               0xA98BFF, 12 },
    { "迅捷之心",   "攻速 +12%",            "心跳比刀更快。",                       0x7FD8A8, 13 },
    { "踏雪靴",     "移速 +12%",            "雪地上只留一道浅痕。",                 0xB9E4FF, 10 },
    { "霜纹符",     "剑气额外弹 +1",        "一刀之后，还有一刀。",                 0x66E0F2, 18 },
};

void applyItem(World& w, int id) {
    if (id < 0 || id >= IT_COUNT) return;
    w.p.inventory.push_back(id);
    switch (id) {
        case IT_LIFESTEAL: w.p.lifesteal += 0.05f; break;
        case IT_REACH:     w.p.reachMul += 0.16f;  break;
        case IT_BLADE:     w.p.dmgMul += 0.15f;    break;
        case IT_HEART:
            if (w.p.maxHp < MAX_HP_CAP) w.p.maxHp += 1;
            w.p.hp = w.p.maxHp;
            break;
        case IT_CRIT:      w.p.critChance += 0.08f; break;
        case IT_SWIFT:     w.p.swiftMul += 0.12f;   break;
        case IT_BOOTS:     w.p.speedMul += 0.12f;   break;
        case IT_FROST:     w.p.extraWaves += 1;     break;
        default: break;
    }
    // 拿到道具的反哺特效
    addParticles(w, w.p.x, w.p.y, 26, ITEMS[id].color, 130, 0.7f, 2, true);
    addFloatText(w, w.p.x, w.p.y - 26, std::string("获得 ") + ITEMS[id].name, ITEMS[id].color, 1);
    w.flash = std::max(w.flash, 0.25f);
}

void offerItems(World& w) {
    w.offers.clear();
    w.chosenOffer = 0;
    // 随机两件不重复道具
    int a = w.rng.irange(0, IT_COUNT), b = w.rng.irange(0, IT_COUNT);
    if (b == a) b = (a + 1) % IT_COUNT;
    w.offers.push_back(a);
    w.offers.push_back(b);
    w.mode = GM_ITEM_PICK;
}

void updatePickups(World& w, float dt) {
    for (auto& pk : w.pickups) {
        pk.t += dt;
        if (pk.taken) continue;
        const float d = dist(pk.x, pk.y, w.p.x, w.p.y);
        if (pk.item == -3) {           // 通往下一层
            if (d < 34) { worldNextDepth(w); return; }
            continue;
        }
        if (pk.item == -2) {           // 宝箱：两件里选一件
            if (d < 34 && w.mode == GM_PLAY) { pk.taken = true; offerItems(w); }
            continue;
        }
        if (pk.shop) {
            if (d < 34 && w.in && w.in->pressed(K_J) && w.p.coins >= pk.price) {
                w.p.coins -= pk.price;
                applyItem(w, pk.item);
                pk.taken = true;
            }
        } else if (d < 30) {
            if (pk.item >= 0) applyItem(w, pk.item);
            else { w.p.hp = std::min(w.p.maxHp, w.p.hp + 1); addFloatText(w, w.p.x, w.p.y - 24, "回复 1 点生命", 0x7FD8A8, 1); }
            pk.taken = true;
        }
    }
    w.pickups.erase(std::remove_if(w.pickups.begin(), w.pickups.end(),
                    [](const Pickup& p) { return p.taken; }), w.pickups.end());
}
} // namespace cs
