import SwiftUI
import UIKit

/// Luminous ambient backdrop behind Liquid Glass surfaces, automatically adapting to Light & Dark mode.
struct AmbientLiquidBackground: View {
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        ZStack {
            (colorScheme == .dark ? Color(hex: "#0A101C") : Color(hex: "#EBF1F9"))
                .ignoresSafeArea()

            GeometryReader { geo in
                ZStack {
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    colorScheme == .dark ? Color(hex: "#1D62B9").opacity(0.42) : Color(hex: "#8BC8FF").opacity(0.55),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 10,
                                endRadius: geo.size.width * 0.72
                            )
                        )
                        .frame(width: geo.size.width * 1.15, height: geo.size.width * 1.15)
                        .position(x: geo.size.width * 0.12, y: geo.size.height * 0.06)

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    colorScheme == .dark ? Color(hex: "#147D91").opacity(0.32) : Color(hex: "#A8F0E8").opacity(0.46),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 10,
                                endRadius: geo.size.width * 0.65
                            )
                        )
                        .frame(width: geo.size.width * 1.05, height: geo.size.width * 1.05)
                        .position(x: geo.size.width * 0.92, y: geo.size.height * 0.25)

                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [
                                    colorScheme == .dark ? Color(hex: "#3A4E9C").opacity(0.30) : Color(hex: "#CFC2FF").opacity(0.38),
                                    .clear
                                ],
                                center: .center,
                                startRadius: 10,
                                endRadius: geo.size.width * 0.70
                            )
                        )
                        .frame(width: geo.size.width * 1.1, height: geo.size.width * 1.1)
                        .position(x: geo.size.width * 0.35, y: geo.size.height * 0.85)
                }
                .blur(radius: 36)
            }
            .ignoresSafeArea()
        }
    }
}

/// Adaptive Apple Liquid Glass card modifier:
/// Uses native iOS 26 `.glassEffect(_:in:)` when built with Xcode 26+ on iOS 26+,
/// and renders a layered specular frosted-glass material on iOS 17–18.
struct LiquidGlassCardModifier: ViewModifier {
    var cornerRadius: CGFloat = 26
    var interactive: Bool = false
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(
                    interactive ? .regular.interactive() : .regular,
                    in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                )
        } else {
            fallbackGlass(content)
        }
        #else
        fallbackGlass(content)
        #endif
    }

    private func fallbackGlass(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return content
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(
                        colorScheme == .dark
                            ? Color.white.opacity(0.05)
                            : Color.white.opacity(0.42)
                    )
                    shape.fill(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.14 : 0.65),
                                Color.white.opacity(0.02),
                                Color.white.opacity(colorScheme == .dark ? 0.05 : 0.18)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                }
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.28 : 0.88),
                            Color.white.opacity(colorScheme == .dark ? 0.08 : 0.32)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            }
            .shadow(
                color: Color.black.opacity(colorScheme == .dark ? 0.32 : 0.07),
                radius: 18,
                x: 0,
                y: 8
            )
    }
}

/// Adaptive Apple Liquid Glass capsule pill for navigation controls & buttons.
struct LiquidGlassCapsuleModifier: ViewModifier {
    var tint: Color? = nil
    var interactive: Bool = true
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            let base: Glass = {
                var g: Glass = .regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            content.glassEffect(base, in: Capsule())
        } else {
            fallbackCapsule(content)
        }
        #else
        fallbackCapsule(content)
        #endif
    }

    private func fallbackCapsule(_ content: Content) -> some View {
        content
            .background {
                if let tint {
                    Capsule().fill(tint.gradient)
                } else {
                    ZStack {
                        Capsule().fill(.ultraThinMaterial)
                        Capsule().fill(colorScheme == .dark ? Color.white.opacity(0.07) : Color.white.opacity(0.48))
                    }
                }
            }
            .overlay {
                Capsule().strokeBorder(
                    Color.white.opacity(tint != nil ? 0.38 : (colorScheme == .dark ? 0.22 : 0.8)),
                    lineWidth: 1
                )
            }
            .shadow(
                color: (tint ?? .black).opacity(tint != nil ? 0.28 : (colorScheme == .dark ? 0.26 : 0.06)),
                radius: 10,
                x: 0,
                y: 4
            )
    }
}

extension View {
    func liquidGlassCard(cornerRadius: CGFloat = 26, interactive: Bool = false) -> some View {
        modifier(LiquidGlassCardModifier(cornerRadius: cornerRadius, interactive: interactive))
    }

    func liquidGlassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        modifier(LiquidGlassCapsuleModifier(tint: tint, interactive: interactive))
    }
}

/// Crisp Apple Squircle App Icon badge (fallback when no App Store icon matches).
struct AppSquircleBadge: View {
    let text: String
    let colorHex: String
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                .fill(Color(hex: colorHex).gradient)
                .overlay {
                    RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 0.8)
                }
            Text(text)
                .font(.system(size: size * 0.38, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: Color(hex: colorHex).opacity(0.24), radius: 6, x: 0, y: 3)
    }
}

/// Renders a matched App Store icon from memory/disk cache, falling back smoothly to AppSquircleBadge.
struct SubscriptionIconView: View {
    let iconURL: String?
    let fallbackText: String
    let fallbackColorHex: String
    var size: CGFloat = 44

    @State private var loadedImage: UIImage? = nil

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        ZStack {
            if let image = loadedImage ?? cachedSyncImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(shape)
                    .overlay {
                        shape.strokeBorder(Color.white.opacity(0.28), lineWidth: 0.8)
                    }
                    .shadow(color: Color.black.opacity(0.14), radius: 6, x: 0, y: 3)
            } else {
                AppSquircleBadge(text: fallbackText, colorHex: fallbackColorHex, size: size)
            }
        }
        .frame(width: size, height: size)
        .task(id: iconURL) {
            guard let url = iconURL, !url.isEmpty else {
                loadedImage = nil
                return
            }
            if let cached = AppIconImageCache.shared.cachedImage(for: url) {
                loadedImage = cached
                return
            }
            loadedImage = await AppIconImageCache.shared.loadImage(for: url)
        }
    }

    private var cachedSyncImage: UIImage? {
        guard let url = iconURL, !url.isEmpty else { return nil }
        return AppIconImageCache.shared.cachedImage(for: url)
    }
}
