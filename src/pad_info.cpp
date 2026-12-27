#include "pad_info.h"

#include "pad_device.h"

#include <dirent.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <vector>

namespace {
// The kernel's names; BTN_X and BTN_Y are its aliases of BTN_NORTH and BTN_WEST.
const std::map<int, const char *> kKeys{
    {BTN_SOUTH, "BTN_SOUTH"}, {BTN_EAST, "BTN_EAST"}, {BTN_C, "BTN_C"}, {BTN_NORTH, "BTN_NORTH/BTN_X"},
    {BTN_WEST, "BTN_WEST/BTN_Y"}, {BTN_Z, "BTN_Z"}, {BTN_TL, "BTN_TL"}, {BTN_TR, "BTN_TR"}, {BTN_TL2, "BTN_TL2"},
    {BTN_TR2, "BTN_TR2"}, {BTN_SELECT, "BTN_SELECT"}, {BTN_START, "BTN_START"}, {BTN_MODE, "BTN_MODE"},
    {BTN_THUMBL, "BTN_THUMBL"}, {BTN_THUMBR, "BTN_THUMBR"}, {BTN_DPAD_UP, "BTN_DPAD_UP"},
    {BTN_DPAD_DOWN, "BTN_DPAD_DOWN"}, {BTN_DPAD_LEFT, "BTN_DPAD_LEFT"}, {BTN_DPAD_RIGHT, "BTN_DPAD_RIGHT"},
    {KEY_HOMEPAGE, "KEY_HOMEPAGE"}};
const std::map<int, const char *> kAxes{
    {ABS_X, "ABS_X"}, {ABS_Y, "ABS_Y"}, {ABS_Z, "ABS_Z"}, {ABS_RX, "ABS_RX"}, {ABS_RY, "ABS_RY"}, {ABS_RZ, "ABS_RZ"},
    {ABS_GAS, "ABS_GAS"}, {ABS_BRAKE, "ABS_BRAKE"}, {ABS_HAT0X, "ABS_HAT0X"}, {ABS_HAT0Y, "ABS_HAT0Y"}};

struct Shown {
    PadDevice device;
    PadMapper mapper;
    std::map<int, int> rest;
    std::map<int, bool> moved;
};

void describe(const PadDevice &device)
{
    printf("%s\n  ID        %s\n  Driver    %s\n  SDL GUID  %s\n  Status    %s\n\n", device.name.c_str(),
           padId(device.id).c_str(), device.driver.empty() ? "none" : device.driver.c_str(), sdlGuid(device.id).c_str(),
           device.steamCopy   ? "Steam's virtual copy of another gamepad: ignored"
           : !device.gamepad ? "not supported: its buttons need a mapping"
                             : "supported");
}

void print(const char *kind, const std::map<int, const char *> &names, const input_event &event, const PadMapper::Actions &actions)
{
    const auto name = names.find(event.code);
    printf("  %-16s %s %-4d value %-7d", name == names.end() ? "?" : name->second, kind, event.code, event.value);
    for (const std::string &action : actions)
        printf(" -> %s", action.c_str());
    putchar('\n');
}

void show(Shown &pad, const input_event &event)
{
    PadMapper::Actions actions;
    if (pad.device.usable())
        pad.mapper.event(event.type, event.code, event.value, 0, actions);
    if (event.type == EV_KEY && (event.value == 1 || !actions.empty())) {
        print("button", kKeys, event, actions);
    } else if (event.type == EV_ABS) {
        const auto range = pad.device.axes.find(event.code);
        if (range == pad.device.axes.end())
            return;
        // Sticks are never still: only a clear move from where the axis rested counts.
        const bool moved = std::abs(event.value - pad.rest[event.code]) * 5 > (range->second.max - range->second.min) * 2;
        if ((moved && !pad.moved[event.code]) || !actions.empty())
            print("axis  ", kAxes, event, actions);
        pad.moved[event.code] = moved;
    }
}
}

int showPadInfo()
{
    setvbuf(stdout, nullptr, _IOLBF, 0);
    std::vector<std::string> events;
    if (DIR *folder = opendir("/dev/input")) {
        while (const dirent *entry = readdir(folder)) {
            if (std::string(entry->d_name).rfind("event", 0) == 0)
                events.emplace_back(entry->d_name);
        }
        closedir(folder);
    }
    std::sort(events.begin(), events.end());

    std::vector<Shown> pads;
    for (const std::string &event : events) {
        PadDevice device = openPadDevice(event);
        if (device.fd < 0)
            continue;
        describe(device);
        if (device.steamCopy) {
            close(device.fd);
            continue;
        }
        Shown pad{device, PadMapper(makeProfile(device.id.vendor, device.driver, device.axes)), {}, {}};
        for (const auto &[code, range] : device.axes) {
            input_absinfo info{};
            ioctl(device.fd, EVIOCGABS(code), &info);
            pad.rest[code] = info.value;
        }
        pads.push_back(std::move(pad));
    }
    if (pads.empty()) {
        puts("No gamepad found.");
        return 1;
    }

    puts("Press every button, pull the triggers and move the sticks. Ctrl+C to finish.");
    puts("If nothing shows, close Omachine first: it keeps the gamepad for itself.\n");
    std::vector<pollfd> watched;
    for (const Shown &pad : pads)
        watched.push_back({pad.device.fd, POLLIN, 0});
    for (;;) {
        if (poll(watched.data(), watched.size(), -1) < 0)
            return 1;
        bool connected = false;
        for (size_t i = 0; i < pads.size(); ++i) {
            input_event events[64];
            ssize_t size = -1;
            while (watched[i].revents && (size = read(pads[i].device.fd, events, sizeof events)) > 0) {
                for (size_t at = 0; at < size_t(size) / sizeof(input_event); ++at)
                    show(pads[i], events[at]);
            }
            if (watched[i].revents && size <= 0 && errno != EAGAIN && errno != EINTR)
                watched[i].fd = -1;
            connected = connected || watched[i].fd >= 0;
        }
        if (!connected) {
            puts("The gamepad was disconnected.");
            return 0;
        }
    }
}
