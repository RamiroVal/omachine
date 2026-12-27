#pragma once

#include <string>
#include <vector>

constexpr int kSampleRate = 48000;

std::vector<std::string> soundNames();
// Mono samples from -1 to 1; empty for an unknown name.
std::vector<float> renderSound(const std::string &name);
