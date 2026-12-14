#include "platform/PpmSink.h"
#include <cstdio>
#include <string>
namespace cs {
bool PpmSink::open(int, int, const char*) { return true; }
void PpmSink::present(const Framebuffer& fb) {
    const bool shoot = (every_ <= 0) || (frame_ % every_ == 0);
    ++frame_;
    if (!shoot) return;
    char path[512];
    std::snprintf(path, sizeof(path), "%s_%04d.ppm", prefix_.c_str(), written_);
    std::FILE* f = std::fopen(path, "wb");
    if (!f) return;
    std::fprintf(f, "P6\n%d %d\n255\n", fb.width(), fb.height());
    const uint32_t* px = fb.data();
    for (int i = 0; i < fb.width() * fb.height(); ++i) {
        const uint32_t c = px[i];
        const unsigned char rgb3[3] = { (unsigned char)((c >> 16) & 0xFF),
                                        (unsigned char)((c >> 8) & 0xFF),
                                        (unsigned char)(c & 0xFF) };
        std::fwrite(rgb3, 1, 3, f);
    }
    std::fclose(f);
    ++written_;
}
} // namespace cs
