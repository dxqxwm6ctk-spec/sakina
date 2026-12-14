#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>
#include <windows.h>

#include <flutter_windows.h>

#include <algorithm>

#include "flutter_window.h"
#include "utils.h"

int APIENTRY wWinMain(_In_ HINSTANCE instance, _In_opt_ HINSTANCE prev,
                      _In_ wchar_t *command_line, _In_ int show_command) {
  // One Sakina at a time: a second launch brings the open window forward.
  HANDLE single = ::CreateMutexW(nullptr, TRUE, L"Local\\app.alhasan.sakina");
  if (single != nullptr && ::GetLastError() == ERROR_ALREADY_EXISTS) {
    if (HWND open = ::FindWindowW(L"FLUTTER_RUNNER_WIN32_WINDOW", nullptr)) {
      if (::IsIconic(open)) ::ShowWindow(open, SW_RESTORE);
      ::SetForegroundWindow(open);
    }
    return EXIT_SUCCESS;
  }

  // Attach to console when present (e.g., 'flutter run') or create a
  // new console when running with a debugger.
  if (!::AttachConsole(ATTACH_PARENT_PROCESS) && ::IsDebuggerPresent()) {
    CreateAndAttachConsole();
  }

  // Initialize COM, so that it is available for use in the library and/or
  // plugins.
  ::CoInitializeEx(nullptr, COINIT_APARTMENTTHREADED);

  flutter::DartProject project(L"data");

  std::vector<std::string> command_line_arguments =
      GetCommandLineArguments();

  project.set_dart_entrypoint_arguments(std::move(command_line_arguments));

  FlutterWindow window(project);
  // Open centred on the main screen, at most 1280 x 860 and within 90% of it.
  HMONITOR monitor = ::MonitorFromPoint({0, 0}, MONITOR_DEFAULTTOPRIMARY);
  MONITORINFO info{sizeof(MONITORINFO)};
  ::GetMonitorInfoW(monitor, &info);
  const double scale = FlutterDesktopGetDpiForMonitor(monitor) / 96.0;
  const int area_w = static_cast<int>((info.rcWork.right - info.rcWork.left) / scale);
  const int area_h = static_cast<int>((info.rcWork.bottom - info.rcWork.top) / scale);
  const int width = (std::min)(1280, area_w * 9 / 10);
  const int height = (std::min)(860, area_h * 9 / 10);
  Win32Window::Point origin(static_cast<int>(info.rcWork.left / scale) + (area_w - width) / 2,
                            static_cast<int>(info.rcWork.top / scale) + (area_h - height) / 2);
  Win32Window::Size size(width, height);
  // «سَكِينة» (the source stays ASCII so every compiler code page reads it alike).
  if (!window.Create(L"\u0633\u064E\u0643\u0650\u064A\u0646\u0629", origin, size)) {
    return EXIT_FAILURE;
  }
  window.SetQuitOnClose(true);

  ::MSG msg;
  while (::GetMessage(&msg, nullptr, 0, 0)) {
    ::TranslateMessage(&msg);
    ::DispatchMessage(&msg);
  }

  ::CoUninitialize();
  return EXIT_SUCCESS;
}
