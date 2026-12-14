#include "platform/Input.h"
namespace cs {
void Input::beginFrame() {
    for (int i = 0; i < K_COUNT; ++i) prev_[i] = now_[i];
}
} // namespace cs
