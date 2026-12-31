#ifndef RUNNER_PRINTING_H_
#define RUNNER_PRINTING_H_

#include <windows.h>

#include <string>
#include <vector>

// Printing's two ends (windows_printer.dart), on the window's own thread: a
// device context goes with the thread that made it, and Dart's come and go.
// The app draws the pages in between.

struct PrintStart {
  HDC printer = nullptr;
  // First and last page of each range chosen; none for every page.
  std::vector<int32_t> ranges;
};

// Shows Windows' print dialog over |owner| and starts the job, called |name|.
// The paper is turned to begin with if |landscape|. S_FALSE if the user
// changed their mind.
HRESULT StartPrint(HWND owner, const std::string& name, int pages,
                   int current_page, bool landscape, PrintStart* start);

// Sends the job on, or drops it. False if it couldn't be sent.
bool EndPrint(HDC printer, bool finished);

#endif  // RUNNER_PRINTING_H_
