#include "game/World.h"
#include <algorithm>
namespace cs { std::string canvasScene(const World&); }
using namespace cs;
static std::string snapshot;
extern "C" unsigned sceneSize() { return snapshot.size(); }
extern "C" const char* step(double dt, unsigned mask, float x, float y, int button, int command) {
    static World world;
    static Input input;
    static double acc=0;
    world.in=&input;
    acc=std::min(double(FIXED_DT)*MAX_STEPS_PER_FRAME,acc+dt);
    if(command==1 && (world.mode==GM_TITLE || world.mode==GM_WIN || world.mode==GM_OVER))
        worldStartRun(world,world.seed);
    if(command==2 && world.mode==GM_PAUSE) world.mode=GM_TITLE;
    if(command>=3 && command<=4 && world.mode==GM_ITEM_PICK) {
        world.chosenOffer=command-3;
        mask|=1u<<K_SPACE;
    }
    for(int i=0;i<K_COUNT;++i) input.set(Key(i),(mask>>i)&1);
    if(button>=0) input.setMouse(x,y,button!=0);
    while(acc>=FIXED_DT) {
        worldUpdate(world,FIXED_DT);
        input.beginFrame();
        acc-=FIXED_DT;
    }
    snapshot=canvasScene(world);
    return snapshot.data();
}
