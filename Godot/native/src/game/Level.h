#pragma once
namespace cs {
struct World;
void generateFloor(World& w);
void buildRoomTiles(World& w, int kind);
void spawnRoomContent(World& w);
bool tileSolid(const World& w, int tx, int ty);
bool solidAtPoint(const World& w, float x, float y);
void moveCircle(World& w, float& x, float& y, float r, float dx, float dy);
void tryUseDoor(World& w, float dt);
void worldOpenRoom(World& w, int roomIndex);
} // namespace cs
