import Foundation
import Combine
import CoreMotion

/// Monitora inclinação e movimento do pulso (Apple Watch) para dar vida
/// físico-digital ao avatar, inspirado na reatividade do Muse Charm.
final class WristMotionManager: ObservableObject {
    @Published var tiltX: Double = 0.0   // -1.0 ... 1.0
    @Published var tiltY: Double = 0.0   // -1.0 ... 1.0
    @Published var shakeTrigger: Int = 0

    private let motionManager = CMMotionManager()
    private var lastShakeTime: Date = .distantPast

    func start() {
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        motionManager.deviceMotionUpdateInterval = 1.0 / 30.0
        motionManager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }

            let gx = max(-1.0, min(1.0, motion.gravity.x * 1.4))
            let gy = max(-1.0, min(1.0, (motion.gravity.y + 0.5) * 1.4))

            // Suavização exponencial para movimento fluido
            self.tiltX = self.tiltX * 0.82 + gx * 0.18
            self.tiltY = self.tiltY * 0.82 + gy * 0.18

            let accel = motion.userAcceleration
            let magnitude = sqrt(accel.x * accel.x + accel.y * accel.y + accel.z * accel.z)
            if magnitude > 1.85, Date().timeIntervalSince(self.lastShakeTime) > 1.1 {
                self.lastShakeTime = Date()
                self.shakeTrigger += 1
            }
        }
    }

    func stop() {
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
    }
}
