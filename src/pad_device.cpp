#include "pad_device.h"

#include <fcntl.h>
#include <sys/ioctl.h>
#include <unistd.h>

#include <array>
#include <cstdio>
#include <cstring>

namespace {
template<size_t N>
bool has(const std::array<uint8_t, N> &bits, int code)
{
    return bits[code / 8] >> (code % 8) & 1;
}

std::string driverOf(const std::string &event)
{
    char target[512];
    const std::string link = "/sys/class/input/" + event + "/device/device/driver";
    const ssize_t length = readlink(link.c_str(), target, sizeof target - 1);
    if (length <= 0)
        return {};
    target[length] = 0;
    const char *slash = strrchr(target, '/');
    return slash ? slash + 1 : target;
}
}

PadDevice openPadDevice(const std::string &event)
{
    PadDevice device;
    device.path = "/dev/input/" + event;
    const int fd = open(device.path.c_str(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0)
        return device;

    std::array<uint8_t, KEY_CNT / 8> keys{};
    std::array<uint8_t, ABS_CNT / 8> axes{};
    ioctl(fd, EVIOCGBIT(EV_KEY, keys.size()), keys.data());
    ioctl(fd, EVIOCGBIT(EV_ABS, axes.size()), axes.data());
    bool buttons = false;
    for (int code = BTN_JOYSTICK; code < BTN_DIGI; ++code)
        buttons = buttons || has(keys, code);
    if (!buttons || !has(axes, ABS_X) || !has(axes, ABS_Y)) {
        close(fd);
        return device;
    }

    device.fd = fd;
    device.driver = driverOf(event);
    device.gamepad = has(keys, BTN_SOUTH) && has(keys, BTN_EAST);
    ioctl(fd, EVIOCGID, &device.id);
    device.steamCopy = device.id.vendor == 0x28de && device.id.product == 0x11ff;
    for (int code = 0; code < ABS_CNT; ++code) {
        input_absinfo info{};
        if (has(axes, code) && ioctl(fd, EVIOCGABS(code), &info) == 0)
            device.axes[code] = {info.minimum, info.maximum, info.flat};
    }
    char name[256] = "";
    ioctl(fd, EVIOCGNAME(sizeof name - 1), name);
    for (char *c = name; *c; ++c) {
        if (uint8_t(*c) < 0x20 || *c == 0x7f)
            *c = ' ';
    }
    device.name = name;
    return device;
}

std::string padId(const input_id &id)
{
    char text[10];
    snprintf(text, sizeof text, "%04x:%04x", id.vendor, id.product);
    return text;
}

std::string sdlGuid(const input_id &id)
{
    std::string guid;
    for (const int value : {int(id.bustype), 0, int(id.vendor), 0, int(id.product), 0, int(id.version), 0}) {
        char text[5];
        snprintf(text, sizeof text, "%02x%02x", value & 0xff, value >> 8 & 0xff);
        guid += text;
    }
    return guid;
}
