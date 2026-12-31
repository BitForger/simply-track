import SwiftUI
import WidgetKit

/// A flat tumbler with a pill rim, filled from the bottom. Drawn in a 74 × 100 box.
struct WaterGlass: View {
    let fraction: Double
    var color: Color = .pasaWater
    var emptyOpacity = 0.15

    var body: some View {
        ZStack {
            GlassBody()
                .fill(color.opacity(emptyOpacity))
            GlassLevel(fraction: fraction)
                .fill(color)
                .clipShape(GlassBody())
                .widgetAccentable()
            GlassRim()
                .fill(color)
                .widgetAccentable()
        }
        .aspectRatio(0.74, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

private nonisolated func point(_ x: Double, _ y: Double, in rect: CGRect) -> CGPoint {
    CGPoint(x: rect.minX + x / 74 * rect.width, y: rect.minY + y / 100 * rect.height)
}

private struct GlassBody: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: point(9, 8, in: rect))
        path.addLine(to: point(65, 8, in: rect))
        path.addLine(to: point(58, 88, in: rect))
        path.addQuadCurve(to: point(50, 95, in: rect), control: point(57, 95, in: rect))
        path.addLine(to: point(24, 95, in: rect))
        path.addQuadCurve(to: point(16, 88, in: rect), control: point(17, 95, in: rect))
        path.closeSubpath()
        return path
    }
}

private struct GlassLevel: Shape {
    var fraction: Double

    nonisolated var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    nonisolated func path(in rect: CGRect) -> Path {
        guard fraction > 0 else { return Path() }
        let top = point(0, 10 + 84 * (1 - min(fraction, 1)), in: rect).y
        return Path(CGRect(x: rect.minX, y: top, width: rect.width, height: rect.maxY - top))
    }
}

private struct GlassRim: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let origin = point(3, 4, in: rect)
        let height = 7.0 / 100 * rect.height
        let frame = CGRect(x: origin.x, y: origin.y, width: 68.0 / 74 * rect.width, height: height)
        return Path(roundedRect: frame, cornerRadius: height / 2)
    }
}
