#include "lock_gate.h"

#include <set>

namespace {
constexpr int64_t kTrust = 250;

bool onlyMoves(const std::string &action)
{
    static const std::set<std::string> moves{"left", "right", "up", "down", "prevTab", "nextTab", "prevLetter", "nextLetter"};
    return action.front() == '+' || moves.count(action);
}
}

PadMapper::Actions LockGate::allowed(const PadMapper::Actions &actions, bool listening, int64_t now)
{
    PadMapper::Actions out;
    for (const std::string &action : actions) {
        if (!listening && action != "guide" && action != "tools" && action != "screenshot")
            continue;
        if (!onlyMoves(action) || now >= m_trustedUntil) {
            const bool unlocked = m_unlocked();
            m_trustedUntil = unlocked ? now + kTrust : 0;
            if (!unlocked)
                break;
        }
        out.push_back(action);
    }
    return out;
}
