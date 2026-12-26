#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/event/EventBus.hpp>
#include <hyprland/src/plugins/PluginAPI.hpp>

#include "bibata-cursor.hpp"

#include <sys/socket.h>
#include <sys/un.h>
#include <unistd.h>

#include <array>
#include <cerrno>
#include <charconv>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <optional>
#include <stdexcept>
#include <string>
#include <string_view>

namespace {
sockaddr_un address{};
int stream = -1;
wl_event_source* controlSource = nullptr;
std::string controlBuffer;
cursorfx::BibataCursor cursor;
wl_event_source* retryTimer = nullptr;
std::optional<Vector2D> lastSentPosition;
std::optional<Vector2D> lastSentCenter;
std::optional<bool> lastSentVisible;
CHyprSignalListener motion;
CHyprSignalListener button;
CHyprSignalListener cursorImage;

void disconnect() {
    if (controlSource)
        wl_event_source_remove(controlSource);
    controlSource = nullptr;
    if (stream >= 0)
        close(stream);
    stream = -1;
    controlBuffer.clear();
    cursor.disable();
    lastSentPosition.reset();
    lastSentCenter.reset();
    lastSentVisible.reset();
    if (retryTimer)
        wl_event_source_timer_update(retryTimer, 200);
}

void configure(std::string_view command) {
    if (command == "pointer off") {
        cursor.disable();
        return;
    }
    constexpr std::string_view prefix = "pointer ";
    if (!command.starts_with(prefix))
        return;
    command.remove_prefix(prefix.size());

    const auto take = [&command]() {
        const auto end = command.find(' ');
        const auto field = command.substr(0, end);
        command = end == std::string_view::npos ? std::string_view{} : command.substr(end + 1);
        return field;
    };
    const auto style = take();
    const auto colour = take();
    if ((style != "Modern" && style != "Original") || (colour != "Classic" && colour != "Ice" && colour != "Amber"))
        return;

    std::array<double, 5> values{};
    for (auto& value : values) {
        const auto field = take();
        if (field.empty())
            return;
        const auto result = std::from_chars(field.data(), field.data() + field.size(), value);
        if (result.ec != std::errc{} || result.ptr != field.data() + field.size() || !std::isfinite(value))
            return;
    }
    if (!command.empty())
        return;

    const bool ready = cursor.configure("Asahi-Bibata-" + std::string(style) + "-" + std::string(colour),
        static_cast<int>(std::lround(std::clamp(values[0], 16.0, 48.0))), {
            .inertia = std::clamp(values[1], 0.5, 2.0),
            .sensitivity = std::clamp(values[2], 0.35, 2.25),
            .damping = std::clamp(values[3], 0.45, 1.65),
            .returnSpeed = std::clamp(values[4], 0.5, 2.0),
        });
    const std::string_view status = ready ? "T 1\n" : "T 0\n";
    if (send(stream, status.data(), status.size(), MSG_DONTWAIT | MSG_NOSIGNAL) != static_cast<ssize_t>(status.size()))
        disconnect();
}

int receiveControl(int fd, uint32_t mask, void*) {
    if (mask & (WL_EVENT_HANGUP | WL_EVENT_ERROR)) {
        disconnect();
        return 0;
    }
    std::array<char, 256> data{};
    const auto count = recv(fd, data.data(), data.size(), MSG_DONTWAIT);
    if (count < 0 && (errno == EAGAIN || errno == EWOULDBLOCK || errno == EINTR))
        return 0;
    if (count <= 0 || controlBuffer.size() + static_cast<std::size_t>(count) > 1024) {
        disconnect();
        return 0;
    }
    controlBuffer.append(data.data(), static_cast<std::size_t>(count));
    for (auto end = controlBuffer.find('\n'); end != std::string::npos; end = controlBuffer.find('\n')) {
        configure(std::string_view(controlBuffer).substr(0, end));
        if (stream < 0)
            break;
        controlBuffer.erase(0, end + 1);
    }
    return 0;
}

void publish(char kind, const Vector2D& position) {
    if (stream < 0)
        return;

    const auto& image = Pointer::mgr()->currentCursorImage();
    const bool visible = g_pHyprRenderer->shouldRenderCursor() && (image.pBuffer || image.surface);
    // The animation publishes tightly cropped buffers. Their center moves around the click hotspot.
    const Vector2D center = image.pBuffer || image.surface ? image.logicalSize() / 2.0 - image.hotspot : Vector2D{};
    if (kind == 'M' && lastSentPosition == position && lastSentCenter == center && lastSentVisible == visible)
        return;

    // Hyprland uses logical coordinates. Millipixel integers keep the wire format locale-independent.
    char line[128];
    const int size = std::snprintf(line, sizeof(line), "%c %lld %lld %lld %lld %d\n", kind,
        std::llround(position.x * 1000), std::llround(position.y * 1000),
        std::llround(center.x * 1000), std::llround(center.y * 1000), visible);
    if (size <= 0 || size >= static_cast<int>(sizeof(line))
        || send(stream, line, size, MSG_DONTWAIT | MSG_NOSIGNAL) != size) {
        // Let the socket callback restore the theme outside the compositor's cursor-change signal.
        shutdown(stream, SHUT_RDWR);
        return;
    }
    lastSentPosition = position;
    lastSentCenter = center;
    lastSentVisible = visible;
}

int connectFrontend(void*) {
    if (stream >= 0)
        return 0;
    stream = socket(AF_UNIX, SOCK_STREAM | SOCK_NONBLOCK | SOCK_CLOEXEC, 0);
    if (stream < 0 || connect(stream, reinterpret_cast<const sockaddr*>(&address), sizeof(address)) < 0) {
        disconnect();
        return 0;
    }
    controlSource = wl_event_loop_add_fd(g_pCompositor->m_wlEventLoop, stream, WL_EVENT_READABLE, receiveControl, nullptr);
    if (!controlSource) {
        disconnect();
        return 0;
    }
    publish('M', Pointer::mgr()->position());
    return 0;
}
}

APICALL EXPORT std::string PLUGIN_API_VERSION() {
    return HYPRLAND_API_VERSION;
}

APICALL EXPORT PLUGIN_DESCRIPTION_INFO PLUGIN_INIT(HANDLE) {
    if (std::string_view(__hyprland_api_get_hash()) != __hyprland_api_get_client_hash())
        throw std::runtime_error("Cursor Effects: Hyprland build mismatch");

    const char* runtime = std::getenv("XDG_RUNTIME_DIR");
    if (!runtime)
        throw std::runtime_error("Cursor Effects: XDG_RUNTIME_DIR is unset");

    const auto path = std::string(runtime) + "/hypr/" + g_pCompositor->m_instanceSignature + "/.cursorfx";
    if (path.size() >= sizeof(address.sun_path))
        throw std::runtime_error("Cursor Effects: socket path is too long");
    address.sun_family = AF_UNIX;
    std::memcpy(address.sun_path, path.c_str(), path.size() + 1);

    retryTimer = wl_event_loop_add_timer(g_pCompositor->m_wlEventLoop, connectFrontend, nullptr);
    if (!retryTimer)
        throw std::runtime_error("Cursor Effects: cannot initialize control socket");
    cursor.init();
    wl_event_source_timer_update(retryTimer, 1);
    auto& mouse = Event::bus()->m_events.input.mouse;
    motion = mouse.move.listen([](Vector2D, Event::SCallbackInfo&) {
        cursor.pointerMoved();
        publish('M', Pointer::mgr()->position());
    });
    cursorImage = Pointer::mgr()->m_events.cursorChanged.listen([] {
        publish('M', Pointer::mgr()->position());
    });
    button = mouse.button.listen([](IPointer::SButtonEvent event, Event::SCallbackInfo&) {
        if (event.state == WL_POINTER_BUTTON_STATE_PRESSED)
            publish('C', Pointer::mgr()->position());
    });

    return {"asahi-cursor-effects", "Bibata cursor and pointer effects for Caelestia", "Asahi Caelestia M1", "2.2"};
}

APICALL EXPORT void PLUGIN_EXIT() {
    button.reset();
    motion.reset();
    cursorImage.reset();
    if (retryTimer)
        wl_event_source_remove(retryTimer);
    retryTimer = nullptr;
    disconnect();
    cursor.finish();
}
