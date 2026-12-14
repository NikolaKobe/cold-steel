// 敌人与守卫：AI 状态机各不相同，但都走同一套移动/碰撞/受击流程。
#include "game/World.h"
#include "game/Enemies.h"
#include <algorithm>
#include <cmath>

namespace cs {

void spawnEnemy(World& w, int type, float x, float y) {
    Enemy e;
    e.id = w.nextEnemyId++;
    e.type = type;
    e.x = x; e.y = y;
    struct Stats { float radius,hp,speed,damage; };
    static constexpr Stats stats[] = {
        {8,9,108,.5f}, {14,30,46,.75f}, {12,20,46,.5f}, {32,230,66,1},
        {12,16,58,.5f}, {16,26,52,.5f}, {21,58,36,1}, {8,8,92,.4f}
    };
    const auto& def=stats[type];
    e.r=def.radius;
    e.hp=e.maxHp=def.hp*(1+.38f*w.depth);
    e.speed=def.speed*(1+.045f*w.depth);
    e.damage=std::min(1.5f,def.damage*(1+.12f*w.depth));
    e.contactCd=w.rng.range(0,.4f);
    e.t=w.rng.range(.4f,1.6f);
    e.stateT=w.rng.range(.6f,1.4f);
    e.ang=w.rng.range(0,2*PI);
    // 避免刷在墙里
    for (int i = 0; i < 12 && solidAtPoint(w, e.x, e.y); ++i) {
        e.x += w.rng.range(-30, 30);
        e.y += w.rng.range(-30, 30);
    }
    w.enemies.push_back(e);
}

void spawnBoss(World& w) {
    Enemy e;
    e.id = w.nextEnemyId++;
    e.type = EN_BOSS;
    e.x = ROOM_X + ROOM_W * 0.5f;
    e.y = ROOM_Y + 90.f;
    e.r = 32;
    const int kind=w.depth%3;
    e.hp=e.maxHp=(kind==0?230:kind==1?250:290)+150*w.depth;
    e.speed=kind==0?66:kind==1?54:52;
    e.stateT=1.8f;
    w.enemies.push_back(e);
    w.shake = 10.f;
    w.flash = 0.4f;
}

void enemyDie(World& w, Enemy& e) {
    e.dead = true;
    e.dieT = 0.45f;
    ++w.p.kills;
    ++w.runKills;
    static constexpr int xp[]={3,5,5,40,4,3,7,1};
    const int baseXp=xp[e.type];
    w.combo=std::min(30,w.combo+1);
    w.comboT=3.5f;
    playerGainXp(w, float(baseXp));
    const int coins = (e.type == EN_BOSS) ? 12 + w.depth * 2 : w.rng.irange(0, 3);
    w.p.coins += coins;
    addParticles(w, e.x, e.y, e.type == EN_BOSS ? 60 : 14,
                 e.type == EN_BOSS ? 0xF2C14E : 0xE2454C,
                 e.type == EN_BOSS ? 240 : 130, e.type == EN_BOSS ? 1.1f : 0.5f,
                 e.type == EN_BOSS ? 3 : 2, true);
    if (e.type == EN_BOSS) {
        w.shake = 18.f;
        w.flash = 0.6f;
        addFloatText(w, e.x, e.y - 40, "守卫已斩", 0xF2C14E, 2);
        // 通往下一层的门
        Pickup gate;
        gate.item = -3;
        gate.x = e.x; gate.y = e.y;
        w.pickups.push_back(gate);
        w.doorOpen = true;
    }
}

// Append summons only after iteration so references into enemies stay valid.
void updateEnemies(World& w, float dt) {
    struct Spawn { int type; float x,y; };
    std::vector<Spawn> pending;
    for(auto& e:w.enemies) {
        if(e.dead) {
            if(e.type==EN_SPLITTER && !e.shots) {
                e.shots=1;
                for(int i=0;i<2;++i) pending.push_back({EN_MINI,e.x+w.rng.range(-18,18),e.y+w.rng.range(-18,18)});
            }
            e.dieT-=dt;
            continue;
        }
        e.hurtT=std::max(0.f,e.hurtT-4.5f*dt);
        e.contactCd-=dt;
        float a=std::atan2(w.p.y-e.y,w.p.x-e.x);
        float d=dist(w.p.x,w.p.y,e.x,e.y);
        float mx=0,my=0;
        auto walk=[&](float angle,float factor=1.f){
            mx=std::cos(angle)*e.speed*factor;
            my=std::sin(angle)*e.speed*factor;
        };
        bool boss=e.type==EN_BOSS, rage=e.hp<e.maxHp*.5f;
        int kind=w.depth%3;
        if(boss && (e.sub-=dt)<=0){
            e.sub=kind==0?(rage?3.4f:5.2f):kind==1?(rage?3.6f:5.4f):(rage?4.f:6.f);
            float r=kind==0?70:kind==1?50:60;
            for(int i=0;i<2;++i) pending.push_back({kind==0?EN_WISP:kind==1?EN_MINI:EN_CORPSE,
                e.x+w.rng.range(-r,r),e.y+w.rng.range(-r,r)});
            addFloatText(w,e.x,e.y-50,kind==0?"召唤":kind==1?"孵化":"唤骨",0xE0A04A,1);
        }
        if(e.type==EN_CHARGER || (boss && kind==0)){
            e.stateT-=dt;
            if(!e.phase){
                walk(a,boss?(rage?1.45f:1.f):.6f);
                if(e.stateT<=0){e.phase=1;e.stateT=boss?.65f:.6f;e.chargeDir=a;}
            }else if(e.phase==1){
                if(!boss)e.chargeDir=a;
                if(e.stateT<=0){
                    e.phase=2;e.stateT=boss?.5f:.42f;
                    float speed=boss?430*(rage?1.45f:1.f):400;
                    e.vx=std::cos(e.chargeDir)*speed;
                    e.vy=std::sin(e.chargeDir)*speed;
                    if(boss)w.shake=std::max(w.shake,8.f);
                }
            }else if(e.stateT<=0){
                e.phase=e.phase==2?3:0;
                e.stateT=e.phase?(boss?.55f:.9f):(boss?(rage?1.1f:1.7f):1.4f);
            }
            e.flash=e.phase==1;
        }else if(boss){
            if(kind==1){
                if(d<120)walk(a+PI);
                else if(d>210)walk(a);
                else walk(a+PI/2,.6f);
            }else{
                walk(a,d>240?1.f:.4f);
                if((e.teleport-=dt)<=0){
                    e.teleport=rage?2.6f:4.f;
                    for(int i=0;i<60;++i){
                        float x=SCREEN_W/2+w.rng.range(-300,300), y=SCREEN_H/2+w.rng.range(-130,130);
                        if(dist(x,y,w.p.x,w.p.y)<170 || solidAtPoint(w,x,y))continue;
                        addParticles(w,e.x,e.y,16,0x8FD3D8,180,.4f,2,true);
                        e.x=x;e.y=y;
                        addParticles(w,x,y,16,0x8FD3D8,180,.4f,2,true);
                        break;
                    }
                }
            }
            if((e.shoot-=dt)<=0){
                e.shoot=kind==1?(rage?1.7f:2.5f):(rage?1.8f:2.7f);
                int n=kind==1?(rage?14:10):12;
                float offset=w.rng.range(0,2*PI);
                for(int i=0;i<n;++i)spawnBullet(w,e.x,e.y,offset+2*PI*i/n,kind==1?145:150,.5f,kind==1?0xB45FD6:0x7FC8D6);
            }
        }else if(e.type==EN_CASTER){
            if(d<155)walk(a+PI);
            else if(d>235)walk(a);
            else walk(a+PI/2,.5f);
            if((e.t-=dt)<=0 && e.tele<=0){e.tele=.45f;e.t=1.7f;}
            if(e.tele>0 && (e.tele-=dt)<=0)
                spawnBullet(w,e.x+14*std::cos(a),e.y+14*std::sin(a),a,175,.5f,0x9FC2D8);
        }else if(e.type==EN_WISP){
            e.t+=dt;
            walk(a+.85f*std::sin(e.t*9+e.ang));
        }else if(e.type==EN_GUARDIAN)walk(a);
        else walk(a+.25f*std::sin(w.time*6+e.ang));
        moveCircle(w,e.x,e.y,e.r,(mx+e.vx)*dt,(my+e.vy)*dt);
        e.vx*=std::exp(-6*dt);e.vy*=std::exp(-6*dt);
        if(e.contactCd<=0 && dist(e.x,e.y,w.p.x,w.p.y)<e.r+w.p.r+1){
            playerHurt(w,e.damage);e.contactCd=.85f;
        }
    }
    for(auto m:pending)spawnEnemy(w,m.type,m.x,m.y);
    w.enemies.erase(std::remove_if(w.enemies.begin(),w.enemies.end(),
        [](const Enemy& e){return e.dead && e.dieT<=0;}),w.enemies.end());
}

bool roomEmpty(const World& w) {
    for (const auto& e : w.enemies) if (!e.dead) return false;
    return true;
}
} // namespace cs
