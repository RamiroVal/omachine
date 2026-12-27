#pragma once

#include "pad_mapper.h"

#include <linux/input.h>

#include <string>

struct PadDevice {
    int fd = -1;
    std::string path, name, driver;
    input_id id{};
    std::map<int, AxisRange> axes;
    bool gamepad = false;
    // Steam mirrors each pad as a virtual one; reading both doubles every press.
    bool steamCopy = false;

    bool usable() const { return gamepad && !steamCopy; }
};

// The descriptor is -1 unless the device has gamepad or joystick buttons.
PadDevice openPadDevice(const std::string &event);

std::string padId(const input_id &id);
std::string sdlGuid(const input_id &id);
