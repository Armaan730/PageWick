#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>
#include <vector>

#include "title_bar.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  // What the app asks of the window (title_bar.dart, windows_printer.dart).
  void HandleCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Asks the app whether the window can close, and closes it if so.
  void AskToClose();

  // Opens |files| and comes to the front.
  void OpenFiles(const std::vector<std::string>& files);

  // Brings the window to the front, or the dialog that's over it.
  void ComeForward();

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  TitleBar title_bar_;

  // The window's own messages with the app.
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      window_channel_;

  // Files opened while PageWick runs (windows_document_source.dart).
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      files_channel_;

  // Those that came before the app was ready for them.
  flutter::EncodableList waiting_files_;
  bool ready_for_files_ = false;

  // The app has said that the window can close.
  bool closing_ = false;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
