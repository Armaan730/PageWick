#include "single_instance.h"

#include <shellapi.h>

#include "utils.h"

namespace {

// Names both the lock that the running PageWick holds and the mark on its
// window. Debug and profile builds have a library of their own, so they don't
// share a window with the real one.
#ifdef PAGEWICK_NOT_RELEASE
constexpr wchar_t kName[] = L"com.armaan730.PageWick.Debug";
#else
constexpr wchar_t kName[] = L"com.armaan730.PageWick";
#endif

// Tells our WM_COPYDATA from any other program's.
constexpr ULONG_PTR kOpenFiles = 0x50575031;

// The files on the command line, each with a zero after it. In full, since
// the other process is in another folder.
std::wstring StartFiles() {
  std::wstring files;
  int count = 0;
  wchar_t** arguments = ::CommandLineToArgvW(::GetCommandLineW(), &count);
  if (!arguments) return files;
  for (int i = 1; i < count; i++) {
    DWORD size = ::GetFullPathNameW(arguments[i], 0, nullptr, nullptr);
    if (size == 0) continue;
    std::wstring path(size, L'\0');
    path.resize(
        ::GetFullPathNameW(arguments[i], size, path.data(), nullptr));
    files += path + L'\0';
  }
  ::LocalFree(arguments);
  return files;
}

HWND FindMarkedWindow() {
  HWND found = nullptr;
  ::EnumWindows(
      [](HWND window, LPARAM result) -> BOOL {
        if (!::GetPropW(window, kName)) return TRUE;
        *reinterpret_cast<HWND*>(result) = window;
        return FALSE;
      },
      reinterpret_cast<LPARAM>(&found));
  return found;
}

}  // namespace

bool HandOver() {
  // Held until the process ends, which lets go of it.
  HANDLE lock = ::CreateMutexW(nullptr, TRUE, kName);
  if (!lock || ::GetLastError() != ERROR_ALREADY_EXISTS) return false;

  std::wstring files = StartFiles();
  // The other one may still be starting, or be on its way out.
  for (int tries = 0; tries < 200; tries++) {
    DWORD wait = ::WaitForSingleObject(lock, 50);
    if (wait == WAIT_OBJECT_0 || wait == WAIT_ABANDONED) return false;
    HWND window = FindMarkedWindow();
    if (!window) continue;
    DWORD process = 0;
    ::GetWindowThreadProcessId(window, &process);
    // Only the program the user just started may bring a window forward.
    ::AllowSetForegroundWindow(process);
    COPYDATASTRUCT data = {
        kOpenFiles, static_cast<DWORD>(files.size() * sizeof(wchar_t)),
        files.data()};
    DWORD_PTR taken = FALSE;
    if (!::SendMessageTimeoutW(window, WM_COPYDATA, 0,
                               reinterpret_cast<LPARAM>(&data),
                               SMTO_ABORTIFHUNG, 5000, &taken)) {
      break;  // It hangs, or runs as administrator.
    }
    if (taken) return true;
  }
  return false;
}

void TakeHandOvers(HWND window) {
  ::SetPropW(window, kName, reinterpret_cast<HANDLE>(1));
}

std::optional<std::vector<std::string>> HandedOver(LPARAM message) {
  const auto* data = reinterpret_cast<const COPYDATASTRUCT*>(message);
  if (!data || data->dwData != kOpenFiles) return std::nullopt;
  std::vector<std::string> files;
  std::wstring all(static_cast<const wchar_t*>(data->lpData),
                   data->cbData / sizeof(wchar_t));
  size_t start = 0;
  for (size_t end; (end = all.find(L'\0', start)) != std::wstring::npos;
       start = end + 1) {
    files.push_back(Utf8FromUtf16(all.substr(start, end - start).c_str()));
  }
  return files;
}
