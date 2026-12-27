#include "session.h"

#include <cstdio>

bool sessionUnlocked()
{
    // The exit status is lost when SIGCHLD is ignored, so it is printed.
    FILE *answer = popen("timeout 1 omarchy-hyprland-session-locked >/dev/null 2>&1; echo $?", "r");
    if (!answer)
        return false;
    int status = -1;
    const bool read = fscanf(answer, "%d", &status) == 1;
    pclose(answer);
    return read && status == 1;
}
