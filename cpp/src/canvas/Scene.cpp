#include "game/World.h"
#include <sstream>
#include <iomanip>
namespace cs {
// Serialize one immutable render snapshot. All strings originate in game data.
std::string canvasScene(const World& w) {
    std::ostringstream out;
    out << std::setprecision(7);
    auto list = [&](const char* key, const auto& source, auto row) {
        out << ",\"" << key << "\":[";
        bool first = true;
        for (const auto& value : source) {
            if (!first) out << ',';
            first = false;
            out << '[';
            row(value);
            out << ']';
        }
        out << ']';
    };
    out << "{\"mode\":" << w.mode;
    if (w.mode == GM_TITLE) return out.str() + "}";
    const auto& p = w.p;
    const auto& s = w.swing;
    out << ",\"floor\":" << w.depth+1 << ",\"room\":" << w.roomIndex
        << ",\"time\":" << w.time << ",\"shake\":" << w.shake << ",\"flash\":" << w.flash
        << ",\"open\":" << w.doorOpen << ",\"banner\":{\"text\":" << std::quoted(w.banner)
        << ",\"t\":" << w.bannerT << "},\"coins\":" << p.coins << ",\"kills\":" << p.kills
        << ",\"level\":" << p.level << ",\"xp\":" << p.xp << ",\"xpNext\":" << p.xpNeed
        << ",\"rangeMul\":" << p.reachMul << ",\"moveIdx\":" << s.move
        << ",\"player\":{\"x\":" << p.x << ",\"y\":" << p.y << ",\"hp\":" << p.hp
        << ",\"maxHp\":" << p.maxHp << ",\"aim\":" << p.aim << ",\"invuln\":" << p.invuln
        << ",\"walkT\":" << p.walkT*3 << ",\"moving\":" << (p.vx*p.vx+p.vy*p.vy>1)
        << ",\"cd\":" << p.cooldown << ",\"hurtFlash\":" << p.hurtT << "}"
        << ",\"grid\":[" << ROOM_X+TILE << ',' << ROOM_Y+TILE << ',' << TILE << ','
        << ROOM_COLS-2 << ',' << ROOM_ROWS-2 << "],\"walls\":[";
    bool first = true;
    for(int y=1;y<ROOM_ROWS-1;++y) for(int x=1;x<ROOM_COLS-1;++x) {
        if(w.tiles[y][x]!='#') continue;
        if(!first) out << ',';
        first=false;
        out << '[' << x-1 << ',' << y-1 << ']';
    }
    out << ']';
    if(s.active) out << ",\"swing\":{\"a0\":" << s.baseAng << ",\"t\":" << s.t << ",\"dur\":" << s.dur << "}";
    list("map",w.rooms,[&](const auto& r){out << r.gx << ',' << r.gy << ',' << r.kind << ',' << r.visited;
        for(int i:r.links) out << ',' << i;});
    list("enemies",w.enemies,[&](const auto& e){out << e.x << ',' << e.y << ',' << e.type << ',' << e.r << ',' << e.hp << ',' << e.maxHp << ',' << e.hurtT << ',' << e.id << ',' << e.dead;});
    list("bullets",w.bullets,[&](const auto& b){out << b.x << ',' << b.y << ',' << b.r << ',' << b.color;});
    list("waves",w.waves,[&](const auto& b){out << b.x << ',' << b.y << ',' << b.ang << ',' << b.t << ',' << b.life;});
    list("trail",w.trail,[&](const auto& t){out << t.x << ',' << t.y << ',' << 0.26f-t.life;});
    list("parts",w.parts,[&](const auto& t){out << t.x << ',' << t.y << ',' << t.life << ',' << t.maxLife << ',' << t.color;});
    list("texts",w.texts,[&](const auto& t){out << t.x << ',' << t.y << ',' << t.life << ',' << std::quoted(t.text) << ',' << t.color << ',' << t.scale;});
    auto item = [&](int id){out << id; if(id>=0) out << ',' << std::quoted(ITEMS[id].name) << ',' << std::quoted(ITEMS[id].effect);};
    list("pickups",w.pickups,[&](const auto& t){out << t.x << ',' << t.y << ',' << t.t << ',' << t.price << ','; item(t.item);});
    list("offers",w.offers,item);
    list("inventory",p.inventory,item);
    out << ",\"choice\":" << w.chosenOffer << '}';
    return out.str();
}
}
