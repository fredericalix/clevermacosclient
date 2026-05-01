import SwiftUI

// Animated liquid background ported from the iOS app: three sine-wave layers
// of Clever Cloud brand gradients, blurred on top of the deep navy
// `cleverNeutralBlack`. Each layer scrolls on a different cadence so the
// composite never repeats. A subtle linear gradient overlay adds vertical
// depth.
struct LiquidBackgroundView: View {

    @State private var offset1: CGFloat = 0
    @State private var offset2: CGFloat = 0
    @State private var offset3: CGFloat = 0

    private let palette1: [Color] = [.cleverPrimary, .cleverPurple]
    private let palette2: [Color] = [.cleverOrange, .cleverRed1]
    private let palette3: [Color] = [.cleverProductPurple, .cleverBlurPurple]

    var body: some View {
        ZStack {
            Color.cleverNeutralBlack
                .ignoresSafeArea()

            GeometryReader { geometry in
                let w = geometry.size.width
                let h = geometry.size.height

                wave(palette: palette1, offset: offset1, amplitude: h * 0.10, frequency: 1.5, opacity: 0.8)
                    .frame(width: w * 1.5, height: h * 1.2)
                    .offset(x: -w * 0.25, y: offset1 * 0.3)

                wave(palette: palette2, offset: offset2, amplitude: h * 0.08, frequency: 2.0, opacity: 0.6)
                    .frame(width: w * 1.3, height: h * 1.1)
                    .offset(x: -w * 0.15, y: offset2 * 0.4)

                wave(palette: palette3, offset: offset3, amplitude: h * 0.06, frequency: 2.5, opacity: 0.4)
                    .frame(width: w * 1.2, height: h)
                    .offset(x: -w * 0.10, y: offset3 * 0.2)
            }

            LinearGradient(
                colors: [
                    .cleverNeutralBlack.opacity(0.3),
                    .clear,
                    .cleverNeutralBlack.opacity(0.2),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()
        }
        .onAppear { startAnimating() }
    }

    private func wave(palette: [Color], offset: CGFloat, amplitude: CGFloat, frequency: Double, opacity: Double) -> some View {
        LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
            .clipShape(LiquidShape(offset: offset, amplitude: amplitude, frequency: frequency))
            .opacity(opacity)
            .blur(radius: 20)
    }

    private func startAnimating() {
        withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) {
            offset1 = 100
        }
        withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true).delay(1)) {
            offset2 = 80
        }
        withAnimation(.easeInOut(duration: 10).repeatForever(autoreverses: true).delay(2)) {
            offset3 = 60
        }
    }
}

// Wave-clipped fill: sin(relativeX * frequency * 2π + offset · 0.02) drives
// the top edge so adjacent layers desynchronise as their offsets evolve.
struct LiquidShape: Shape {
    var offset: CGFloat
    var amplitude: CGFloat
    var frequency: Double

    var animatableData: CGFloat {
        get { offset }
        set { offset = newValue }
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        path.move(to: CGPoint(x: 0, y: h))
        for x in stride(from: 0, through: w, by: 1) {
            let t = x / w
            let y = amplitude * sin(t * frequency * 2 * .pi + offset * 0.02) + h * 0.5
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: w, y: h))
        path.addLine(to: CGPoint(x: 0, y: h))
        path.closeSubpath()
        return path
    }
}

#Preview {
    LiquidBackgroundView()
        .frame(width: 600, height: 480)
}
