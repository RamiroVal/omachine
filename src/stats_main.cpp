#include <dirent.h>
#include <dlfcn.h>
#include <poll.h>
#include <unistd.h>

#include <cstdio>
#include <fstream>
#include <functional>
#include <string>
#include <vector>

namespace {
std::string firstLine(const std::string &path)
{
    std::ifstream file(path);
    std::string line;
    std::getline(file, line);
    return line;
}

long number(const std::string &path)
{
    long value = -1;
    std::ifstream(path) >> value;
    return value;
}

std::vector<std::string> sensors()
{
    std::vector<std::string> found;
    if (DIR *folder = opendir("/sys/class/hwmon")) {
        while (const dirent *entry = readdir(folder)) {
            if (entry->d_name[0] != '.')
                found.push_back(std::string("/sys/class/hwmon/") + entry->d_name);
        }
        closedir(folder);
    }
    return found;
}

std::string cpuSensor(const std::vector<std::string> &folders)
{
    for (const char *driver : {"k10temp", "zenpower", "coretemp", "cpu_thermal", "acpitz"}) {
        for (const std::string &folder : folders) {
            if (firstLine(folder + "/name") != driver)
                continue;
            if (number(folder + "/temp1_input") > 0)
                return folder + "/temp1_input";
        }
    }
    return {};
}

std::string gpuSensor(const std::vector<std::string> &folders)
{
    std::string best;
    long most = -1;
    for (const std::string &folder : folders) {
        const std::string driver = firstLine(folder + "/name");
        if (driver != "amdgpu" && driver != "xe" && driver != "i915" && driver != "nouveau")
            continue;
        const long memory = std::max(0L, number(folder + "/device/mem_info_vram_total"));
        for (const char *input : {"/temp1_input", "/temp2_input"}) {
            if (memory > most && number(folder + input) > 0) {
                best = folder + input;
                most = memory;
            }
        }
    }
    return best;
}

std::function<int()> nvidiaTemperature()
{
    void *library = dlopen("libnvidia-ml.so.1", RTLD_LAZY);
    if (!library)
        return {};
    const auto init = reinterpret_cast<int (*)()>(dlsym(library, "nvmlInit_v2"));
    const auto handle = reinterpret_cast<int (*)(unsigned, void **)>(dlsym(library, "nvmlDeviceGetHandleByIndex_v2"));
    const auto temperature = reinterpret_cast<int (*)(void *, int, unsigned *)>(dlsym(library, "nvmlDeviceGetTemperature"));
    void *device = nullptr;
    if (!init || !handle || !temperature || init() != 0 || handle(0, &device) != 0)
        return {};
    return [=] {
        unsigned degrees = 0;
        return temperature(device, 0, &degrees) == 0 ? int(degrees) : -1;
    };
}

int ramPercent()
{
    std::ifstream file("/proc/meminfo");
    std::string key, unit;
    long value = 0, total = 0, available = 0;
    while (file >> key >> value && std::getline(file, unit)) {
        if (key == "MemTotal:")
            total = value;
        else if (key == "MemAvailable:")
            available = value;
        if (total && available)
            return int((total - available) * 100 / total);
    }
    return -1;
}

}

int main()
{
    const std::vector<std::string> folders = sensors();
    const std::string cpu = cpuSensor(folders);
    const std::function<int()> nvidia = nvidiaTemperature();
    const std::string gpu = nvidia ? std::string() : gpuSensor(folders);

    for (;;) {
        std::string line;
        const auto add = [&line](const char *name, long value) {
            if (value >= 0)
                line += (line.empty() ? "\"" : ",\"") + std::string(name) + "\":" + std::to_string(value);
        };
        const auto degrees = [](const std::string &path) {
            const long value = path.empty() ? -1 : number(path);
            return value < 0 ? -1 : (value + 500) / 1000;
        };
        add("cpu", degrees(cpu));
        add("gpu", nvidia ? nvidia() : degrees(gpu));
        add("ram", ramPercent());
        if (printf("{%s}\n", line.c_str()) < 0 || fflush(stdout) != 0)
            return 0;
        pollfd output{STDOUT_FILENO, 0, 0};
        if (poll(&output, 1, 2000) > 0)
            return 0;
    }
}
