#pragma once

#include <cstdint>
#include <map>
#include <string>
#include <vector>

struct AxisRange {
    int min = 0;
    int max = 0;
    int flat = 0;
};

struct PadProfile {
    int acceptButton = 0;
    int backButton = 0;
    int optionsButton = 0;
    int discardButton = 0;
    int leftTriggerAxis = -1;
    int rightTriggerAxis = -1;
    std::map<int, AxisRange> axes;
};

PadProfile makeProfile(int vendor, const std::string &driver, const std::map<int, AxisRange> &axes);

class PadMapper {
public:
    using Actions = std::vector<std::string>;

    explicit PadMapper(PadProfile profile) : m_profile(std::move(profile)) {}

    void event(int type, int code, int value, int64_t now, Actions &out);
    void tick(int64_t now, Actions &out);
    int timeout(int64_t now) const;
    void reset();
    bool viewDown() const { return m_viewDown; }

private:
    double axis(int code, int value) const;
    void trigger(bool &held, bool now, const char *action, int64_t at, Actions &out);
    void hold(const std::string &action, bool down, int64_t now);
    void updateDirection(int64_t now, Actions &out);

    PadProfile m_profile;
    int m_keyX = 0, m_keyY = 0;
    int m_hatX = 0, m_hatY = 0;
    double m_stickX = 0, m_stickY = 0;
    bool m_leftKey = false, m_leftAxis = false, m_leftHeld = false;
    bool m_rightKey = false, m_rightAxis = false, m_rightHeld = false;
    std::string m_direction;
    int64_t m_repeatAt = 0;
    std::string m_held;
    int64_t m_heldRepeatAt = 0;
    bool m_viewDown = false, m_startDown = false, m_chorded = false;
};
