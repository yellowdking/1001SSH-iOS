import SwiftUI

/// Wavy rounded quadrilateral brand mark with `>_` matching Desktop & Android 1001SSH icons.
struct AgBrandIcon: View {
    var size: CGFloat = 28
    var strokeColor: Color = AgPalette.indigo
    var fillColor: Color = AgPalette.cardElevated
    var promptColor: Color = AgPalette.textPrimary
    var underscoreColor: Color = AgPalette.indigo

    var body: some View {
        Canvas { ctx, canvasSize in
            let w = canvasSize.width
            let h = canvasSize.height
            let sx = w / 100.0
            let sy = h / 100.0
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: x * sx, y: y * sy)
            }

            var outer = Path()
            outer.move(to: pt(27, 15))
            outer.addCurve(to: pt(74, 15), control1: pt(42, 11), control2: pt(58, 19))
            outer.addCurve(to: pt(87, 31), control1: pt(84, 13), control2: pt(89, 20))
            outer.addCurve(to: pt(86, 73), control1: pt(84, 46), control2: pt(90, 59))
            outer.addCurve(to: pt(66, 86), control1: pt(84, 83), control2: pt(77, 88))
            outer.addCurve(to: pt(25, 85), control1: pt(52, 83), control2: pt(39, 89))
            outer.addCurve(to: pt(13, 65), control1: pt(15, 83), control2: pt(11, 76))
            outer.addCurve(to: pt(14, 26), control1: pt(16, 51), control2: pt(10, 38))
            outer.addCurve(to: pt(27, 15), control1: pt(16, 18), control2: pt(20, 16))
            outer.closeSubpath()

            ctx.fill(outer, with: .color(fillColor.opacity(0.9)))
            let strokeWidth = max(1.5, 8.5 * min(sx, sy))
            ctx.stroke(
                outer,
                with: .color(strokeColor),
                style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
            )

            var chevron = Path()
            chevron.move(to: pt(31, 39))
            chevron.addQuadCurve(to: pt(48, 51), control: pt(41, 45))
            chevron.addQuadCurve(to: pt(31, 64), control: pt(40, 57))
            ctx.stroke(
                chevron,
                with: .color(promptColor),
                style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
            )

            var underscore = Path()
            underscore.move(to: pt(54, 64))
            underscore.addQuadCurve(to: pt(70, 64.5), control: pt(62, 62.5))
            ctx.stroke(
                underscore,
                with: .color(underscoreColor),
                style: StrokeStyle(lineWidth: strokeWidth, lineCap: .round, lineJoin: .round)
            )
        }
        .frame(width: size, height: size)
        .accessibilityLabel("1001SSH")
    }
}
