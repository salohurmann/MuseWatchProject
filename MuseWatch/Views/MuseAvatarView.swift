import SwiftUI

/// Avatar minimalista e interativo em 60 fps inspirado no Muse Charm:
/// tela OLED preta limpa, corpo orgânico fluido, olhos expressivos,
/// reação a voz (RMS), carinho, toques e inclinação do pulso.
struct MuseAvatarView: View {
    let state: MuseState
    let inputPower: Float
    let outputPower: Float
    let jumpTrigger: Int
    let scaleBoost: Double
    var tiltX: Double = 0.0
    var tiltY: Double = 0.0
    var isHappyPetting: Bool = false
    var shakeTrigger: Int = 0

    @State private var jumpOffset: CGFloat = 0
    @State private var spinAngle: Double = 0

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                drawMuse(in: &context, size: size, time: t)
            }
            .offset(y: jumpOffset)
            .rotationEffect(.degrees(spinAngle))
        }
        .ignoresSafeArea()
        .onChange(of: jumpTrigger) { _, _ in
            withAnimation(.spring(response: 0.15, dampingFraction: 0.42)) {
                jumpOffset = -11
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.13) {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.56)) {
                    jumpOffset = 0
                }
            }
        }
        .onChange(of: shakeTrigger) { _, _ in
            withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) {
                spinAngle += 360
            }
        }
    }

    private func drawMuse(in context: inout GraphicsContext, size: CGSize, time t: TimeInterval) {
        let center = CGPoint(x: size.width / 2, y: size.height / 2 + 2)
        let energy: Double = {
            switch state {
            case .listening: return Double(inputPower)
            case .speaking:  return Double(outputPower)
            case .thinking:  return 0.32 + 0.22 * sin(t * 6.5)
            case .error:     return 0.0
            case .idle:      return isHappyPetting ? 0.22 : 0.05
            }
        }()

        let breath = sin(t * 2.2) * 0.028
        let bounceY: Double = {
            if isHappyPetting { return -abs(sin(t * 11.0)) * 7.0 }
            switch state {
            case .listening: return -energy * 16.0 - abs(sin(t * 7.5)) * energy * 5.0
            case .speaking:  return -abs(sin(t * 9.5)) * (3.5 + energy * 13.0)
            case .thinking:  return sin(t * 4.5) * 5.0
            case .error:     return 6.0
            case .idle:      return sin(t * 1.9) * 3.0
            }
        }()

        let stretchY = (1.0 + breath + energy * 0.14) * scaleBoost
        let squashX = (1.0 - breath * 0.55 - energy * 0.07) * scaleBoost

        let minDim = min(size.width, size.height)
        let baseWidth = minDim * 0.64 * squashX
        let baseHeight = minDim * 0.58 * stretchY

        // Paleta limpa e orgânica (alta legibilidade no OLED preto puro)
        let bodyColors: [Color] = {
            if isHappyPetting {
                return [Color(red: 0.98, green: 0.68, blue: 0.85), Color(red: 0.58, green: 0.45, blue: 1.0)]
            }
            switch state {
            case .idle:      return [Color(red: 0.34, green: 0.64, blue: 1.0), Color(red: 0.46, green: 0.34, blue: 0.98)]
            case .listening: return [Color(red: 0.18, green: 0.88, blue: 0.76), Color(red: 0.14, green: 0.56, blue: 0.98)]
            case .thinking:  return [Color(red: 0.74, green: 0.42, blue: 1.0), Color(red: 0.96, green: 0.40, blue: 0.72)]
            case .speaking:  return [Color(red: 0.32, green: 0.78, blue: 1.0), Color(red: 0.56, green: 0.44, blue: 1.0)]
            case .error:     return [Color(red: 0.96, green: 0.32, blue: 0.36), Color(red: 0.74, green: 0.18, blue: 0.40)]
            }
        }()

        let bodyCenter = CGPoint(
            x: center.x + tiltX * 7.0,
            y: center.y + bounceY + tiltY * 5.0
        )

        // 1. Halo ambiente minimalista (sutil no OLED)
        let glowRadius = max(baseWidth, baseHeight) * (0.76 + energy * 0.24)
        let glowRect = CGRect(
            x: bodyCenter.x - glowRadius,
            y: bodyCenter.y - glowRadius,
            width: glowRadius * 2,
            height: glowRadius * 2
        )
        context.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: [
                    bodyColors[0].opacity(0.24 + energy * 0.26),
                    bodyColors[1].opacity(0.06),
                    .clear
                ]),
                center: bodyCenter,
                startRadius: min(baseWidth, baseHeight) * 0.18,
                endRadius: glowRadius
            )
        )

        // 2. Anel acústico único e clean (apenas quando ouvindo ou falando)
        if state == .listening || state == .speaking {
            let phase = (t * 1.15).truncatingRemainder(dividingBy: 1.0)
            let ringScale = 1.04 + phase * (0.28 + energy * 0.28)
            let ringW = baseWidth * ringScale
            let ringH = baseHeight * ringScale
            let ringRect = CGRect(
                x: bodyCenter.x - ringW / 2,
                y: bodyCenter.y - ringH / 2,
                width: ringW,
                height: ringH
            )
            context.stroke(
                Path(roundedRect: ringRect, cornerRadius: min(ringW, ringH) * 0.48),
                with: .color(bodyColors[0].opacity((1.0 - phase) * (0.28 + energy * 0.42))),
                lineWidth: 1.6
            )
        }

        // 3. Corpo principal estilo "pebble" super-clean
        let bodyRect = CGRect(
            x: bodyCenter.x - baseWidth / 2,
            y: bodyCenter.y - baseHeight / 2,
            width: baseWidth,
            height: baseHeight
        )
        let cornerRadius = min(baseWidth, baseHeight) * 0.46
        let bodyPath = Path(roundedRect: bodyRect, cornerRadius: cornerRadius)

        context.fill(
            bodyPath,
            with: .linearGradient(
                Gradient(colors: bodyColors),
                startPoint: CGPoint(x: bodyRect.midX - baseWidth * 0.15, y: bodyRect.minY),
                endPoint: CGPoint(x: bodyRect.midX + baseWidth * 0.15, y: bodyRect.maxY)
            )
        )

        // 4. Reflexo difuso superior (acabamento vítreo clean)
        let highlightRect = CGRect(
            x: bodyCenter.x - baseWidth * 0.28,
            y: bodyRect.minY + baseHeight * 0.08,
            width: baseWidth * 0.56,
            height: baseHeight * 0.17
        )
        context.fill(
            Path(ellipseIn: highlightRect),
            with: .linearGradient(
                Gradient(colors: [.white.opacity(0.28), .white.opacity(0.0)]),
                startPoint: CGPoint(x: highlightRect.midX, y: highlightRect.minY),
                endPoint: CGPoint(x: highlightRect.midX, y: highlightRect.maxY)
            )
        )

        // 5. Olhos expressivos com piscada natural e direção do olhar
        let blinkCycle = t.truncatingRemainder(dividingBy: 4.5)
        let isBlinking = (state == .idle || state == .listening) && !isHappyPetting && blinkCycle > 4.34
        let eyeSpacing = baseWidth * 0.195
        let eyeY = bodyCenter.y - baseHeight * 0.045
        let gazeX = (state == .thinking ? sin(t * 4.2) * 3.8 : sin(t * 0.8) * 1.4) + tiltX * 4.5
        let gazeY = (state == .thinking ? -2.8 : 0.0) + tiltY * 3.0

        for side in [-1.0, 1.0] {
            let eyeCenter = CGPoint(x: bodyCenter.x + side * eyeSpacing + gazeX, y: eyeY + gazeY)

            if state == .error {
                var xPath = Path()
                let r = baseWidth * 0.05
                xPath.move(to: CGPoint(x: eyeCenter.x - r, y: eyeCenter.y - r))
                xPath.addLine(to: CGPoint(x: eyeCenter.x + r, y: eyeCenter.y + r))
                xPath.move(to: CGPoint(x: eyeCenter.x + r, y: eyeCenter.y - r))
                xPath.addLine(to: CGPoint(x: eyeCenter.x - r, y: eyeCenter.y + r))
                context.stroke(xPath, with: .color(.white), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            } else if isHappyPetting || state == .speaking {
                var happyEye = Path()
                let r = baseWidth * 0.066
                happyEye.addArc(
                    center: CGPoint(x: eyeCenter.x, y: eyeCenter.y + 2),
                    radius: r,
                    startAngle: .degrees(205),
                    endAngle: .degrees(335),
                    clockwise: false
                )
                context.stroke(happyEye, with: .color(.white), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
            } else if isBlinking {
                var blinkPath = Path()
                let w = baseWidth * 0.072
                blinkPath.move(to: CGPoint(x: eyeCenter.x - w, y: eyeCenter.y))
                blinkPath.addLine(to: CGPoint(x: eyeCenter.x + w, y: eyeCenter.y))
                context.stroke(blinkPath, with: .color(.white), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            } else {
                let eyeWidth = baseWidth * (state == .listening ? 0.11 : 0.095)
                let eyeHeight = baseHeight * (state == .listening ? 0.17 + energy * 0.05 : 0.145)
                let eyeRect = CGRect(
                    x: eyeCenter.x - eyeWidth / 2,
                    y: eyeCenter.y - eyeHeight / 2,
                    width: eyeWidth,
                    height: eyeHeight
                )
                context.fill(Path(ellipseIn: eyeRect), with: .color(.white))

                // Pequeno brilho nos olhos para dar vida
                let glintSize = eyeWidth * 0.30
                let glintRect = CGRect(
                    x: eyeRect.minX + eyeWidth * 0.22,
                    y: eyeRect.minY + eyeHeight * 0.18,
                    width: glintSize,
                    height: glintSize
                )
                context.fill(Path(ellipseIn: glintRect), with: .color(bodyColors[0].opacity(0.35)))
            }
        }

        // Bochechas coradas sutis durante carinho
        if isHappyPetting {
            for side in [-1.0, 1.0] {
                let cheekCenter = CGPoint(x: bodyCenter.x + side * baseWidth * 0.26, y: eyeY + baseHeight * 0.13)
                let cheekRect = CGRect(x: cheekCenter.x - 6, y: cheekCenter.y - 3.5, width: 12, height: 7)
                context.fill(Path(ellipseIn: cheekRect), with: .color(Color(red: 1.0, green: 0.45, blue: 0.65).opacity(0.45)))
            }
        }

        // 6. Expressão inferior minimalista
        let mouthCenter = CGPoint(x: bodyCenter.x + gazeX * 0.4, y: bodyCenter.y + baseHeight * 0.17 + gazeY * 0.4)

        switch state {
        case .speaking:
            let mouthW = baseWidth * (0.14 + energy * 0.11)
            let mouthH = max(3.5, baseHeight * (0.055 + energy * 0.15))
            let mouthRect = CGRect(x: mouthCenter.x - mouthW / 2, y: mouthCenter.y - mouthH / 2, width: mouthW, height: mouthH)
            context.fill(Path(roundedRect: mouthRect, cornerRadius: mouthH / 2), with: .color(.white.opacity(0.94)))

        case .thinking:
            for dotIndex in -1...1 {
                let pulse = 0.5 + 0.5 * sin(t * 7.0 - Double(dotIndex) * 0.85)
                let dotR = 2.2 + pulse * 1.5
                let dotCenter = CGPoint(x: mouthCenter.x + Double(dotIndex) * 8.5, y: mouthCenter.y)
                let dotRect = CGRect(x: dotCenter.x - dotR, y: dotCenter.y - dotR, width: dotR * 2, height: dotR * 2)
                context.fill(Path(ellipseIn: dotRect), with: .color(.white.opacity(0.5 + pulse * 0.5)))
            }

        case .listening:
            let barW = baseWidth * (0.13 + energy * 0.16)
            let barH = max(3.2, 3.6 + energy * 7.5)
            let barRect = CGRect(x: mouthCenter.x - barW / 2, y: mouthCenter.y - barH / 2, width: barW, height: barH)
            context.fill(Path(roundedRect: barRect, cornerRadius: barH / 2), with: .color(.white.opacity(0.92)))

        case .error:
            var sadPath = Path()
            sadPath.addArc(
                center: CGPoint(x: mouthCenter.x, y: mouthCenter.y + 7),
                radius: baseWidth * 0.08,
                startAngle: .degrees(215),
                endAngle: .degrees(325),
                clockwise: false
            )
            context.stroke(sadPath, with: .color(.white.opacity(0.88)), style: StrokeStyle(lineWidth: 2.3, lineCap: .round))

        case .idle:
            var smilePath = Path()
            smilePath.addArc(
                center: CGPoint(x: mouthCenter.x, y: mouthCenter.y - 3.5),
                radius: baseWidth * (isHappyPetting ? 0.105 : 0.082),
                startAngle: .degrees(24),
                endAngle: .degrees(156),
                clockwise: false
            )
            context.stroke(smilePath, with: .color(.white.opacity(0.88)), style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
        }
    }
}
