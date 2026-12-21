import SwiftUI

/// The app icon's mark: three tally strokes of steam, struck through, over a half-circle bowl.
///
/// The numbers are the icon artwork's own, in its 1024 × 1024 box
/// (`IconAssets/TallyBowl/foreground-light.svg` and `strike-light.svg`). Size it with a height; the
/// width follows.
struct PasaMark: View {
    private static let strokes: [(x: CGFloat, top: CGFloat)] = [(422, 290), (512, 255), (602, 290)]
    private static let strokeBase: CGFloat = 530
    private static let lineWidth: CGFloat = 34
    private static let strikeStart = CGPoint(x: 382, y: 415)
    private static let strikeEnd = CGPoint(x: 642, y: 320)
    private static let rim = CGRect(x: 252, y: 572, width: 520, height: 40)

    /// What the artwork covers: the rim's width, from the middle stroke's cap to the foot of the bowl.
    private static let bounds = CGRect(x: 252, y: 238, width: 520, height: 578)

    private static var bowl: Path {
        var path = Path()
        path.move(to: CGPoint(x: 292, y: 596))
        path.addLine(to: CGPoint(x: 732, y: 596))
        path.addCurve(
            to: CGPoint(x: 512, y: 816),
            control1: CGPoint(x: 732, y: 717.502625),
            control2: CGPoint(x: 633.502625, y: 816)
        )
        path.addCurve(
            to: CGPoint(x: 292, y: 596),
            control1: CGPoint(x: 390.497345, y: 816),
            control2: CGPoint(x: 292, y: 717.502625)
        )
        path.closeSubpath()
        return path
    }

    var body: some View {
        Canvas { context, size in
            let bounds = Self.bounds
            let scale = min(size.width / bounds.width, size.height / bounds.height)
            context.translateBy(
                x: (size.width - bounds.width * scale) / 2,
                y: (size.height - bounds.height * scale) / 2
            )
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -bounds.minX, y: -bounds.minY)

            let style = StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round)
            for stroke in Self.strokes {
                var path = Path()
                path.move(to: CGPoint(x: stroke.x, y: Self.strokeBase))
                path.addLine(to: CGPoint(x: stroke.x, y: stroke.top))
                context.stroke(path, with: .color(.pasaBowl), style: style)
            }

            var strike = Path()
            strike.move(to: Self.strikeStart)
            strike.addLine(to: Self.strikeEnd)
            context.stroke(strike, with: .color(.pasaStrike), style: style)

            context.fill(Self.bowl, with: .color(.pasaBowl))
            context.fill(
                Path(roundedRect: Self.rim, cornerRadius: Self.rim.height / 2),
                with: .color(.pasaBowlRim)
            )
        }
        .aspectRatio(Self.bounds.width / Self.bounds.height, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

#Preview {
    PasaMark()
        .frame(height: 176)
        .padding()
}
