#include "pad_mapper.h"

#include <linux/input.h>

#include <algorithm>
#include <cmath>

namespace {
constexpr int kFirstRepeat = 400;
constexpr int kNextRepeat = 110;
constexpr double kStickOn = 0.55;
constexpr double kStickOff = 0.35;
constexpr double kTriggerOn = 0.5;
constexpr double kTriggerOff = 0.3;
}

PadProfile makeProfile(int vendor, const std::string &driver, const std::map<int, AxisRange> &axes)
{
    PadProfile profile;
    profile.axes = axes;
    // These drivers report the left button as BTN_X, which has the number of BTN_NORTH.
    const bool swapped = vendor == 0x045e || driver == "xpad" || driver.rfind("xone", 0) == 0 || driver == "hid-steam";
    // Nintendo's A is on the right and its X on top; there, players go by the letters.
    const bool nintendo = vendor == 0x057e || driver == "nintendo";
    profile.acceptButton = nintendo ? BTN_EAST : BTN_SOUTH;
    profile.backButton = nintendo ? BTN_SOUTH : BTN_EAST;
    profile.optionsButton = swapped || nintendo ? BTN_NORTH : BTN_WEST;
    profile.discardButton = swapped || nintendo ? BTN_WEST : BTN_NORTH;
    // Over Bluetooth, Xbox pads use brake and gas as triggers and Z and RZ as the
    // right stick.
    if (axes.count(ABS_BRAKE) && axes.count(ABS_GAS)) {
        profile.leftTriggerAxis = ABS_BRAKE;
        profile.rightTriggerAxis = ABS_GAS;
    } else if (axes.count(ABS_RX) && axes.count(ABS_RY) && axes.count(ABS_Z) && axes.count(ABS_RZ)) {
        profile.leftTriggerAxis = ABS_Z;
        profile.rightTriggerAxis = ABS_RZ;
    }
    return profile;
}

double PadMapper::axis(int code, int value) const
{
    const auto it = m_profile.axes.find(code);
    if (it == m_profile.axes.end() || it->second.max <= it->second.min)
        return 0;
    const AxisRange &range = it->second;
    return double(value - range.min) / (range.max - range.min);
}

void PadMapper::hold(const std::string &action, bool down, int64_t now)
{
    if (down) {
        m_held = action;
        m_heldRepeatAt = now + kFirstRepeat;
    } else if (m_held == action) {
        m_held.clear();
    }
}

void PadMapper::trigger(bool &held, bool now, const char *action, int64_t at, Actions &out)
{
    if (now != held)
        hold(action, now, at);
    if (now && !held)
        out.emplace_back(action);
    held = now;
}

void PadMapper::event(int type, int code, int value, int64_t now, Actions &out)
{
    if (type == EV_KEY) {
        const bool down = value == 1;
        if (code == BTN_TL2 || code == BTN_TR2) {
            (code == BTN_TL2 ? m_leftKey : m_rightKey) = value != 0;
        } else if (code >= BTN_DPAD_UP && code <= BTN_DPAD_RIGHT) {
            if (code == BTN_DPAD_LEFT || code == BTN_DPAD_RIGHT)
                m_keyX = value ? (code == BTN_DPAD_LEFT ? -1 : 1) : 0;
            else
                m_keyY = value ? (code == BTN_DPAD_UP ? -1 : 1) : 0;
            updateDirection(now, out);
            return;
        } else if (code == BTN_TL || code == BTN_TR) {
            if (code == BTN_TR && down && m_viewDown) {
                out.emplace_back("screenshot");
                return;
            }
            const char *action = code == BTN_TL ? "prevTab" : "nextTab";
            if (down)
                out.emplace_back(action);
            hold(action, value != 0, now);
            return;
        } else if (code == BTN_SELECT || code == BTN_START) {
            const bool view = code == BTN_SELECT;
            bool &held = view ? m_viewDown : m_startDown;
            const bool other = view ? m_startDown : m_viewDown;
            if (down && other) {
                out.emplace_back("tools");
                m_chorded = true;
            } else if (down) {
                m_chorded = false;
            } else if (!view && held && value == 0 && !m_chorded) {
                out.emplace_back("menu");
            }
            held = value != 0;
            return;
        } else if (down) {
            if (code == m_profile.optionsButton)
                out.emplace_back("options");
            else if (code == m_profile.discardButton)
                out.emplace_back("discard");
            else if (code == m_profile.acceptButton)
                out.emplace_back("accept");
            else if (code == m_profile.backButton)
                out.emplace_back("back");
            else if (code == BTN_MODE || code == KEY_HOMEPAGE)
                out.emplace_back("guide");
            return;
        } else {
            return;
        }
    } else if (type == EV_ABS) {
        if (code == ABS_HAT0X || code == ABS_HAT0Y) {
            (code == ABS_HAT0X ? m_hatX : m_hatY) = (value > 0) - (value < 0);
            updateDirection(now, out);
            return;
        }
        if (code == ABS_X || code == ABS_Y) {
            (code == ABS_X ? m_stickX : m_stickY) = axis(code, value) * 2 - 1;
            updateDirection(now, out);
            return;
        }
        if (code == m_profile.leftTriggerAxis)
            m_leftAxis = axis(code, value) > (m_leftAxis ? kTriggerOff : kTriggerOn);
        else if (code == m_profile.rightTriggerAxis)
            m_rightAxis = axis(code, value) > (m_rightAxis ? kTriggerOff : kTriggerOn);
        else
            return;
    } else {
        return;
    }
    trigger(m_leftHeld, m_leftKey || m_leftAxis, "prevLetter", now, out);
    trigger(m_rightHeld, m_rightKey || m_rightAxis, "nextLetter", now, out);
}

void PadMapper::updateDirection(int64_t now, Actions &out)
{
    std::string direction;
    const int x = m_keyX ? m_keyX : m_hatX;
    const int y = m_keyY ? m_keyY : m_hatY;
    if (x || y) {
        direction = x ? (x < 0 ? "left" : "right") : (y < 0 ? "up" : "down");
    } else {
        const double limit = m_direction.empty() ? kStickOn : kStickOff;
        if (std::max(std::abs(m_stickX), std::abs(m_stickY)) > limit) {
            direction = std::abs(m_stickX) >= std::abs(m_stickY) ? (m_stickX < 0 ? "left" : "right")
                                                                 : (m_stickY < 0 ? "up" : "down");
        }
    }
    if (direction == m_direction)
        return;
    m_direction = direction;
    if (!direction.empty()) {
        out.push_back(direction);
        m_repeatAt = now + kFirstRepeat;
    }
}

void PadMapper::tick(int64_t now, Actions &out)
{
    if (!m_direction.empty() && now >= m_repeatAt) {
        out.push_back(m_direction);
        m_repeatAt = now + kNextRepeat;
    }
    if (!m_held.empty() && now >= m_heldRepeatAt) {
        out.push_back("+" + m_held);
        m_heldRepeatAt = now + kNextRepeat;
    }
}

int PadMapper::timeout(int64_t now) const
{
    int64_t next = -1;
    const auto consider = [&next](bool pending, int64_t at) {
        if (pending && (next < 0 || at < next))
            next = at;
    };
    consider(!m_direction.empty(), m_repeatAt);
    consider(!m_held.empty(), m_heldRepeatAt);
    return next < 0 ? -1 : int(std::max<int64_t>(0, next - now));
}

void PadMapper::reset()
{
    *this = PadMapper(std::move(m_profile));
}
