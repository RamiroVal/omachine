#include "pad_mapper.h"
#include "session.h"

#include <linux/input.h>

#include <dirent.h>
#include <fcntl.h>
#include <poll.h>
#include <signal.h>
#include <spawn.h>
#include <sys/inotify.h>
#include <sys/ioctl.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

#include <array>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <ctime>
#include <memory>
#include <string>
#include <vector>

extern char **environ;

namespace {
int64_t nowMs()
{
    timespec time{};
    clock_gettime(CLOCK_MONOTONIC, &time);
    return int64_t(time.tv_sec) * 1000 + time.tv_nsec / 1000000;
}

template<size_t N>
bool has(const std::array<uint8_t, N> &bits, int code)
{
    return bits[code / 8] >> (code % 8) & 1;
}

struct Pad {
    std::string path, name;
    int fd;
    PadMapper mapper;

    Pad(std::string path, std::string name, int fd, PadProfile profile)
        : path(std::move(path)), name(std::move(name)), fd(fd), mapper(std::move(profile)) {}
    Pad(const Pad &) = delete;
    ~Pad() { close(fd); }

    void setActive(bool active)
    {
        m_wantsGrab = active;
        if (!active)
            ioctl(fd, EVIOCGRAB, 0);
        std::array<uint8_t, KEY_CNT / 8> codes;
        codes.fill(active ? 0xff : 0);
        for (const int type : {EV_ABS, EV_REL, EV_MSC})
            setMask(type, codes);
        for (const int code : {BTN_MODE, KEY_HOMEPAGE, BTN_SELECT, BTN_START})
            codes[code / 8] |= uint8_t(1 << (code % 8));
        setMask(EV_KEY, codes);
        mapper.reset();
        grabWhenReleased();
    }

    // Grabbing with a button down hides its release from Steam, which then treats
    // the guide button as held and every X as guide + X, its on-screen keyboard.
    void grabWhenReleased()
    {
        if (!m_wantsGrab)
            return;
        std::array<uint8_t, KEY_CNT / 8> down{};
        ioctl(fd, EVIOCGKEY(down.size()), down.data());
        for (const uint8_t byte : down) {
            if (byte)
                return;
        }
        ioctl(fd, EVIOCGRAB, 1);
        m_wantsGrab = false;
    }

private:
    bool m_wantsGrab = false;

    void setMask(int type, const std::array<uint8_t, KEY_CNT / 8> &codes)
    {
        input_mask mask{};
        mask.type = uint32_t(type);
        mask.codes_size = uint32_t(codes.size());
        mask.codes_ptr = reinterpret_cast<uintptr_t>(codes.data());
        ioctl(fd, EVIOCSMASK, &mask);
    }
};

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

std::unique_ptr<Pad> openPad(const std::string &event)
{
    const std::string path = "/dev/input/" + event;
    const int fd = open(path.c_str(), O_RDONLY | O_NONBLOCK | O_CLOEXEC);
    if (fd < 0)
        return nullptr;

    std::array<uint8_t, KEY_CNT / 8> keys{};
    std::array<uint8_t, ABS_CNT / 8> axes{};
    input_id id{};
    ioctl(fd, EVIOCGBIT(EV_KEY, keys.size()), keys.data());
    ioctl(fd, EVIOCGBIT(EV_ABS, axes.size()), axes.data());
    ioctl(fd, EVIOCGID, &id);
    // Steam mirrors each pad as a virtual one; reading both doubles every press.
    const bool steamCopy = id.vendor == 0x28de && id.product == 0x11ff;
    if (!has(keys, BTN_SOUTH) || !has(keys, BTN_EAST) || !has(axes, ABS_X) || !has(axes, ABS_Y) || steamCopy) {
        close(fd);
        return nullptr;
    }

    std::map<int, AxisRange> ranges;
    for (int code = 0; code < ABS_CNT; ++code) {
        input_absinfo info{};
        if (has(axes, code) && ioctl(fd, EVIOCGABS(code), &info) == 0)
            ranges[code] = {info.minimum, info.maximum, info.flat};
    }
    char name[256] = "";
    ioctl(fd, EVIOCGNAME(sizeof name - 1), name);
    for (char *c = name; *c; ++c) {
        if (uint8_t(*c) < 0x20)
            *c = ' ';
    }
    return std::make_unique<Pad>(path, name, fd, makeProfile(id.vendor, driverOf(event), ranges));
}

class Service {
public:
    int run()
    {
        if (!listenOnSocket())
            return 1;
        m_inotify = inotify_init1(IN_NONBLOCK | IN_CLOEXEC);
        // A new node only becomes readable after IN_CREATE, hence IN_ATTRIB.
        inotify_add_watch(m_inotify, "/dev/input", IN_CREATE | IN_ATTRIB);
        if (DIR *folder = opendir("/dev/input")) {
            while (const dirent *entry = readdir(folder))
                attach(entry->d_name);
            closedir(folder);
        }
        for (;;)
            step();
    }

private:
    bool active() const { return !m_clients.empty(); }

    bool listenOnSocket()
    {
        const char *runtime = getenv("XDG_RUNTIME_DIR");
        sockaddr_un address{};
        address.sun_family = AF_UNIX;
        if (!runtime
            || snprintf(address.sun_path, sizeof address.sun_path, "%s/omalauncher-pad.sock", runtime)
                >= int(sizeof address.sun_path)) {
            fputs("omalauncher-pad: XDG_RUNTIME_DIR is missing or too long\n", stderr);
            return false;
        }
        const auto *where = reinterpret_cast<const sockaddr *>(&address);
        const int probe = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
        const bool taken = connect(probe, where, sizeof address) == 0;
        close(probe);
        if (taken) {
            fputs("omalauncher-pad: already running\n", stderr);
            return false;
        }
        unlink(address.sun_path);
        m_listener = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (bind(m_listener, where, sizeof address) != 0 || listen(m_listener, 4) != 0) {
            perror("omalauncher-pad: socket");
            return false;
        }
        return true;
    }

    void attach(const std::string &event)
    {
        if (event.rfind("event", 0) != 0)
            return;
        for (const auto &pad : m_pads) {
            if (pad->path == "/dev/input/" + event)
                return;
        }
        if (auto pad = openPad(event)) {
            pad->setActive(active());
            m_pads.push_back(std::move(pad));
            sendPads();
        }
    }

    void send(int client, const std::string &line)
    {
        (void)!::send(client, line.data(), line.size(), MSG_NOSIGNAL | MSG_DONTWAIT);
    }

    void sendPads()
    {
        for (const int client : m_clients)
            send(client, m_pads.empty() ? "nopad\n" : "pad " + m_pads.back()->name + "\n");
    }

    void setActive()
    {
        for (const auto &pad : m_pads)
            pad->setActive(active());
    }

    void perform(const PadMapper::Actions &actions)
    {
        for (const std::string &action : actions) {
            if (!active() && action != "guide" && action != "tools")
                continue;
            // Pads are read directly, so the lock screen doesn't stop them.
            if (!sessionUnlocked())
                return;
            if (active()) {
                for (const int client : m_clients)
                    send(client, "do " + (action == "guide" ? "close" : action) + "\n");
            } else if (action == "guide") {
                openLauncher();
            } else if (action == "tools") {
                spawn("uwsm-app -- omalauncher --tools");
            }
        }
    }

    void openLauncher()
    {
        const int64_t now = nowMs();
        if (now < m_quietUntil)
            return;
        m_quietUntil = now + 1500;
        const char *command = getenv("OMALAUNCHER_COMMAND");
        spawn(command ? command : "uwsm-app -- omalauncher --from-pad");
    }

    static void spawn(std::string line)
    {
        char shell[] = "sh", flag[] = "-c";
        char *arguments[] = {shell, flag, line.data(), nullptr};
        // An ignored SIGCHLD is inherited, and the launcher waits for its children.
        posix_spawnattr_t attributes;
        posix_spawnattr_init(&attributes);
        sigset_t defaults;
        sigemptyset(&defaults);
        sigaddset(&defaults, SIGCHLD);
        posix_spawnattr_setsigdefault(&attributes, &defaults);
        posix_spawnattr_setflags(&attributes, POSIX_SPAWN_SETSIGDEF);
        pid_t child;
        if (posix_spawn(&child, "/bin/sh", nullptr, &attributes, arguments, environ) != 0)
            fputs("omalauncher-pad: can't run the launcher\n", stderr);
        posix_spawnattr_destroy(&attributes);
    }

    void step()
    {
        std::vector<pollfd> watched{{m_listener, POLLIN, 0}, {m_inotify, POLLIN, 0}};
        for (const int client : m_clients)
            watched.push_back({client, POLLIN, 0});
        for (const auto &pad : m_pads)
            watched.push_back({pad->fd, POLLIN, 0});

        int64_t now = nowMs();
        int timeout = -1;
        for (const auto &pad : m_pads) {
            const int next = pad->mapper.timeout(now);
            if (next >= 0 && (timeout < 0 || next < timeout))
                timeout = next;
        }
        if (poll(watched.data(), watched.size(), timeout) < 0)
            return;
        now = nowMs();

        const size_t clients = m_clients.size(), pads = m_pads.size();
        PadMapper::Actions actions;
        std::vector<size_t> gone;
        for (size_t i = 0; i < pads; ++i) {
            if (watched[2 + clients + i].revents && !read(*m_pads[i], now, actions))
                gone.push_back(i);
            else
                m_pads[i]->mapper.tick(now, actions);
        }
        perform(actions);
        for (size_t i = gone.size(); i-- > 0;)
            m_pads.erase(m_pads.begin() + long(gone[i]));
        if (!gone.empty())
            sendPads();

        for (size_t i = clients; i-- > 0;) {
            char buffer[64];
            if (watched[2 + i].revents && recv(m_clients[i], buffer, sizeof buffer, 0) <= 0) {
                close(m_clients[i]);
                m_clients.erase(m_clients.begin() + long(i));
                if (!active())
                    setActive();
            }
        }
        if (watched[0].revents) {
            const int client = accept4(m_listener, nullptr, nullptr, SOCK_NONBLOCK | SOCK_CLOEXEC);
            if (client >= 0) {
                m_clients.push_back(client);
                if (m_clients.size() == 1)
                    setActive();
                sendPads();
            }
        }
        if (watched[1].revents)
            readInotify();
    }

    static bool read(Pad &pad, int64_t now, PadMapper::Actions &actions)
    {
        input_event events[64];
        for (;;) {
            const ssize_t size = ::read(pad.fd, events, sizeof events);
            if (size <= 0) {
                const bool alive = size < 0 && (errno == EAGAIN || errno == EINTR);
                if (alive)
                    pad.grabWhenReleased();
                return alive;
            }
            for (size_t i = 0; i < size_t(size) / sizeof(input_event); ++i) {
                if (events[i].type == EV_SYN && events[i].code == SYN_DROPPED)
                    pad.mapper.reset();
                else
                    pad.mapper.event(events[i].type, events[i].code, events[i].value, now, actions);
            }
        }
    }

    void readInotify()
    {
        alignas(inotify_event) char buffer[4096];
        for (;;) {
            const ssize_t size = ::read(m_inotify, buffer, sizeof buffer);
            if (size <= 0)
                return;
            for (ssize_t at = 0; at < size;) {
                const auto *event = reinterpret_cast<const inotify_event *>(buffer + at);
                if (event->len)
                    attach(event->name);
                at += ssize_t(sizeof(inotify_event) + event->len);
            }
        }
    }

    int m_listener = -1;
    int m_inotify = -1;
    int64_t m_quietUntil = 0;
    std::vector<int> m_clients;
    std::vector<std::unique_ptr<Pad>> m_pads;
};

}

int main()
{
    signal(SIGCHLD, SIG_IGN);
    return Service().run();
}
