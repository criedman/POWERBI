import SwiftUI

// Liquid Glass (iOS 26) mit Rückfall auf Material für ältere Systeme/SDKs.
// `#if compiler(>=6.2)`: das iOS-26-SDK bringt Swift 6.2 mit – ältere Werkzeuge kennen die Glass-APIs nicht.

extension View {
    /// Glasfläche hinter dem Inhalt.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(makeGlass(tint: tint, interactive: interactive), in: shape)
        } else {
            self.background(MaterialFallback(shape: shape, tint: tint))
        }
        #else
        self.background(MaterialFallback(shape: shape, tint: tint))
        #endif
    }

    /// Hervorgehobener Button im Glas-Stil.
    @ViewBuilder
    func prominentGlassButton() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
        #else
        self.buttonStyle(.borderedProminent)
        #endif
    }

    /// Normaler Button im Glas-Stil.
    @ViewBuilder
    func glassButton() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
        #else
        self.buttonStyle(.bordered)
        #endif
    }

    /// Tab-Bar beim Scrollen einklappen (nur iOS 26).
    @ViewBuilder
    func minimizingTabBar() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.tabBarMinimizeBehavior(.onScrollDown)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

#if compiler(>=6.2)
@available(iOS 26.0, *)
private func makeGlass(tint: Color?, interactive: Bool) -> Glass {
    var glass = Glass.regular
    if let tint { glass = glass.tint(tint) }
    if interactive { glass = glass.interactive() }
    return glass
}
#endif

/// Vor iOS 26: Material + leichte Tönung.
private struct MaterialFallback<S: Shape>: View {
    let shape: S
    let tint: Color?

    var body: some View {
        ZStack {
            shape.fill(.ultraThinMaterial)
            if let tint { shape.fill(tint.opacity(0.15)) }
        }
    }
}

/// Farbverlauf als Hintergrund, damit das Glas „etwas zum Brechen“ hat.
struct AppBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color.teal.opacity(0.35), Color.indigo.opacity(0.25), Color.orange.opacity(0.15)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
}

// MARK: Farben

extension ItemSize {
    var color: Color {
        switch self {
        case .bigRock: Color(red: 0.36, green: 0.40, blue: 0.55)
        case .pebble: Color.teal
        case .sand: Color(red: 0.89, green: 0.77, blue: 0.56)
        }
    }
}

extension Color {
    /// "#RRGGBB" → Color
    init?(hex: String?) {
        guard let hex, hex.hasPrefix("#"), hex.count == 7,
              let value = Int(hex.dropFirst(), radix: 16) else { return nil }
        self.init(
            red: Double((value >> 16) & 0xFF) / 255,
            green: Double((value >> 8) & 0xFF) / 255,
            blue: Double(value & 0xFF) / 255
        )
    }
}
