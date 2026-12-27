#include "sounds.h"

#include <pulse/error.h>
#include <pulse/simple.h>

#include <poll.h>
#include <unistd.h>

#include <algorithm>
#include <array>
#include <cstdio>
#include <map>

namespace {
constexpr size_t kChunk = kSampleRate / 100;
constexpr int kIdleChunks = 800;

struct Voice {
    const std::vector<float> *samples;
    size_t position = 0;
};

pa_simple *openStream()
{
    const pa_sample_spec format{PA_SAMPLE_FLOAT32NE, kSampleRate, 1};
    pa_buffer_attr buffer;
    buffer.maxlength = buffer.prebuf = buffer.minreq = buffer.fragsize = uint32_t(-1);
    buffer.tlength = uint32_t(kChunk * 3 * sizeof(float));
    int error = 0;
    pa_simple *stream = pa_simple_new(nullptr, "OmaLauncher", PA_STREAM_PLAYBACK, nullptr, "Interface sounds", &format,
                                      nullptr, &buffer, &error);
    if (!stream)
        fprintf(stderr, "omalauncher-sound: %s\n", pa_strerror(error));
    return stream;
}
}

int main()
{
    std::map<std::string, std::vector<float>> sounds;
    for (const std::string &name : soundNames())
        sounds[name] = renderSound(name);

    // Opened ahead of the first sound, since a sleeping device is slow to wake.
    pa_simple *stream = openStream();
    std::vector<Voice> voices;
    std::string line;
    int idle = 0;
    for (;;) {
        pollfd input{STDIN_FILENO, POLLIN, 0};
        if (poll(&input, 1, stream ? 0 : -1) > 0) {
            char buffer[256];
            const ssize_t size = read(STDIN_FILENO, buffer, sizeof buffer);
            if (size <= 0)
                break;
            for (const char c : std::string(buffer, size_t(size))) {
                if (c != '\n') {
                    line += c;
                    continue;
                }
                const auto found = sounds.find(line);
                line.clear();
                if (found == sounds.end())
                    continue;
                voices.push_back({&found->second});
                idle = 0;
            }
            if (!stream && !voices.empty() && !(stream = openStream()))
                voices.clear();
        }
        if (!stream)
            continue;

        std::array<float, kChunk> mix{};
        for (Voice &voice : voices) {
            const size_t count = std::min(kChunk, voice.samples->size() - voice.position);
            for (size_t i = 0; i < count; ++i)
                mix[i] += (*voice.samples)[voice.position + i];
            voice.position += count;
        }
        std::erase_if(voices, [](const Voice &voice) { return voice.position >= voice.samples->size(); });
        idle = voices.empty() ? idle + 1 : 0;
        if (pa_simple_write(stream, mix.data(), sizeof mix, nullptr) < 0 || idle > kIdleChunks) {
            pa_simple_free(stream);
            stream = nullptr;
            voices.clear();
            idle = 0;
        }
    }
    if (stream) {
        for (const Voice &voice : voices)
            pa_simple_write(stream, voice.samples->data() + voice.position,
                            (voice.samples->size() - voice.position) * sizeof(float), nullptr);
        pa_simple_drain(stream, nullptr);
        pa_simple_free(stream);
    }
}
