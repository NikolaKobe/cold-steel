#pragma once
namespace cs {
class Framebuffer;
struct World;
void renderFrame(World& w, Framebuffer& fb);
void renderHud(World& w, Framebuffer& fb);
void renderTitle(World& w, Framebuffer& fb);
} // namespace cs
