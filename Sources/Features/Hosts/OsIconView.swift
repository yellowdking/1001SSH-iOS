import SwiftUI

struct OsIconView: View {
    let osId: String
    var size: CGFloat = 16
    var color: Color = AgPalette.textSecondary

    static func displayName(for osId: String) -> String {
        switch osId.lowercased() {
        case "ubuntu": return "Ubuntu"
        case "debian": return "Debian"
        case "centos": return "CentOS"
        case "rocky": return "Rocky Linux"
        case "alma": return "AlmaLinux"
        case "alpine": return "Alpine"
        case "fedora": return "Fedora"
        case "arch": return "Arch Linux"
        case "openwrt": return "OpenWrt"
        case "opensuse": return "openSUSE"
        case "kali": return "Kali Linux"
        case "raspbian": return "Raspberry Pi OS"
        case "synology": return "Synology"
        case "macos": return "macOS"
        case "freebsd": return "FreeBSD"
        case "openbsd": return "OpenBSD"
        case "windows": return "Windows"
        case "linux": return "Linux"
        default: return ""
        }
    }

    var body: some View {
        let id = osId.lowercased()
        let label = Self.displayName(for: id)
        Canvas { ctx, sz in
            let u = min(sz.width, sz.height) / 16.0
            let stroke = StrokeStyle(lineWidth: 1.4 * u, lineCap: .round, lineJoin: .round)
            switch id {
            case "ubuntu":
                ctx.stroke(Path(ellipseIn: CGRect(x: 3.6 * u, y: 3.6 * u, width: 8.8 * u, height: 8.8 * u)), with: .color(color), style: stroke)
                for pt in [CGPoint(x: 8 * u, y: 2.5 * u), CGPoint(x: 3.3 * u, y: 10.7 * u), CGPoint(x: 12.7 * u, y: 10.7 * u)] {
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - 1.2 * u, y: pt.y - 1.2 * u, width: 2.4 * u, height: 2.4 * u)), with: .color(color))
                }
            case "debian":
                ctx.stroke(Path(ellipseIn: CGRect(x: 2.6 * u, y: 2.6 * u, width: 10.8 * u, height: 10.8 * u)), with: .color(color), style: stroke)
                ctx.stroke(Path(ellipseIn: CGRect(x: 6.1 * u, y: 5.2 * u, width: 4.8 * u, height: 4.8 * u)), with: .color(color), style: stroke)
            case "centos", "rocky", "alma":
                var p = Path()
                p.move(to: CGPoint(x: 8 * u, y: 2 * u))
                p.addLine(to: CGPoint(x: 13.5 * u, y: 5.2 * u))
                p.addLine(to: CGPoint(x: 13.5 * u, y: 10.8 * u))
                p.addLine(to: CGPoint(x: 8 * u, y: 14 * u))
                p.addLine(to: CGPoint(x: 2.5 * u, y: 10.8 * u))
                p.addLine(to: CGPoint(x: 2.5 * u, y: 5.2 * u))
                p.closeSubpath()
                ctx.stroke(p, with: .color(color), style: stroke)
                var line = Path()
                line.move(to: CGPoint(x: 8 * u, y: 2 * u))
                line.addLine(to: CGPoint(x: 8 * u, y: 14 * u))
                ctx.stroke(line, with: .color(color.opacity(0.45)), style: stroke)
            case "alpine":
                var p = Path()
                p.move(to: CGPoint(x: 2 * u, y: 12 * u))
                p.addLine(to: CGPoint(x: 6.8 * u, y: 4.5 * u))
                p.addLine(to: CGPoint(x: 10.5 * u, y: 10.5 * u))
                p.addLine(to: CGPoint(x: 12 * u, y: 8.2 * u))
                p.addLine(to: CGPoint(x: 14 * u, y: 12 * u))
                p.closeSubpath()
                ctx.stroke(p, with: .color(color), style: stroke)
            case "fedora":
                ctx.stroke(Path(roundedRect: CGRect(x: 2.5 * u, y: 2.5 * u, width: 11 * u, height: 11 * u), cornerRadius: 3.2 * u), with: .color(color), style: stroke)
                var f = Path()
                f.move(to: CGPoint(x: 8.5 * u, y: 11.5 * u))
                f.addLine(to: CGPoint(x: 8.5 * u, y: 5.5 * u))
                f.move(to: CGPoint(x: 6.5 * u, y: 8.3 * u))
                f.addLine(to: CGPoint(x: 10.8 * u, y: 8.3 * u))
                ctx.stroke(f, with: .color(color), style: stroke)
            case "arch":
                var p = Path()
                p.move(to: CGPoint(x: 8 * u, y: 2.2 * u))
                p.addLine(to: CGPoint(x: 13.2 * u, y: 13.5 * u))
                p.addLine(to: CGPoint(x: 8 * u, y: 11.4 * u))
                p.addLine(to: CGPoint(x: 2.8 * u, y: 13.5 * u))
                p.closeSubpath()
                ctx.stroke(p, with: .color(color), style: stroke)
            case "openwrt":
                var a1 = Path()
                a1.addArc(center: CGPoint(x: 8 * u, y: 11.8 * u), radius: 6.8 * u, startAngle: .degrees(-140), endAngle: .degrees(-40), clockwise: false)
                ctx.stroke(a1, with: .color(color), style: stroke)
                var a2 = Path()
                a2.addArc(center: CGPoint(x: 8 * u, y: 11.8 * u), radius: 4 * u, startAngle: .degrees(-140), endAngle: .degrees(-40), clockwise: false)
                ctx.stroke(a2, with: .color(color), style: stroke)
                ctx.fill(Path(ellipseIn: CGRect(x: 6.7 * u, y: 10.5 * u, width: 2.6 * u, height: 2.6 * u)), with: .color(color))
            case "synology":
                ctx.stroke(Path(roundedRect: CGRect(x: 2.5 * u, y: 3 * u, width: 11 * u, height: 10 * u), cornerRadius: 2 * u), with: .color(color), style: stroke)
                var d = Path()
                d.move(to: CGPoint(x: 6 * u, y: 3 * u))
                d.addLine(to: CGPoint(x: 6 * u, y: 13 * u))
                d.move(to: CGPoint(x: 8.8 * u, y: 6.5 * u))
                d.addLine(to: CGPoint(x: 11.2 * u, y: 6.5 * u))
                d.move(to: CGPoint(x: 8.8 * u, y: 9.5 * u))
                d.addLine(to: CGPoint(x: 11.2 * u, y: 9.5 * u))
                ctx.stroke(d, with: .color(color), style: stroke)
            case "macos":
                ctx.stroke(Path(ellipseIn: CGRect(x: 3.7 * u, y: 4.9 * u, width: 8.6 * u, height: 8.6 * u)), with: .color(color), style: stroke)
                var stem = Path()
                stem.move(to: CGPoint(x: 8 * u, y: 4.5 * u))
                stem.addLine(to: CGPoint(x: 10 * u, y: 2.2 * u))
                ctx.stroke(stem, with: .color(color), style: stroke)
            case "freebsd", "openbsd":
                ctx.stroke(Path(ellipseIn: CGRect(x: 3.7 * u, y: 4.5 * u, width: 8.6 * u, height: 8.6 * u)), with: .color(color), style: stroke)
                var horns = Path()
                horns.move(to: CGPoint(x: 4.5 * u, y: 5.8 * u))
                horns.addLine(to: CGPoint(x: 3 * u, y: 2.8 * u))
                horns.move(to: CGPoint(x: 11.5 * u, y: 5.8 * u))
                horns.addLine(to: CGPoint(x: 13 * u, y: 2.8 * u))
                ctx.stroke(horns, with: .color(color), style: stroke)
            case "windows":
                for rect in [
                    CGRect(x: 2.5 * u, y: 2.8 * u, width: 4.6 * u, height: 4.6 * u),
                    CGRect(x: 8.9 * u, y: 2.8 * u, width: 4.6 * u, height: 4.6 * u),
                    CGRect(x: 2.5 * u, y: 8.8 * u, width: 4.6 * u, height: 4.6 * u),
                    CGRect(x: 8.9 * u, y: 8.8 * u, width: 4.6 * u, height: 4.6 * u),
                ] {
                    ctx.stroke(Path(roundedRect: rect, cornerRadius: 0.6 * u), with: .color(color), style: stroke)
                }
            case "opensuse", "kali", "raspbian", "linux":
                ctx.stroke(Path(ellipseIn: CGRect(x: 4.2 * u, y: 2.4 * u, width: 7.6 * u, height: 10.8 * u)), with: .color(color), style: stroke)
                ctx.fill(Path(ellipseIn: CGRect(x: 5.9 * u, y: 5.2 * u, width: 1.6 * u, height: 1.6 * u)), with: .color(color))
                ctx.fill(Path(ellipseIn: CGRect(x: 8.5 * u, y: 5.2 * u, width: 1.6 * u, height: 1.6 * u)), with: .color(color))
                var beak = Path()
                beak.move(to: CGPoint(x: 6.8 * u, y: 8.2 * u))
                beak.addLine(to: CGPoint(x: 9.2 * u, y: 8.2 * u))
                ctx.stroke(beak, with: .color(color), style: stroke)
            default:
                ctx.stroke(Path(roundedRect: CGRect(x: 2.5 * u, y: 2.6 * u, width: 11 * u, height: 4.6 * u), cornerRadius: 1.4 * u), with: .color(color), style: stroke)
                ctx.stroke(Path(roundedRect: CGRect(x: 2.5 * u, y: 8.8 * u, width: 11 * u, height: 4.6 * u), cornerRadius: 1.4 * u), with: .color(color), style: stroke)
                ctx.fill(Path(ellipseIn: CGRect(x: 4.2 * u, y: 4.1 * u, width: 1.6 * u, height: 1.6 * u)), with: .color(color))
                ctx.fill(Path(ellipseIn: CGRect(x: 4.2 * u, y: 10.3 * u, width: 1.6 * u, height: 1.6 * u)), with: .color(color))
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(label)
        .accessibilityHidden(label.isEmpty)
    }
}
