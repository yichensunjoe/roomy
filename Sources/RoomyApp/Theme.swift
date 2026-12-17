import SwiftUI
import AppKit

public enum RoomyTheme {
    // Graphite palette — color appears only where it carries meaning
    public static let bg       = Color(red: 0x11/255.0, green: 0x11/255.0, blue: 0x13/255.0)
    public static let surface  = Color(red: 0x18/255.0, green: 0x18/255.0, blue: 0x1B/255.0)
    public static let surface2 = Color(red: 0x22/255.0, green: 0x22/255.0, blue: 0x26/255.0)
    public static let hover    = Color(red: 0x2A/255.0, green: 0x2A/255.0, blue: 0x2F/255.0)
    public static let line     = Color(red: 0x27/255.0, green: 0x27/255.0, blue: 0x2B/255.0)
    public static let text     = Color(red: 0xF4/255.0, green: 0xF4/255.0, blue: 0xF5/255.0)
    public static let muted    = Color(red: 0xA1/255.0, green: 0xA1/255.0, blue: 0xAA/255.0)
    public static let faint    = Color(red: 0x6E/255.0, green: 0x6E/255.0, blue: 0x76/255.0)
    public static let ink      = Color(red: 0x11/255.0, green: 0x11/255.0, blue: 0x13/255.0)

    public static let accent   = Color(red: 0x6E/255.0, green: 0xDC/255.0, blue: 0x9C/255.0)
    public static let accent2  = Color(red: 0xC4/255.0, green: 0xC4/255.0, blue: 0xCC/255.0)
    public static let warn     = Color(red: 0xF2/255.0, green: 0xC1/255.0, blue: 0x4E/255.0)
    public static let danger   = Color(red: 0xF8/255.0, green: 0x71/255.0, blue: 0x71/255.0)

    public static let accentSoft = accent.opacity(0.13)
    public static let warnSoft   = warn.opacity(0.13)
    public static let dangerSoft = danger.opacity(0.13)
    public static let mutedSoft  = muted.opacity(0.13)
}

/// Roomy's signature vector mark: a rounded light square containing a 270° usage ring ("plenty of room").
public struct LogoMarkView: View {
    public var size: CGFloat = 24

    public init(size: CGFloat = 24) {
        self.size = size
    }

    public var body: some View {
        let scale = size / 64.0
        ZStack {
            RoundedRectangle(cornerRadius: 18 * scale, style: .continuous)
                .fill(RoomyTheme.text)
            Circle()
                .stroke(RoomyTheme.ink.opacity(0.16), lineWidth: 6.5 * scale)
                .frame(width: 36 * scale, height: 36 * scale)
            Circle()
                .trim(from: 0.0, to: 0.75)
                .stroke(
                    RoomyTheme.ink,
                    style: StrokeStyle(lineWidth: 6.5 * scale, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: 36 * scale, height: 36 * scale)
        }
        .frame(width: size, height: size)
    }
}

public struct RoomyCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 0
    var fill: Color = RoomyTheme.surface

    public func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(fill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(RoomyTheme.line, lineWidth: 1)
            )
    }
}

extension View {
    public func roomyCard(cornerRadius: CGFloat = 18, padding: CGFloat = 0, fill: Color = RoomyTheme.surface) -> some View {
        modifier(RoomyCardModifier(cornerRadius: cornerRadius, padding: padding, fill: fill))
    }
}

public struct RoomyPrimaryButtonStyle: ButtonStyle {
    var horizontalPadding: CGFloat = 24
    var verticalPadding: CGFloat = 12

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14.5, weight: .semibold))
            .foregroundStyle(RoomyTheme.ink)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(RoomyTheme.text.opacity(configuration.isPressed ? 0.86 : 1.0))
            )
            .scaleEffect(configuration.isPressed ? 0.975 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct RoomySecondaryButtonStyle: ButtonStyle {
    var horizontalPadding: CGFloat = 16
    var verticalPadding: CGFloat = 10
    var fontSize: CGFloat = 13.5

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: fontSize, weight: .semibold))
            .foregroundStyle(RoomyTheme.text)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(configuration.isPressed ? RoomyTheme.hover : RoomyTheme.surface2)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(RoomyTheme.line, lineWidth: 1)
            )
    }
}

public enum CheckSelectionState: Equatable {
    case unchecked
    case checked
    case mixed
}

public struct RoomyCheckbox: View {
    public let state: CheckSelectionState
    public let label: String
    public let onToggle: () -> Void

    public var body: some View {
        Button(action: onToggle) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(state == .unchecked ? Color.clear : RoomyTheme.text)
                    .frame(width: 22, height: 22)
                if state == .unchecked {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(Color(red: 0x45/255.0, green: 0x45/255.0, blue: 0x4D/255.0), lineWidth: 1.5)
                        .frame(width: 22, height: 22)
                } else {
                    Image(systemName: state == .checked ? "checkmark" : "minus")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(RoomyTheme.ink)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

public struct UsageBarView: View {
    public var fraction: Double
    public var fill: Color
    public var height: CGFloat = 10

    public var body: some View {
        GeometryReader { geo in
            let clamped = min(1.0, max(0.0, fraction))
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(RoomyTheme.surface2)
                Capsule()
                    .fill(fill)
                    .frame(width: max(clamped > 0 ? height : 0, geo.size.width * clamped))
                    .animation(.spring(response: 0.45, dampingFraction: 0.85), value: clamped)
            }
        }
        .frame(height: height)
    }
}

public struct RoomySpinnerView: View {
    var size: CGFloat = 96
    var lineWidth: CGFloat = 6.5

    public var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSinceReferenceDate
            let degrees = (t.truncatingRemainder(dividingBy: 0.95) / 0.95) * 360.0
            ZStack {
                Circle()
                    .stroke(RoomyTheme.surface2, lineWidth: lineWidth)
                Circle()
                    .trim(from: 0, to: 0.28)
                    .stroke(
                        RoomyTheme.accent,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                    )
                    .rotationEffect(.degrees(degrees))
            }
            .frame(width: size, height: size)
        }
    }
}

@MainActor
public enum IconExporter {
    public static func export(to destinationPath: String) throws {
        let fm = FileManager.default
        let destURL = URL(fileURLWithPath: destinationPath)
        try fm.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        if destinationPath.lowercased().hasSuffix(".icns") {
            let chunks: [(tag: String, px: Int)] = [
                ("icp4", 16),
                ("ic11", 32),
                ("icp5", 32),
                ("ic12", 64),
                ("ic07", 128),
                ("ic13", 256),
                ("ic08", 256),
                ("ic14", 512),
                ("ic09", 512),
                ("ic10", 1024)
            ]
            var body = Data()
            var pngCache: [Int: Data] = [:]
            for item in chunks {
                let png: Data
                if let cached = pngCache[item.px] {
                    png = cached
                } else {
                    let rendered = try renderPNGData(px: item.px)
                    pngCache[item.px] = rendered
                    png = rendered
                }
                body.append(contentsOf: item.tag.utf8)
                var chunkLen = UInt32(8 + png.count).bigEndian
                withUnsafeBytes(of: &chunkLen) { body.append(contentsOf: $0) }
                body.append(png)
            }

            var icns = Data()
            icns.append(contentsOf: "icns".utf8)
            var totalLen = UInt32(8 + body.count).bigEndian
            withUnsafeBytes(of: &totalLen) { icns.append(contentsOf: $0) }
            icns.append(body)
            try icns.write(to: destURL, options: .atomic)
        } else {
            let png = try renderPNGData(px: 512)
            try png.write(to: destURL, options: .atomic)
        }
    }

    private static func renderPNGData(px: Int) throws -> Data {
        let size = CGFloat(px)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: px,
            height: px,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw NSError(domain: "Roomy.IconExporter", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Could not allocate CGContext"
            ])
        }

        ctx.setAllowsAntialiasing(true)
        ctx.setShouldAntialias(true)

        let pad = size * 0.09
        let boxSize = size - pad * 2
        let scale = boxSize / 64.0
        let boxRect = CGRect(x: pad, y: pad, width: boxSize, height: boxSize)
        let corner = 18.0 * scale

        let bgPath = CGPath(roundedRect: boxRect, cornerWidth: corner, cornerHeight: corner, transform: nil)
        ctx.setFillColor(CGColor(srgbRed: 0xF4/255.0, green: 0xF4/255.0, blue: 0xF5/255.0, alpha: 1.0))
        ctx.addPath(bgPath)
        ctx.fillPath()

        let center = CGPoint(x: size * 0.5, y: size * 0.5)
        let radius = 18.0 * scale
        let strokeW = 6.5 * scale

        ctx.setStrokeColor(CGColor(srgbRed: 0x11/255.0, green: 0x11/255.0, blue: 0x13/255.0, alpha: 0.16))
        ctx.setLineWidth(strokeW)
        ctx.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
        ctx.strokePath()

        ctx.setStrokeColor(CGColor(srgbRed: 0x11/255.0, green: 0x11/255.0, blue: 0x13/255.0, alpha: 1.0))
        ctx.setLineWidth(strokeW)
        ctx.setLineCap(.round)
        ctx.addArc(center: center, radius: radius, startAngle: .pi * 0.5, endAngle: .pi, clockwise: true)
        ctx.strokePath()

        guard let cgImage = ctx.makeImage() else {
            throw NSError(domain: "Roomy.IconExporter", code: 3, userInfo: [
                NSLocalizedDescriptionKey: "Failed to create CGImage"
            ])
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = NSSize(width: px, height: px)
        guard let png = rep.representation(using: .png, properties: [:]) else {
            throw NSError(domain: "Roomy.IconExporter", code: 4, userInfo: [
                NSLocalizedDescriptionKey: "Failed to encode PNG"
            ])
        }
        return png
    }
}
