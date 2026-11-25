#ifndef RUNNER_MEDIA_BRIDGE_H_
#define RUNNER_MEDIA_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/event_channel.h>
#include <flutter/method_channel.h>
#include <windows.h>

#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <memory>
#include <mutex>
#include <optional>
#include <string>
#include <thread>
#include <utility>
#include <vector>

// Bridges Windows' Global System Media Transport Controls (whatever any app
// is playing) to Flutter, with the same channel contract as Android:
//
//   Method channel "rest_ui/media": hasAccess, openAccessSettings, refresh,
//     toggle, next, previous, seek(ms).
//   Event channel "rest_ui/media/events": {access: bool, session: map?}.
//
// WinRT calls block, so they run on a worker thread; results are handed back
// to the platform thread through a message-only window.
class MediaBridge {
 public:
  explicit MediaBridge(flutter::BinaryMessenger* messenger);
  ~MediaBridge();

  MediaBridge(const MediaBridge&) = delete;
  MediaBridge& operator=(const MediaBridge&) = delete;

 private:
  struct Snapshot {
    bool has_session = false;
    std::string title;
    std::string artist;
    std::string album;
    std::string app;
    bool playing = false;
    bool can_seek = false;
    int64_t position_ms = 0;
    int64_t duration_ms = 0;
    double speed = 1.0;
    std::string art_key;
    std::vector<uint8_t> art;
  };

  void Worker();
  void Enqueue(std::string command, int64_t argument);
  void Deliver();
  static LRESULT CALLBACK WndProc(HWND hwnd, UINT message, WPARAM wparam,
                                  LPARAM lparam);

  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> methods_;
  std::unique_ptr<flutter::EventChannel<flutter::EncodableValue>> events_;
  std::unique_ptr<flutter::EventSink<flutter::EncodableValue>> sink_;
  std::string sent_art_key_;

  HWND window_ = nullptr;
  std::thread worker_;
  std::mutex mutex_;
  std::condition_variable wake_;
  std::deque<std::pair<std::string, int64_t>> commands_;
  std::optional<Snapshot> pending_;
  bool stop_ = false;
  bool refresh_ = false;
  std::atomic<bool> listening_{false};
};

#endif  // RUNNER_MEDIA_BRIDGE_H_
