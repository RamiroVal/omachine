#pragma once

#include "pad_mapper.h"

#include <cstdint>
#include <functional>

// Pads are read directly, so the lock screen doesn't stop them: this does.
class LockGate {
public:
    explicit LockGate(std::function<bool()> unlocked) : m_unlocked(std::move(unlocked)) {}

    // With no window of Omachine listening, only what opens one is of interest.
    PadMapper::Actions allowed(const PadMapper::Actions &actions, bool listening, int64_t now);

private:
    std::function<bool()> m_unlocked;
    int64_t m_trustedUntil = 0;
};
