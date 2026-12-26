#pragma once

#include "angular-motion.hpp"

#include <hyprland/src/Compositor.hpp>
#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/pointer/PointerManager.hpp>
#include <hyprland/src/pointer/cursor/CursorManager.hpp>
#include <hyprland/src/render/Renderer.hpp>
#include <hyprland/src/state/MonitorState.hpp>
#include <hyprland/src/xwayland/XWayland.hpp>

#define Time X11Time
#include <X11/Xcursor/Xcursor.h>
#undef Time
#include <gio/gio.h>

#include <array>
#include <chrono>
#include <cstdint>
#include <cstdlib>
#include <filesystem>
#include <memory>
#include <string>
#include <string_view>
#include <vector>

namespace cursorfx {

using Images = std::unique_ptr<XcursorImages, decltype(&XcursorImagesDestroy)>;
using Surface = std::unique_ptr<cairo_surface_t, decltype(&cairo_surface_destroy)>;

struct ArrowShape {
    std::string_view file;
    double heading = neutralHeading;
    bool badge = false;
};

inline ArrowShape arrowShape(std::string_view name) {
    using namespace std::literals;
    constexpr std::array normal = {"default"sv, "arrow"sv, "left_ptr"sv, "left-ptr"sv, "top_left_arrow"sv};
    constexpr std::array contextual = {"copy"sv, "link"sv, "context-menu"sv, "pointer-move"sv, "person"sv, "pin"sv};
    if (std::ranges::find(normal, name) != normal.end())
        return {"left_ptr"};
    if (name == "right_ptr" || name == "right-arrow")
        return {"right_ptr", -pi - neutralHeading};
    if (name == "center_ptr" || name == "up-arrow")
        return {"center_ptr", -pi / 2};
    if (name == "progress" || name == "left_ptr_watch" || name == "half-busy")
        return {"left_ptr_watch", neutralHeading, true};
    if (name == "person-select" || name == "location-select")
        return {name == "person-select" ? "person" : "pin", neutralHeading, true};
    if (std::ranges::find(contextual, name) != contextual.end())
        return {name, neutralHeading, true};
    // The pinned theme draws Help as a standalone question mark and dnd-link as a hand.
    return {};
}

class BibataCursor {
  public:
    using Clock = std::chrono::steady_clock;
    using Milliseconds = std::chrono::milliseconds;

    void init() {
        timer = wl_event_loop_add_timer(g_pCompositor->m_wlEventLoop, timerExpired, this);
        cursorChanged = Pointer::mgr()->m_events.cursorChanged.listen([this] {
            if (!publishing && !theme.empty()) {
                dirty = true;
                queueFrame(1);
            }
        });
    }

    void finish() {
        cursorChanged.reset();
        disable();
        if (timer)
            wl_event_source_remove(timer);
        timer = nullptr;
    }

    bool configure(std::string themeName, int size, MotionSettings value) {
        settings = value;
        if (themeName == theme && size == logicalSize)
            return true;
        if (!timer || !load(themeName, "left_ptr", size)) {
            disable();
            return false;
        }

        if (theme.empty()) {
            const auto position = Pointer::mgr()->position();
            motion.reset(position.x, position.y);
            lastFrame = {};
            motionDeadline = {};
            saveDefaults();
        }
        theme = std::move(themeName);
        logicalSize = size;
        variants.clear();
        applyTheme(theme, logicalSize);
        dirty = true;
        queueFrame(1);
        return true;
    }

    void disable() {
        if (theme.empty())
            return;
        theme.clear();
        if (timer)
            wl_event_source_timer_update(timer, 0);
        pending = false;
        variants.clear();
        activeShape = {};
        owned.reset();
        applyTheme(previousTheme, previousSize);
        if (desktopSettings) {
            // Restore GTK's independent values as well, including inherited defaults.
            restoreKey("cursor-theme", previousGtkTheme);
            restoreKey("cursor-size", previousGtkSize);
            g_clear_pointer(&previousGtkTheme, g_variant_unref);
            g_clear_pointer(&previousGtkSize, g_variant_unref);
            g_clear_object(&desktopSettings);
        }
    }

    void queueFrame(int delay) {
        schedule(Clock::now() + Milliseconds(delay));
    }

    void pointerMoved() {
        schedule(motionDeadline);
    }

  private:
    void schedule(Clock::time_point deadline) {
        if (theme.empty() || !timer)
            return;
        const auto now = Clock::now();
        deadline = std::max(deadline, now + Milliseconds(1));
        if (!pending || deadline < nextFrame) {
            const auto delay = std::chrono::round<Milliseconds>(deadline - now).count();
            pending = wl_event_source_timer_update(timer, static_cast<int>(delay)) == 0;
            nextFrame = deadline;
        }
    }

    using CursorBuffer = Pointer::Cursor::CCursorBuffer;
    using ImageData = Pointer::CPointerManager::SCursorImageData;

    struct Variant {
        float scale;
        Images body{nullptr, XcursorImagesDestroy};
        Images badge{nullptr, XcursorImagesDestroy};
    };

    static int timerExpired(void* data) {
        auto& self = *static_cast<BibataCursor*>(data);
        self.pending = false;
        self.frame();
        return 0;
    }

    static std::filesystem::path themeDirectory(const std::string& name) {
        if (const char* data = std::getenv("XDG_DATA_HOME"); data && *data)
            return std::filesystem::path(data) / "icons" / name / "cursors";
        const char* home = std::getenv("HOME");
        return home ? std::filesystem::path(home) / ".local/share/icons" / name / "cursors" : std::filesystem::path{};
    }

    static Images load(const std::string& name, std::string_view file, int size) {
        const auto directory = themeDirectory(name);
        return Images(directory.empty() ? nullptr : XcursorFilenameLoadImages((directory / file).c_str(), size), XcursorImagesDestroy);
    }

    void restoreKey(const char* key, GVariant* previous) {
        if (previous)
            g_settings_set_value(desktopSettings, key, previous);
        else
            g_settings_reset(desktopSettings, key);
    }

    void saveDefaults() {
        auto* source = g_settings_schema_source_get_default();
        auto* schema = source ? g_settings_schema_source_lookup(source, "org.gnome.desktop.interface", true) : nullptr;
        if (schema) {
            desktopSettings = g_settings_new_full(schema, nullptr, nullptr);
            g_settings_schema_unref(schema);
            previousGtkTheme = g_settings_get_user_value(desktopSettings, "cursor-theme");
            previousGtkSize = g_settings_get_user_value(desktopSettings, "cursor-size");
        }
        const auto* hyprTheme = std::getenv("HYPRCURSOR_THEME");
        const auto* xTheme = std::getenv("XCURSOR_THEME");
        if (hyprTheme && *hyprTheme)
            previousTheme = hyprTheme;
        else if (xTheme && *xTheme)
            previousTheme = xTheme;
        else {
            gchar* desktopTheme = desktopSettings ? g_settings_get_string(desktopSettings, "cursor-theme") : nullptr;
            previousTheme = desktopTheme ? desktopTheme : "";
            g_free(desktopTheme);
        }
        const auto& monitors = State::monitorState()->monitors();
        float scale = 1;
        for (const auto& monitor : monitors)
            scale = std::max(scale, monitor->m_scale);
        previousSize = static_cast<int>(std::lround(Pointer::Cursor::mgr()->getScaledSize() / scale));
    }

    void applyTheme(const std::string& name, int size) {
        auto& cursorManager = Pointer::Cursor::mgr();
        const auto& last = g_pHyprRenderer->m_lastCursorData;
        const std::string visibleName = last.surf.has_value() ? "" : last.name;
        publishing = true;
        cursorManager->changeTheme(name, size);
        if (!visibleName.empty() && g_pHyprRenderer->shouldRenderCursor())
            g_pHyprRenderer->setCursorFromName(visibleName, true);
        if (g_pXWayland)
            cursorManager->setXWaylandCursor();
        publishing = false;
    }

    std::vector<float> outputScales(const Vector2D& position, float& refreshRate) const {
        std::vector<float> scales;
        for (const auto& monitor : State::monitorState()->monitors()) {
            if (std::ranges::find(scales, monitor->m_scale) == scales.end())
                scales.push_back(monitor->m_scale);
            const CBox geometry{monitor->m_position, monitor->m_size};
            if (geometry.containsPoint(position))
                refreshRate = std::clamp(monitor->m_refreshRate, 30.F, 240.F);
        }
        if (scales.empty())
            scales.push_back(1);
        return scales;
    }

    void loadVariants(const ArrowShape& shape, const std::vector<float>& scales) {
        variants.clear();
        for (float scale : scales) {
            const int size = static_cast<int>(std::lround(logicalSize * scale));
            Variant variant{.scale = scale, .body = load(theme, shape.badge ? "left_ptr" : shape.file, size)};
            if (shape.badge)
                variant.badge = load(theme, shape.file, size);
            if (variant.body && (!shape.badge || variant.badge))
                variants.push_back(std::move(variant));
        }
    }

    static void paint(cairo_t* context, XcursorImage& image, double x, double y) {
        Surface sprite(cairo_image_surface_create_for_data(reinterpret_cast<unsigned char*>(image.pixels),
            CAIRO_FORMAT_ARGB32, image.width, image.height, image.width * 4), cairo_surface_destroy);
        cairo_set_source_surface(context, sprite.get(), x, y);
        cairo_pattern_set_filter(cairo_get_source(context), CAIRO_FILTER_BILINEAR);
        cairo_paint(context);
    }

    ImageData draw(const Variant& variant, double angle, int elapsed, int& next) const {
        auto& body = *variant.body->images[0];
        const double outputSize = logicalSize * variant.scale;
        // The temporary canvas encloses the geometric sweep. Only occupied pixels are sent to the cursor plane.
        const int center = static_cast<int>(std::ceil(outputSize * 1.6)) + 2;
        const int extent = 2 * center + 1;
        Surface surface(cairo_image_surface_create(CAIRO_FORMAT_ARGB32, extent, extent), cairo_surface_destroy);
        const std::unique_ptr<cairo_t, decltype(&cairo_destroy)> context(cairo_create(surface.get()), cairo_destroy);
        if (cairo_status(context.get()) != CAIRO_STATUS_SUCCESS)
            return {};
        auto* cr = context.get();
        cairo_translate(cr, center, center);
        cairo_save(cr);
        cairo_rotate(cr, angle);
        cairo_scale(cr, outputSize / body.size, outputSize / body.size);
        paint(cr, body, -static_cast<double>(body.xhot), -static_cast<double>(body.yhot));
        cairo_restore(cr);

        Vector2D pivot = {static_cast<double>(body.xhot) / body.size, static_cast<double>(body.yhot) / body.size};
        if (variant.badge) {
            auto& images = *variant.badge;
            int duration = 0;
            for (int i = 0; i < images.nimage && images.nimage > 1; ++i)
                duration += std::max(1u, images.images[i]->delay);
            int phase = duration == 0 ? 0 : elapsed % duration;
            int index = 0;
            for (; index + 1 < images.nimage && phase >= static_cast<int>(std::max(1u, images.images[index]->delay)); ++index)
                phase -= std::max(1u, images.images[index]->delay);
            auto& badge = *images.images[index];
            if (duration > 0)
                next = std::min(next, static_cast<int>(std::max(1u, badge.delay)) - phase);

            const bool round = theme.find("Original") != std::string::npos || activeShape == "left_ptr_watch";
            const double cx = (round ? 118.0 : 164.0) / 256;
            const double cy = (round ? 162.0 : 72.0) / 256;
            const double dx = (cx - pivot.x) * outputSize;
            const double dy = (cy - pivot.y) * outputSize;
            cairo_translate(cr, dx * std::cos(angle) - dy * std::sin(angle), dx * std::sin(angle) + dy * std::cos(angle));
            cairo_scale(cr, outputSize / 256, outputSize / 256);
            if (round) {
                cairo_arc(cr, 0, 0, 79.5, 0, 2 * pi);
            } else {
                constexpr double corner = 58;
                cairo_arc(cr, 7, -7, corner, -pi / 2, 0);
                cairo_arc(cr, 7, 7, corner, 0, pi / 2);
                cairo_arc(cr, -7, 7, corner, pi / 2, pi);
                cairo_arc(cr, -7, -7, corner, pi, 1.5 * pi);
            }
            cairo_close_path(cr);
            cairo_clip(cr);
            cairo_scale(cr, 256.0 / badge.size, 256.0 / badge.size);
            paint(cr, badge, -cx * badge.size, -cy * badge.size);
        }
        cairo_surface_flush(surface.get());

        const auto* pixels = cairo_image_surface_get_data(surface.get());
        const int stride = cairo_image_surface_get_stride(surface.get());
        int left = center, right = center, top = center, bottom = center;
        for (int y = 0; y < extent; ++y) {
            for (int x = 0; x < extent; ++x) {
                if (pixels[y * stride + x * 4 + 3] == 0)
                    continue;
                left = std::min(left, x);
                right = std::max(right, x);
                top = std::min(top, y);
                bottom = std::max(bottom, y);
            }
        }

        const int width = right - left + 1, height = bottom - top + 1;
        std::vector<uint8_t> clipped;
        clipped.reserve(4 * width * height);
        for (int y = top; y <= bottom; ++y) {
            const auto* row = pixels + y * stride + left * 4;
            clipped.insert(clipped.end(), row, row + width * 4);
        }
        const Vector2D size{width, height};
        const Vector2D hotspot{center - left, center - top};
        return {.pBuffer = makeShared<CursorBuffer>(clipped.data(), size, hotspot), .bufferTex = {},
            .hotspot = hotspot / variant.scale, .size = size, .scale = variant.scale};
    }

    void frame() {
        if (theme.empty())
            return;
        auto& pointer = Pointer::mgr();
        const auto position = pointer->position();
        const auto& image = pointer->currentCursorImage();
        const auto& last = g_pHyprRenderer->m_lastCursorData;
        const auto shape = !last.surf.has_value() && !image.surface && image.pBuffer && g_pHyprRenderer->shouldRenderCursor()
            ? arrowShape(last.name) : ArrowShape{};

        float refreshRate = 60;
        const auto scales = outputScales(position, refreshRate);
        const auto now = Clock::now();
        const auto period = std::chrono::duration_cast<Clock::duration>(std::chrono::duration<double>(1.0 / refreshRate));
        // Keep the output cadence independent of cursor rasterization and timer rounding.
        if (period != framePeriod || motionDeadline < now - period)
            motionDeadline = now;
        framePeriod = period;
        if (motionDeadline <= now + std::chrono::microseconds(500))
            motionDeadline += period;

        const bool wasMoving = !motion.resting();
        const double elapsed = lastFrame.time_since_epoch().count() == 0 ? 1.0 / refreshRate
            : std::chrono::duration<double>(now - lastFrame).count();
        motion.step(position.x, position.y, elapsed, settings);
        lastFrame = now;

        if (shape.file.empty()) {
            owned.reset();
            activeShape = {};
            if (!motion.resting())
                schedule(motionDeadline);
            return;
        }
        if (activeShape != shape.file) {
            activeShape = shape.file;
            animationStarted = now;
            dirty = true;
        }
        if (dirty || scales != loadedScales) {
            loadVariants(shape, scales);
            loadedScales = scales;
        }

        const bool animated = shape.file == "left_ptr_watch";
        int next = 1000;
        if (dirty || wasMoving || !motion.resting() || animated || owned != image.pBuffer) {
            const auto age = std::chrono::duration_cast<std::chrono::milliseconds>(now - animationStarted).count();
            std::vector<ImageData> frames;
            for (const auto& variant : variants) {
                auto rendered = draw(variant, motion.rotation(shape.heading), static_cast<int>(age % 86400000), next);
                if (rendered.pBuffer)
                    frames.push_back(std::move(rendered));
            }
            if (!frames.empty()) {
                publishing = true;
                pointer->setCursorBuffers(frames);
                owned = pointer->currentCursorImage().pBuffer;
                publishing = false;
            }
        }
        dirty = false;
        if (!motion.resting())
            schedule(std::min(motionDeadline, now + Milliseconds(next)));
        else if (animated && !variants.empty())
            schedule(now + Milliseconds(next));
    }

    MotionSettings settings;
    AngularMotion motion;
    std::vector<Variant> variants;
    std::vector<float> loadedScales;
    std::string theme;
    std::string previousTheme;
    std::string_view activeShape;
    int logicalSize = 24;
    int previousSize = 24;
    GSettings* desktopSettings{};
    GVariant* previousGtkTheme{};
    GVariant* previousGtkSize{};
    Clock::time_point lastFrame{};
    Clock::time_point nextFrame{};
    Clock::time_point motionDeadline{};
    Clock::duration framePeriod{};
    Clock::time_point animationStarted{};
    SP<Aquamarine::IBuffer> owned;
    CHyprSignalListener cursorChanged;
    wl_event_source* timer{};
    bool pending = false;
    bool dirty = false;
    bool publishing = false;
};
}
