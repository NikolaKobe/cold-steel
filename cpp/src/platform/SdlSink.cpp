#include "platform/SdlSink.h"
#if defined(COLDSTEEL_WITH_SDL2)
#include <SDL2/SDL.h>
#include "platform/Input.h"

namespace cs {
struct SdlSink::Impl {
    SDL_Window* win = nullptr;
    SDL_Renderer* ren = nullptr;
    SDL_Texture* tex = nullptr;
    SDL_Event ev;
    // 支持超采样拉伸（像素风用最近邻）
    int w = 0, h = 0;
    float scale = 2.f;
};

bool SdlSink::open(int w, int h, const char* title) {
    if (SDL_Init(SDL_INIT_VIDEO | SDL_INIT_AUDIO | SDL_INIT_EVENTS) != 0) return false;
    impl_ = new Impl();
    impl_->w = w; impl_->h = h;
    impl_->scale = 2.f;
    impl_->win = SDL_CreateWindow(title, SDL_WINDOWPOS_CENTERED, SDL_WINDOWPOS_CENTERED,
                                  int(w * impl_->scale), int(h * impl_->scale), SDL_WINDOW_SHOWN | SDL_WINDOW_RESIZABLE);
    if (!impl_->win) return false;
    impl_->ren = SDL_CreateRenderer(impl_->win, -1, SDL_RENDERER_ACCELERATED | SDL_RENDERER_PRESENTVSYNC);
    if (!impl_->ren) impl_->ren = SDL_CreateRenderer(impl_->win, -1, SDL_RENDERER_SOFTWARE);
    if (!impl_->ren) return false;
    SDL_RenderSetLogicalSize(impl_->ren, w, h);
    SDL_SetHint(SDL_HINT_RENDER_SCALE_QUALITY, "0");
    impl_->tex = SDL_CreateTexture(impl_->ren, SDL_PIXELFORMAT_ARGB8888, SDL_TEXTUREACCESS_STREAMING, w, h);
    return impl_->tex != nullptr;
}

void SdlSink::present(const Framebuffer& fb) {
    if (!impl_) return;
    SDL_UpdateTexture(impl_->tex, nullptr, fb.data(), fb.width() * 4);
    SDL_RenderClear(impl_->ren);
    SDL_RenderCopy(impl_->ren, impl_->tex, nullptr, nullptr);
    SDL_RenderPresent(impl_->ren);
}

void SdlSink::close() {
    if (!impl_) return;
    if (impl_->tex) SDL_DestroyTexture(impl_->tex);
    if (impl_->ren) SDL_DestroyRenderer(impl_->ren);
    if (impl_->win) SDL_DestroyWindow(impl_->win);
    delete impl_; impl_ = nullptr;
    SDL_Quit();
}

void SdlSink::pumpEvents(Input& in) {
    if (!impl_) return;
    while (SDL_PollEvent(&impl_->ev)) {
        SDL_Event& e = impl_->ev;
        if (e.type == SDL_QUIT) quit_ = true;
        if (e.type == SDL_KEYDOWN || e.type == SDL_KEYUP) {
            const bool d = (e.type == SDL_KEYDOWN);
            switch (e.key.keysym.scancode) {
                case SDL_SCANCODE_W: in.set(K_W, d); break;
                case SDL_SCANCODE_A: in.set(K_A, d); break;
                case SDL_SCANCODE_S: in.set(K_S, d); break;
                case SDL_SCANCODE_D: in.set(K_D, d); break;
                case SDL_SCANCODE_UP:    in.set(K_UP, d); break;
                case SDL_SCANCODE_DOWN:  in.set(K_DOWN, d); break;
                case SDL_SCANCODE_LEFT:  in.set(K_LEFT, d); break;
                case SDL_SCANCODE_RIGHT: in.set(K_RIGHT, d); break;
                case SDL_SCANCODE_J: in.set(K_J, d); break;
                case SDL_SCANCODE_K: in.set(K_K, d); break;
                case SDL_SCANCODE_R: in.set(K_R, d); break;
                case SDL_SCANCODE_P: in.set(K_P, d); break;
                case SDL_SCANCODE_SPACE: in.set(K_SPACE, d); break;
                case SDL_SCANCODE_ESCAPE: in.set(K_ESC, d); break;
                default: break;
            }
        }
        if (e.type == SDL_MOUSEMOTION || e.type == SDL_MOUSEBUTTONDOWN || e.type == SDL_MOUSEBUTTONUP) {
            int mx = 0, my = 0;
            SDL_GetMouseState(&mx, &my);
            in.setMouse(float(mx), float(my), (SDL_GetMouseState(&mx, &my) & SDL_BUTTON(SDL_BUTTON_LEFT)) != 0);
        }
    }
}
} // namespace cs
#endif
