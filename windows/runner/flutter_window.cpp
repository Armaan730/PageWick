#include "flutter_window.h"

#include <flutter/method_result_functions.h>
#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"
#include "printing.h"
#include "single_instance.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "pagewick/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleCall(call, std::move(result));
      });
  files_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "pagewick/files",
          &flutter::StandardMethodCodec::GetInstance());
  files_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    if (call.method_name() != "ready") {
      result->NotImplemented();
      return;
    }
    ready_for_files_ = true;
    result->Success(std::move(waiting_files_));
    waiting_files_.clear();
  });
  TakeHandOvers(GetHandle());
  title_bar_.on_change = [this](const TitleBar::State& state) {
    if (!window_channel_) return;
    window_channel_->InvokeMethod(
        "state", std::make_unique<flutter::EncodableValue>(
                     flutter::EncodableList{
                         state.maximised, static_cast<int32_t>(state.hovered),
                         static_cast<int32_t>(state.pressed)}));
  };
  HWND view = flutter_controller_->view()->GetNativeWindow();
  title_bar_.Attach(view);
  SetChildContent(view);

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::HandleCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  if (call.method_name() == "layout") {
    const auto& sizes = std::get<std::vector<int32_t>>(*call.arguments());
    title_bar_.SetLayout(sizes.at(0), sizes.at(1), sizes.at(2));
  } else if (call.method_name() == "press") {
    title_bar_.Press(GetHandle(), static_cast<TitleBar::Button>(
                                      std::get<int32_t>(*call.arguments())));
  } else if (call.method_name() == "startPrint") {
    const auto& asked = std::get<flutter::EncodableList>(*call.arguments());
    PrintStart start;
    HRESULT started = StartPrint(
        GetHandle(), std::get<std::string>(asked.at(0)),
        std::get<int32_t>(asked.at(1)), std::get<int32_t>(asked.at(2)),
        std::get<bool>(asked.at(3)), &start);
    if (started == S_OK) {
      result->Success(flutter::EncodableList{
          reinterpret_cast<int64_t>(start.printer), start.ranges});
    } else if (started == S_FALSE) {
      result->Success();
    } else {
      result->Error("print", "Error " + std::to_string(started));
    }
    return;
  } else if (call.method_name() == "endPrint") {
    const auto& asked = std::get<flutter::EncodableList>(*call.arguments());
    if (!EndPrint(reinterpret_cast<HDC>(asked.at(0).LongValue()),
                  std::get<bool>(asked.at(1)))) {
      result->Error("print", "The job wasn't taken");
      return;
    }
  } else {
    result->NotImplemented();
    return;
  }
  result->Success();
}

void FlutterWindow::AskToClose() {
  // Not at once: this is called from inside Flutter, which goes with it.
  auto close = [this]() {
    closing_ = true;
    PostMessage(GetHandle(), WM_CLOSE, 0, 0);
  };
  window_channel_->InvokeMethod(
      "mayClose", nullptr,
      std::make_unique<flutter::MethodResultFunctions<flutter::EncodableValue>>(
          [close](const flutter::EncodableValue* may) {
            if (may && std::holds_alternative<bool>(*may) &&
                std::get<bool>(*may)) {
              close();
            }
          },
          // Nobody to ask, or it went wrong: the window can still be closed.
          [close](const std::string&, const std::string&,
                  const flutter::EncodableValue*) { close(); },
          close));
}

void FlutterWindow::OpenFiles(const std::vector<std::string>& files) {
  flutter::EncodableList paths(files.begin(), files.end());
  if (!ready_for_files_) {
    waiting_files_.insert(waiting_files_.end(), paths.begin(), paths.end());
  } else if (!paths.empty()) {
    files_channel_->InvokeMethod(
        "open", std::make_unique<flutter::EncodableValue>(std::move(paths)));
  }
  ComeForward();
}

void FlutterWindow::ComeForward() {
  HWND window = GetHandle();
  // Not shown until there's something to see.
  if (!IsWindowVisible(window)) return;
  if (IsIconic(window)) ShowWindow(window, SW_RESTORE);
  SetForegroundWindow(GetLastActivePopup(window));
}

void FlutterWindow::OnDestroy() {
  window_channel_ = nullptr;
  files_channel_ = nullptr;
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Before Flutter: it asks the app only when the process has no other
  // window, and counts Windows' own hidden ones (docs/gotchas.md).
  if (message == WM_CLOSE && window_channel_ && !closing_) {
    AskToClose();
    return 0;
  }

  if (message == WM_COPYDATA) {
    if (auto files = HandedOver(lparam)) {
      // Not taken while closing: the other process then waits for the end of
      // this one and opens a window of its own.
      if (closing_ || !flutter_controller_) return FALSE;
      OpenFiles(*files);
      return TRUE;
    }
  }

  if (auto result = title_bar_.HandleMessage(hwnd, message, wparam, lparam)) {
    return *result;
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
