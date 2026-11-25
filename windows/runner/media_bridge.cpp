#include "media_bridge.h"

#include <flutter/event_stream_handler_functions.h>
#include <flutter/standard_method_codec.h>
#include <unknwn.h>
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Media.Control.h>
#include <winrt/Windows.Storage.Streams.h>

#include <chrono>
#include <cstring>

namespace {

using flutter::EncodableMap;
using flutter::EncodableValue;
using winrt::Windows::Media::Control::GlobalSystemMediaTransportControlsSession;
using winrt::Windows::Media::Control::
    GlobalSystemMediaTransportControlsSessionManager;
using winrt::Windows::Media::Control::
    GlobalSystemMediaTransportControlsSessionPlaybackStatus;
using winrt::Windows::Storage::Streams::Buffer;
using winrt::Windows::Storage::Streams::InputStreamOptions;
using winrt::Windows::Storage::Streams::IRandomAccessStreamReference;

constexpr UINT kDeliverMessage = WM_APP + 41;
constexpr wchar_t kWindowClass[] = L"RestUiMediaBridge";
constexpr uint32_t kMaxArtBytes = 4 * 1024 * 1024;

int64_t ToMs(winrt::Windows::Foundation::TimeSpan span) {
  return std::chrono::duration_cast<std::chrono::milliseconds>(span).count();
}

// "Spotify.exe" -> "Spotify"; "Microsoft.ZuneMusic_8wekyb3d8bbwe!App" ->
// "ZuneMusic".
std::string FriendlyAppName(const std::string& id) {
  std::string name = id;
  const auto bang = name.find('!');
  if (bang != std::string::npos) {
    name = name.substr(0, bang);
    const auto underscore = name.find('_');
    if (underscore != std::string::npos) name = name.substr(0, underscore);
    const auto dot = name.rfind('.');
    if (dot != std::string::npos) name = name.substr(dot + 1);
  }
  const auto slash = name.find_last_of("\\/");
  if (slash != std::string::npos) name = name.substr(slash + 1);
  if (name.size() > 4 && _stricmp(name.c_str() + name.size() - 4, ".exe") == 0) {
    name = name.substr(0, name.size() - 4);
  }
  return name;
}

std::vector<uint8_t> ReadThumbnail(const IRandomAccessStreamReference& ref) {
  std::vector<uint8_t> bytes;
  if (!ref) return bytes;
  auto stream = ref.OpenReadAsync().get();
  const auto size = static_cast<uint32_t>(stream.Size());
  if (size == 0 || size > kMaxArtBytes) return bytes;
  Buffer buffer(size);
  auto result = stream.ReadAsync(buffer, size, InputStreamOptions::None).get();
  bytes.assign(result.data(), result.data() + result.Length());
  return bytes;
}

}  // namespace

MediaBridge::MediaBridge(flutter::BinaryMessenger* messenger) {
  WNDCLASSW wc{};
  wc.lpfnWndProc = &MediaBridge::WndProc;
  wc.hInstance = GetModuleHandle(nullptr);
  wc.lpszClassName = kWindowClass;
  RegisterClassW(&wc);
  window_ = CreateWindowExW(0, kWindowClass, L"", 0, 0, 0, 0, 0, HWND_MESSAGE,
                            nullptr, wc.hInstance, nullptr);
  SetWindowLongPtr(window_, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(this));

  methods_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "rest_ui/media", &flutter::StandardMethodCodec::GetInstance());
  methods_->SetMethodCallHandler(
      [this](const flutter::MethodCall<EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
        const auto& method = call.method_name();
        if (method == "hasAccess") {
          result->Success(EncodableValue(true));
          return;
        }
        if (method == "refresh" || method == "openAccessSettings") {
          Enqueue("", 0);
          result->Success();
          return;
        }
        if (method == "toggle" || method == "next" || method == "previous" ||
            method == "seek") {
          int64_t argument = 0;
          if (const auto* v = std::get_if<int32_t>(call.arguments())) {
            argument = *v;
          } else if (const auto* w = std::get_if<int64_t>(call.arguments())) {
            argument = *w;
          }
          Enqueue(method, argument);
          result->Success();
          return;
        }
        result->NotImplemented();
      });

  events_ = std::make_unique<flutter::EventChannel<EncodableValue>>(
      messenger, "rest_ui/media/events",
      &flutter::StandardMethodCodec::GetInstance());
  events_->SetStreamHandler(
      std::make_unique<flutter::StreamHandlerFunctions<EncodableValue>>(
          [this](const EncodableValue*,
                 std::unique_ptr<flutter::EventSink<EncodableValue>>&& events)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            sink_ = std::move(events);
            sent_art_key_.clear();
            listening_ = true;
            Enqueue("", 0);
            return nullptr;
          },
          [this](const EncodableValue*)
              -> std::unique_ptr<flutter::StreamHandlerError<EncodableValue>> {
            listening_ = false;
            sink_.reset();
            return nullptr;
          }));

  worker_ = std::thread([this] { Worker(); });
}

MediaBridge::~MediaBridge() {
  {
    std::lock_guard<std::mutex> lock(mutex_);
    stop_ = true;
  }
  wake_.notify_all();
  if (worker_.joinable()) worker_.join();
  if (window_) {
    SetWindowLongPtr(window_, GWLP_USERDATA, 0);
    DestroyWindow(window_);
  }
  events_.reset();
  methods_.reset();
}

void MediaBridge::Enqueue(std::string command, int64_t argument) {
  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (command.empty()) {
      refresh_ = true;
    } else {
      commands_.emplace_back(std::move(command), argument);
    }
  }
  wake_.notify_all();
}

void MediaBridge::Worker() {
  winrt::init_apartment(winrt::apartment_type::multi_threaded);
  GlobalSystemMediaTransportControlsSessionManager manager{nullptr};
  std::string art_key;
  std::vector<uint8_t> art;

  while (true) {
    std::deque<std::pair<std::string, int64_t>> commands;
    {
      std::unique_lock<std::mutex> lock(mutex_);
      (void)wake_.wait_for(lock, std::chrono::seconds(1),
                     [this] { return stop_ || refresh_ || !commands_.empty(); });
      if (stop_) break;
      commands.swap(commands_);
      refresh_ = false;
    }
    if (!listening_ && commands.empty()) continue;

    Snapshot snap;
    try {
      if (!manager) {
        manager = GlobalSystemMediaTransportControlsSessionManager::RequestAsync().get();
      }
      GlobalSystemMediaTransportControlsSession session = manager.GetCurrentSession();
      if (session) {
        for (const auto& [command, argument] : commands) {
          if (command == "toggle") {
            session.TryTogglePlayPauseAsync().get();
          } else if (command == "next") {
            session.TrySkipNextAsync().get();
          } else if (command == "previous") {
            session.TrySkipPreviousAsync().get();
          } else if (command == "seek") {
            // Positions are in 100 ns ticks.
            session.TryChangePlaybackPositionAsync(argument * 10000).get();
          }
        }
        if (!commands.empty()) std::this_thread::sleep_for(std::chrono::milliseconds(200));

        const auto props = session.TryGetMediaPropertiesAsync().get();
        const auto info = session.GetPlaybackInfo();
        const auto timeline = session.GetTimelineProperties();

        snap.has_session = true;
        snap.title = winrt::to_string(props.Title());
        snap.artist = winrt::to_string(props.Artist());
        snap.album = winrt::to_string(props.AlbumTitle());
        snap.app = FriendlyAppName(winrt::to_string(session.SourceAppUserModelId()));
        snap.playing = info.PlaybackStatus() ==
                       GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing;
        snap.can_seek = info.Controls().IsPlaybackPositionEnabled();
        if (const auto rate = info.PlaybackRate()) snap.speed = rate.Value();

        // The timeline is a snapshot from LastUpdatedTime; bring it to now.
        auto position = timeline.Position() - timeline.StartTime();
        if (snap.playing) {
          position += winrt::clock::now() - timeline.LastUpdatedTime();
        }
        snap.position_ms = ToMs(position);
        snap.duration_ms = ToMs(timeline.EndTime() - timeline.StartTime());

        const std::string key = snap.app + "|" + snap.title + "|" + snap.artist;
        if (key != art_key) {
          art_key = key;
          art.clear();
          try {
            art = ReadThumbnail(props.Thumbnail());
          } catch (...) {
          }
        }
        snap.art_key = art_key;
        snap.art = art;
      }
    } catch (...) {
      snap = Snapshot();
    }

    {
      std::lock_guard<std::mutex> lock(mutex_);
      pending_ = std::move(snap);
    }
    PostMessage(window_, kDeliverMessage, 0, 0);
  }

  winrt::uninit_apartment();
}

void MediaBridge::Deliver() {
  std::optional<Snapshot> snap;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    snap.swap(pending_);
  }
  if (!snap || !sink_) return;

  EncodableValue session;
  if (snap->has_session && !snap->title.empty()) {
    EncodableMap map{
        {EncodableValue("title"), EncodableValue(snap->title)},
        {EncodableValue("artist"), EncodableValue(snap->artist)},
        {EncodableValue("album"), EncodableValue(snap->album)},
        {EncodableValue("appName"), EncodableValue(snap->app)},
        {EncodableValue("playing"), EncodableValue(snap->playing)},
        {EncodableValue("canSeek"), EncodableValue(snap->can_seek)},
        {EncodableValue("position"), EncodableValue(snap->position_ms)},
        {EncodableValue("duration"), EncodableValue(snap->duration_ms)},
        {EncodableValue("speed"), EncodableValue(snap->speed)},
        {EncodableValue("artKey"), EncodableValue(snap->art_key)},
    };
    // Artwork only crosses the channel when the track changes.
    if (snap->art_key != sent_art_key_ && !snap->art.empty()) {
      map[EncodableValue("art")] = EncodableValue(snap->art);
      sent_art_key_ = snap->art_key;
    }
    session = EncodableValue(map);
  } else {
    // Dart drops its cached artwork with the session; resend it next time.
    sent_art_key_.clear();
  }
  sink_->Success(EncodableValue(EncodableMap{
      {EncodableValue("access"), EncodableValue(true)},
      {EncodableValue("session"), session},
  }));
}

LRESULT CALLBACK MediaBridge::WndProc(HWND hwnd, UINT message, WPARAM wparam,
                                      LPARAM lparam) {
  if (message == kDeliverMessage) {
    auto* self = reinterpret_cast<MediaBridge*>(GetWindowLongPtr(hwnd, GWLP_USERDATA));
    if (self) self->Deliver();
    return 0;
  }
  return DefWindowProc(hwnd, message, wparam, lparam);
}
