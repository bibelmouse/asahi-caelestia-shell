#pragma once

#include <algorithm>
#include <cmath>
#include <numbers>

namespace cursorfx {

inline constexpr double pi = std::numbers::pi_v<double>;
inline constexpr double neutralHeading = -2.05;

struct MotionSettings {
    double inertia = 1;
    double sensitivity = 1;
    double damping = 0.85;
    double returnSpeed = 1;
};

class AngularMotion {
  public:
    void reset(double x, double y) {
        *this = {};
        previousX = x;
        previousY = y;
    }

    void step(double x, double y, double elapsed, const MotionSettings& settings) {
        const double dt = std::clamp(elapsed, 0.001, 0.035);
        const double dx = x - previousX;
        const double dy = y - previousY;
        previousX = x;
        previousY = y;

        const double speed = std::hypot(dx, dy) / dt;
        const double limit = std::max(1.0, speed / 4500.0);
        const double filter = -std::expm1(-dt / 0.024);
        velocityX += (dx / (dt * limit) - velocityX) * filter;
        velocityY += (dy / (dt * limit) - velocityY) * filter;

        const double weight = std::clamp((std::hypot(velocityX, velocityY) * settings.sensitivity - 15.0) / 420.0, 0.0, 1.0);
        const double targetBlend = weight * weight * (3 - 2 * weight);
        blend += (targetBlend - blend) * -std::expm1(-dt / 0.045);
        const double target = std::atan2(velocityY, velocityX) - neutralHeading;
        const double frequency = (15 * settings.returnSpeed * (1 - targetBlend) + 32 * targetBlend) / std::sqrt(settings.inertia);
        const int steps = static_cast<int>(std::ceil(dt / 0.002));
        const double h = dt / steps;
        for (int i = 0; i < steps; ++i) {
            const double towardMovement = std::remainder(target - angle, 2 * pi);
            const double towardRest = std::remainder(-angle, 2 * pi);
            const double error = std::lerp(towardRest, towardMovement, targetBlend);
            angularVelocity += (frequency * frequency * error - 2 * settings.damping * frequency * angularVelocity) * h;
            angle = std::remainder(angle + angularVelocity * h, 2 * pi);
        }

        if (resting())
            reset(x, y);
    }

    double rotation(double restHeading) const {
        return angle + (neutralHeading - restHeading) * blend;
    }

    bool resting() const {
        return std::hypot(velocityX, velocityY) < 3 && std::abs(angle) < 0.003
            && std::abs(angularVelocity) < 0.025 && blend < 0.003;
    }

  private:
    double previousX{};
    double previousY{};
    double velocityX{};
    double velocityY{};
    double angle{};
    double angularVelocity{};
    double blend{};
};
}
