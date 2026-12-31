#include "title_bar.h"

#include <commctrl.h>
#include <shellapi.h>
#include <windowsx.h>

namespace {

// The smallest window, without its invisible edges: the reader's toolbar just
// fits in.
constexpr int kLeastWidth = 640;
constexpr int kLeastHeight = 400;

int Scaled(HWND window, int size) {
  return MulDiv(size, GetDpiForWindow(window), 96);
}

// The edge that resizes the window. It's inside the window at the top, and
// outside what's seen of it at the other sides.
int EdgeHeight(HWND window) {
  const UINT dpi = GetDpiForWindow(window);
  return GetSystemMetricsForDpi(SM_CYSIZEFRAME, dpi) +
         GetSystemMetricsForDpi(SM_CXPADDEDBORDER, dpi);
}

// A taskbar that hides itself only comes back if the mouse can reach the
// screen's edge under a maximised window.
void LeaveRoomForHiddenTaskbar(HWND window, RECT* client) {
  APPBARDATA bar = {sizeof(bar)};
  if (!(SHAppBarMessage(ABM_GETSTATE, &bar) & ABS_AUTOHIDE)) return;
  MONITORINFO monitor = {sizeof(monitor)};
  if (!GetMonitorInfo(MonitorFromWindow(window, MONITOR_DEFAULTTONEAREST),
                      &monitor)) {
    return;
  }
  auto hidden_at = [&monitor](UINT edge) {
    APPBARDATA at = {sizeof(at)};
    at.uEdge = edge;
    at.rc = monitor.rcMonitor;
    return SHAppBarMessage(ABM_GETAUTOHIDEBAREX, &at) != 0;
  };
  constexpr int kRoom = 2;
  if (hidden_at(ABE_TOP)) client->top += kRoom;
  if (hidden_at(ABE_BOTTOM)) client->bottom -= kRoom;
  if (hidden_at(ABE_LEFT)) client->left += kRoom;
  if (hidden_at(ABE_RIGHT)) client->right -= kRoom;
}

TitleBar::Button ButtonAt(WPARAM hit) {
  switch (hit) {
    case HTMINBUTTON:
      return TitleBar::kMinimise;
    case HTMAXBUTTON:
      return TitleBar::kMaximise;
    case HTCLOSE:
      return TitleBar::kClose;
    default:
      return TitleBar::kNone;
  }
}

// The window's menu, which Windows only opens over a title bar of its own.
void OpenMenu(HWND window, LPARAM screen_point) {
  HMENU menu = GetSystemMenu(window, FALSE);
  if (!menu) return;
  const bool maximised = IsZoomed(window);
  auto enable = [menu](UINT item, bool enabled) {
    EnableMenuItem(menu, item, enabled ? MF_ENABLED : MF_GRAYED);
  };
  enable(SC_RESTORE, maximised);
  enable(SC_MOVE, !maximised);
  enable(SC_SIZE, !maximised);
  enable(SC_MAXIMIZE, !maximised);
  SetMenuDefaultItem(menu, SC_CLOSE, FALSE);
  const int chosen = TrackPopupMenu(
      menu, TPM_RETURNCMD | TPM_RIGHTBUTTON, GET_X_LPARAM(screen_point),
      GET_Y_LPARAM(screen_point), 0, window, nullptr);
  if (chosen) PostMessage(window, WM_SYSCOMMAND, chosen, 0);
}

}  // namespace

void TitleBar::Attach(HWND view) {
  SetWindowSubclass(view, ViewProc, 1, reinterpret_cast<DWORD_PTR>(this));
}

// static
LRESULT CALLBACK TitleBar::ViewProc(HWND view, UINT message, WPARAM wparam,
                                    LPARAM lparam, UINT_PTR id,
                                    DWORD_PTR data) {
  if (message == WM_NCHITTEST) {
    auto bar = reinterpret_cast<TitleBar*>(data);
    if (bar->HitTest(GetParent(view), lparam) != HTCLIENT) {
      return HTTRANSPARENT;  // the window itself is asked next
    }
  } else if (message == WM_NCDESTROY) {
    RemoveWindowSubclass(view, ViewProc, id);
  }
  return DefSubclassProc(view, message, wparam, lparam);
}

void TitleBar::SetLayout(int height, int controls_end, int button_width) {
  height_ = height;
  controls_end_ = controls_end;
  button_width_ = button_width;
}

LRESULT TitleBar::HitTest(HWND window, LPARAM screen_point) const {
  POINT point = {GET_X_LPARAM(screen_point), GET_Y_LPARAM(screen_point)};
  ScreenToClient(window, &point);
  RECT client;
  GetClientRect(window, &client);
  if (point.y >= height_ || !PtInRect(&client, point)) return HTCLIENT;
  // Half of the edge, or little of a tab would be left to click.
  if (!IsZoomed(window) && point.y < EdgeHeight(window) / 2) return HTTOP;
  if (button_width_ > 0) {
    switch ((client.right - 1 - point.x) / button_width_) {
      case 0:
        return HTCLOSE;
      case 1:
        return HTMAXBUTTON;
      case 2:
        return HTMINBUTTON;
    }
  }
  return point.x < controls_end_ ? HTCLIENT : HTCAPTION;
}

void TitleBar::Press(HWND window, Button button) {
  switch (button) {
    case kMinimise:
      PostMessage(window, WM_SYSCOMMAND, SC_MINIMIZE, 0);
      break;
    case kMaximise:
      PostMessage(window, WM_SYSCOMMAND,
                  IsZoomed(window) ? SC_RESTORE : SC_MAXIMIZE, 0);
      break;
    case kClose:
      PostMessage(window, WM_SYSCOMMAND, SC_CLOSE, 0);
      break;
    case kNone:
      break;
  }
}

void TitleBar::Change(const State& state) {
  if (state.maximised == state_.maximised && state.hovered == state_.hovered &&
      state.pressed == state_.pressed) {
    return;
  }
  state_ = state;
  if (on_change) on_change(state_);
}

std::optional<LRESULT> TitleBar::HandleMessage(HWND window, UINT message,
                                               WPARAM wparam, LPARAM lparam) {
  State state = state_;
  switch (message) {
    case WM_NCCALCSIZE: {
      // Windows' own edges at the sides, and none at the top. The first
      // rectangle is the one asked about, whatever |wparam| is.
      auto client = reinterpret_cast<RECT*>(lparam);
      const LONG top = client->top;
      DefWindowProc(window, message, wparam, lparam);
      client->top = top;
      if (IsZoomed(window)) {
        // A maximised window's edges are outside the screen.
        client->top += EdgeHeight(window);
        LeaveRoomForHiddenTaskbar(window, client);
      }
      return 0;
    }

    case WM_NCHITTEST: {
      const LRESULT edge = DefWindowProc(window, message, wparam, lparam);
      return edge != HTCLIENT ? edge : HitTest(window, lparam);
    }

    case WM_GETMINMAXINFO: {
      RECT least = {0, 0, Scaled(window, kLeastWidth),
                    Scaled(window, kLeastHeight)};
      const LONG height = least.bottom;
      AdjustWindowRectExForDpi(&least, WS_OVERLAPPEDWINDOW, FALSE, 0,
                               GetDpiForWindow(window));
      auto info = reinterpret_cast<MINMAXINFO*>(lparam);
      info->ptMinTrackSize = {least.right - least.left, height};
      return 0;
    }

    case WM_NCMOUSEMOVE: {
      state.hovered = ButtonAt(wparam);
      TRACKMOUSEEVENT leaving = {sizeof(leaving), TME_LEAVE | TME_NONCLIENT,
                                 window, 0};
      TrackMouseEvent(&leaving);
      Change(state);
      if (state.hovered != kNone) return 0;
      break;
    }

    case WM_NCMOUSELEAVE:
      state.hovered = state.pressed = kNone;
      Change(state);
      break;

    // Windows would draw its own buttons here.
    case WM_NCLBUTTONDOWN:
    case WM_NCLBUTTONDBLCLK:
      state.pressed = ButtonAt(wparam);
      Change(state);
      if (state.pressed != kNone) return 0;
      break;

    case WM_NCLBUTTONUP: {
      const Button button = ButtonAt(wparam);
      const bool same = button != kNone && button == state.pressed;
      // The window can go from under the mouse without it leaving.
      if (same) state.hovered = kNone;
      state.pressed = kNone;
      Change(state);
      if (same) Press(window, button);
      if (button != kNone) return 0;
      break;
    }

    case WM_NCRBUTTONUP:
      if (wparam == HTCAPTION) {
        OpenMenu(window, lparam);
        return 0;
      }
      break;

    case WM_SIZE:
      if (wparam != SIZE_MINIMIZED) {
        state.maximised = wparam == SIZE_MAXIMIZED;
        Change(state);
      }
      break;
  }
  return std::nullopt;
}
