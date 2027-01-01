#ifndef RUNNER_SINGLE_INSTANCE_H_
#define RUNNER_SINGLE_INSTANCE_H_

#include <windows.h>

#include <optional>
#include <string>
#include <vector>

// Windows starts the program again for every PDF that's opened with it. There
// is one window, though: the others give it their files and go.

// Gives the files this process was started with to the PageWick that's
// already running, and brings it to the front. False if there's none, so this
// process is the one to open a window.
bool HandOver();

// Marks |window| as the one that other processes give their files to.
void TakeHandOvers(HWND window);

// The files (UTF-8) in a WM_COPYDATA message, if it's from HandOver. There
// are none when PageWick was only started again.
std::optional<std::vector<std::string>> HandedOver(LPARAM message);

#endif  // RUNNER_SINGLE_INSTANCE_H_
