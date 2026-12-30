import SwiftUI

/// Layered midnight-sapphire terminal badge matching Desktop & Android 1001SSH icons.
struct AgBrandIcon: View {
    var size: CGFloat = 28

    var body: some View {
        Canvas { ctx, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let sx = w / 100.0
            let sy = h / 100.0
            let u = min(sx, sy)
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }

            let outerRect = CGRect(x: 3 * sx, y: 3 * sy, width: 94 * sx, height: 94 * sy)
            let outerPath = Path(roundedRect: outerRect, cornerRadius: 23 * u)
            ctx.fill(
                outerPath,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0x1D / 255.0, green: 0x4E / 255.0, blue: 0xD8 / 255.0),
                        Color(red: 0x17 / 255.0, green: 0x25 / 255.0, blue: 0x54 / 255.0),
                        Color(red: 0x0A / 255.0, green: 0x10 / 255.0, blue: 0x22 / 255.0)
                    ]),
                    startPoint: pt(10, 0),
                    endPoint: pt(92, 100)
                )
            )

            let sheenRect = CGRect(x: 8 * sx, y: 8 * sy, width: 84 * sx, height: 84 * sy)
            let sheenPath = Path(roundedRect: sheenRect, cornerRadius: 19 * u)
            ctx.fill(
                sheenPath,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0x93 / 255.0, green: 0xC5 / 255.0, blue: 0xFD / 255.0).opacity(0.24),
                        Color.clear
                    ]),
                    startPoint: pt(20, 4),
                    endPoint: pt(72, 56)
                )
            )

            ctx.stroke(
                outerPath,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0x93 / 255.0, green: 0xC5 / 255.0, blue: 0xFD / 255.0).opacity(0.55),
                        Color(red: 0x3B / 255.0, green: 0x82 / 255.0, blue: 0xF6 / 255.0).opacity(0.22)
                    ]),
                    startPoint: .zero,
                    endPoint: pt(100, 100)
                ),
                style: StrokeStyle(lineWidth: max(1.0, 2.2 * u))
            )

            let innerRect = CGRect(x: 15 * sx, y: 17 * sy, width: 70 * sx, height: 66 * sy)
            let innerPath = Path(roundedRect: innerRect, cornerRadius: 14 * u)
            ctx.fill(
                innerPath,
                with: .color(Color(red: 0x07 / 255.0, green: 0x0D / 255.0, blue: 0x1D / 255.0).opacity(0.55))
            )
            ctx.stroke(
                innerPath,
                with: .color(Color(red: 0x60 / 255.0, green: 0xA5 / 255.0, blue: 0xFA / 255.0).opacity(0.35)),
                style: StrokeStyle(lineWidth: max(0.8, 1.6 * u))
            )

            let strokeWidth = max(1.5, 7.4 * u)
            var chevron = Path()
            chevron.move(to: pt(29, 38))
            chevron.addLine(to: pt(46, 50))
            chevron.addLine(to: pt(29, 62))
            ctx.stroke(
                chevron,
                with: .color(Color(red: 0xF8 / 255.0, green: 0xFA / 255.0, blue: 0xFC / 255.0)),
                style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
            )

            var underscore = Path()
            underscore.move(to: pt(52, 62))
            underscore.addLine(to: pt(71, 62))
            ctx.stroke(
                underscore,
                with: .color(Color(red: 0x38 / 255.0, green: 0xBD / 255.0, blue: 0xF8 / 255.0)),
                style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityLabel("1001SSH")
    }
}
