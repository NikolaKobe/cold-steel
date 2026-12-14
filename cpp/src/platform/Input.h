#pragma once
namespace cs {
// 与平台无关的键位：SDL 后端负责映射，headless 可用脚本注入
enum Key {
    K_W, K_A, K_S, K_D,
    K_UP, K_DOWN, K_LEFT, K_RIGHT,
    K_J, K_K, K_R, K_P, K_ESC, K_SPACE, K_COUNT
};

class Input {
public:
    void beginFrame();                 // 帧末调用：把 now 滚动到 prev
    void set(Key k, bool down) { now_[k] = down; }
    bool down(Key k)    const { return now_[k]; }
    bool pressed(Key k) const { return now_[k] && !prev_[k]; }
    bool released(Key k)const { return !now_[k] && prev_[k]; }
    void setMouse(float x, float y, bool btn) { mx_ = x; my_ = y; mouseSeen_ = true; mbtn_ = btn; mbtnDown_ = btn && !mbtnPrev_; mbtnPrev_ = btn; }
    float mouseX() const { return mx_; }
    bool  mouseSeen() const { return mouseSeen_; }
    float mouseY() const { return my_; }
    bool  mouseDownFlag() const { return mbtn_; }
    bool  mouseJustPressed() const { return mbtnDown_; }
    bool quit() const { return quit_; }
    void requestQuit() { quit_ = true; }
private:
    bool now_[K_COUNT]  = {false};
    bool prev_[K_COUNT] = {false};
    float mx_ = 0, my_ = 0;
    bool mbtn_ = false, mbtnPrev_ = false, mbtnDown_ = false, quit_ = false, mouseSeen_ = false;
};
} // namespace cs
