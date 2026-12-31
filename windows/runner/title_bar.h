#ifndef RUNNER_TITLE_BAR_H_
#define RUNNER_TITLE_BAR_H_

#include <windows.h>

#include <functional>
#include <optional>

// The app draws its own title bar, with the tabs in it (title_bar.dart), over
// the whole width of the window. This tells Windows which part of it is what,
// so that dragging, a double click, the window's menu and the layouts at the
// maximise button are still Windows' own.
class TitleBar {
 public:
  // In the order they stand, and as Dart counts them.
  enum Button { kNone = -1, kMinimise, kMaximise, kClose };

  struct State {
    bool maximised = false;
    Button hovered = kNone;
    Button pressed = kNone;
  };

  // Called whenever the buttons should look different.
  std::function<void(const State&)> on_change;

  // Lets the mouse through |view|, which covers the window, where the title
  // bar isn't the app's own.
  void Attach(HWND view);

  // In pixels: the title bar's height, how far the app's own controls in it
  // reach from the left, and the width of each button at the right.
  void SetLayout(int height, int controls_end, int button_width);

  // Does what |button| is for.
  void Press(HWND window, Button button);

  // An answer if the message has been dealt with.
  std::optional<LRESULT> HandleMessage(HWND window, UINT message,
                                       WPARAM wparam, LPARAM lparam);

 private:
  static LRESULT CALLBACK ViewProc(HWND view, UINT message, WPARAM wparam,
                                   LPARAM lparam, UINT_PTR id, DWORD_PTR data);

  // What is at a place in the window: HTCLIENT where it's the app's.
  LRESULT HitTest(HWND window, LPARAM screen_point) const;

  void Change(const State& state);

  int height_ = 0;
  int controls_end_ = 0;
  int button_width_ = 0;
  State state_;
};

#endif  // RUNNER_TITLE_BAR_H_
