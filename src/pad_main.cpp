#include "lock_gate.h"
#include "pad_device.h"
#include "pad_info.h"
#include "session.h"

#include <dirent.h>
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
#include <string_view>
#include <vector>

extern char **environ;

namespace {
int64_t nowMs()
{
    timespec time{};
    clock_gettime(CLOCK_MONOTONIC, &time);
    return int64_t(time.tv_sec) * 1000 + time.tv_nsec / 1000000;
}

struct Pad {
    std::string path, description;
    int fd;
    PadMapper mapper;

    explicit Pad(PadDevice device)
        : path(std::move(device.path)),
          description(padId(device.id) + ' ' + (device.driver.empty() ? "-" : device.driver) + ' ' + device.name),
          fd(device.fd), mapper(makeProfile(device.id.vendor, device.driver, device.axes)) {}
    Pad(const Pad &) = delete;
    ~Pad() { close(fd); }

    void setActive(bool active)
    {
        m_active = active;
        m_wantsGrab = active;
        if (!active)
            ioctl(fd, EVIOCGRAB, 0);
        std::array<uint8_t, KEY_CNT / 8> codes;
        codes.fill(active ? 0xff : 0);
        for (const int type : {EV_ABS, EV_REL, EV_MSC})
            setMask(type, codes);
        setKeys(false);
        mapper.reset();
        grabWhenReleased();
    }

    // In a game the right shoulder is only listened to while View is held.
    void followView()
    {
        if (!m_active && mapper.viewDown() != m_withShoulder)
            setKeys(mapper.viewDown());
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
    bool m_wantsGrab = false, m_active = false, m_withShoulder = false;

    void setKeys(bool withShoulder)
    {
        std::array<uint8_t, KEY_CNT / 8> codes;
        codes.fill(m_active ? 0xff : 0);
        for (const int code : {BTN_MODE, KEY_HOMEPAGE, BTN_SELECT, BTN_START})
            codes[code / 8] |= uint8_t(1 << (code % 8));
        if (withShoulder)
            codes[BTN_TR / 8] |= uint8_t(1 << (BTN_TR % 8));
        setMask(EV_KEY, codes);
        m_withShoulder = withShoulder;
    }

    void setMask(int type, const std::array<uint8_t, KEY_CNT / 8> &codes)
    {
        input_mask mask{};
        mask.type = uint32_t(type);
        mask.codes_size = uint32_t(codes.size());
        mask.codes_ptr = reinterpret_cast<uintptr_t>(codes.data());
        ioctl(fd, EVIOCSMASK, &mask);
    }
};

std::unique_ptr<Pad> openPad(const std::string &event)
{
    PadDevice device = openPadDevice(event);
    if (device.fd < 0)
        return nullptr;
    if (!device.usable()) {
        close(device.fd);
        return nullptr;
    }
    return std::make_unique<Pad>(std::move(device));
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
            || snprintf(address.sun_path, sizeof address.sun_path, "%s/omachine-pad.sock", runtime)
                >= int(sizeof address.sun_path)) {
            fputs("omachine-pad: XDG_RUNTIME_DIR is missing or too long\n", stderr);
            return false;
        }
        const auto *where = reinterpret_cast<const sockaddr *>(&address);
        const int probe = socket(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0);
        const bool taken = connect(probe, where, sizeof address) == 0;
        close(probe);
        if (taken) {
            fputs("omachine-pad: already running\n", stderr);
            return false;
        }
        unlink(address.sun_path);
        m_listener = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
        if (bind(m_listener, where, sizeof address) != 0 || listen(m_listener, 4) != 0) {
            perror("omachine-pad: socket");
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
            m_current = m_pads.back().get();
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
            send(client, m_current ? "pad " + m_current->description + "\n" : "nopad\n");
    }

    void setActive()
    {
        for (const auto &pad : m_pads)
            pad->setActive(active());
    }

    void perform(const PadMapper::Actions &actions)
    {
        for (const std::string &action : m_gate.allowed(actions, active(), nowMs())) {
            if (action == "screenshot") {
                spawn("omachine --screenshot --from-pad");
            } else if (active()) {
                for (const int client : m_clients)
                    send(client, "do " + (action == "guide" ? "close" : action) + "\n");
            } else if (action == "guide") {
                openLauncher();
            } else if (action == "tools") {
                spawn("uwsm-app -- omachine --tools");
            }
        }
    }

    void openLauncher()
    {
        const int64_t now = nowMs();
        if (now < m_quietUntil)
            return;
        m_quietUntil = now + 1500;
        const char *command = getenv("OMACHINE_COMMAND");
        spawn(command ? command : "uwsm-app -- omachine --from-pad");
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
            fputs("omachine-pad: can't run the launcher\n", stderr);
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
        const Pad *used = m_current;
        for (size_t i = 0; i < pads; ++i) {
            const size_t before = actions.size();
            if (watched[2 + clients + i].revents && !read(*m_pads[i], now, actions))
                gone.push_back(i);
            else
                m_pads[i]->mapper.tick(now, actions);
            if (actions.size() > before)
                used = m_pads[i].get();
        }
        if (used != m_current) {
            m_current = used;
            sendPads();
        }
        perform(actions);
        for (size_t i = gone.size(); i-- > 0;) {
            if (m_pads[gone[i]].get() == m_current)
                m_current = nullptr;
            m_pads.erase(m_pads.begin() + long(gone[i]));
        }
        if (!gone.empty()) {
            if (!m_current && !m_pads.empty())
                m_current = m_pads.back().get();
            sendPads();
        }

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
                if (alive) {
                    pad.grabWhenReleased();
                    pad.followView();
                }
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

    LockGate m_gate{sessionUnlocked};
    int m_listener = -1;
    int m_inotify = -1;
    int64_t m_quietUntil = 0;
    std::vector<int> m_clients;
    std::vector<std::unique_ptr<Pad>> m_pads;
    const Pad *m_current = nullptr;
};

}

int main(int count, char **arguments)
{
    if (count > 1 && std::string_view(arguments[1]) == "--info")
        return showPadInfo();
    signal(SIGCHLD, SIG_IGN);
    return Service().run();
}
