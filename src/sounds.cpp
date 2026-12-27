#include "sounds.h"

#include <cmath>
#include <map>
#include <numbers>

namespace {
struct Note {
    double frequency;
    int startMs;
    int lengthMs;
    double gain;
};

const std::map<std::string, std::vector<Note>> &sounds()
{
    static const std::map<std::string, std::vector<Note>> all{
        {"move", {{880, 0, 45, 0.09}}},
        {"section", {{659.3, 0, 70, 0.10}, {987.8, 45, 90, 0.10}}},
        {"accept", {{784, 0, 70, 0.12}, {1174.7, 50, 130, 0.12}}},
        {"back", {{784, 0, 70, 0.11}, {523.3, 50, 120, 0.11}}},
        {"open", {{523.3, 0, 70, 0.10}, {659.3, 40, 70, 0.10}, {784, 80, 130, 0.10}}},
        {"launch", {{523.3, 0, 160, 0.12}, {659.3, 80, 160, 0.12}, {784, 160, 200, 0.12}, {1046.5, 240, 480, 0.14}}},
        {"problem", {{246.9, 0, 130, 0.16}, {185, 120, 240, 0.16}}},
    };
    return all;
}

double softTriangle(double phase)
{
    return std::sin(phase) - std::sin(3 * phase) / 9 + std::sin(5 * phase) / 25;
}
}

std::vector<std::string> soundNames()
{
    std::vector<std::string> names;
    for (const auto &[name, notes] : sounds())
        names.push_back(name);
    return names;
}

std::vector<float> renderSound(const std::string &name)
{
    const auto found = sounds().find(name);
    if (found == sounds().end())
        return {};
    std::vector<float> samples;
    for (const Note &note : found->second) {
        const size_t start = size_t(note.startMs) * kSampleRate / 1000;
        const size_t length = size_t(note.lengthMs) * kSampleRate / 1000;
        const size_t attack = kSampleRate / 500;
        if (samples.size() < start + length)
            samples.resize(start + length);
        for (size_t i = 0; i < length; ++i) {
            const double progress = double(i) / double(length);
            const double fadeIn = i < attack ? double(i) / double(attack) : 1;
            const double envelope = fadeIn * std::exp(-4 * progress) * (1 - progress);
            const double phase = 2 * std::numbers::pi * note.frequency * double(i) / kSampleRate;
            samples[start + i] += float(note.gain * envelope * softTriangle(phase));
        }
    }
    return samples;
}
