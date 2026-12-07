#include "flutter_window.h"

#include <optional>

#include "flutter/generated_plugin_registrant.h"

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
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  // Suppress Windows OS pen/touch feedback rings (tap & press-and-hold circles)
  // so low-latency custom nib/dot feedback renders cleanly without double rings.
  using SetWindowFeedbackFn =
      BOOL(WINAPI*)(HWND, FEEDBACK_TYPE, DWORD, UINT32, const VOID*);
  if (HMODULE user32 = GetModuleHandleW(L"user32.dll")) {
    auto setFeedback = reinterpret_cast<SetWindowFeedbackFn>(
        GetProcAddress(user32, "SetWindowFeedbackSetting"));
    if (setFeedback) {
      BOOL disabled = FALSE;
      constexpr FEEDBACK_TYPE kSuppressTypes[] = {
          FEEDBACK_TOUCH_CONTACTVISUALIZATION,
          FEEDBACK_PEN_BARRELVISUALIZATION,
          FEEDBACK_PEN_TAP,
          FEEDBACK_PEN_DOUBLETAP,
          FEEDBACK_PEN_PRESSANDHOLD,
          FEEDBACK_TOUCH_TAP,
          FEEDBACK_TOUCH_DOUBLETAP,
          FEEDBACK_TOUCH_PRESSANDHOLD,
      };
      HWND targets[] = {GetHandle(), flutter_controller_->view()->GetNativeWindow()};
      for (HWND target : targets) {
        if (!target) continue;
        for (FEEDBACK_TYPE type : kSuppressTypes) {
          setFeedback(target, type, 0, sizeof(BOOL), &disabled);
        }
      }
    }
  }

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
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
