import SwiftUI

/// A small version of the steam tally bowl, for empty states. Square: width equals height.
struct SteamTallyGlyph: View {
    /// Steam height as a share of the available steam height, one value per stroke.
    private static let strokeShares: [CGFloat] = [0.4, 0.65, 0.5]

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let origin = CGPoint(x: (size.width - side) / 2, y: (size.height - side) / 2)

            let bowlWidth = side * 0.8
            let rimY = origin.y + side * 0.72
            let rimHeight = side * 0.07
            let bowlHeight = side * 0.24
            let strokeWidth = side * 0.1

            // Bowl: the lower half of an ellipse under the rim.
            let bowlRect = CGRect(
                x: origin.x + (side - bowlWidth) / 2,
                y: rimY - bowlHeight,
                width: bowlWidth,
                height: bowlHeight * 2
            )
            context.drawLayer { layer in
                layer.clip(to: Path(CGRect(x: origin.x, y: rimY, width: side, height: bowlHeight)))
                layer.fill(Path(ellipseIn: bowlRect), with: .color(.pasaBowl))
            }

            let rimWidth = bowlWidth * 1.14
            let rimRect = CGRect(x: origin.x + (side - rimWidth) / 2, y: rimY - rimHeight / 2, width: rimWidth, height: rimHeight)
            context.fill(Path(roundedRect: rimRect, cornerRadius: rimHeight / 2), with: .color(.pasaBowlRim))

            // Steam: three round-capped strokes, as in the week view.
            let baseY = rimY - side * 0.05
            let maxHeight = baseY - origin.y - strokeWidth / 2
            let span = bowlWidth * 0.76
            let left = origin.x + (side - span) / 2
            let style = StrokeStyle(lineWidth: strokeWidth, lineCap: .round)

            for (index, share) in Self.strokeShares.enumerated() {
                let x = left + span / 2 * CGFloat(index)
                var path = Path()
                path.move(to: CGPoint(x: x, y: baseY))
                path.addLine(to: CGPoint(x: x, y: baseY - maxHeight * share))
                context.stroke(path, with: .color(.pasaDaily), style: style)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

#Preview {
    SteamTallyGlyph()
        .frame(width: 88, height: 88)
        .padding()
}
