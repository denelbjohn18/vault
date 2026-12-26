import SwiftUI

extension Color {
    static let setupCanvas = Color(red: 240/255, green: 239/255, blue: 242/255)
    static let appCanvas = Color(red: 241/255, green: 243/255, blue: 244/255)
    static let ink = Color(white: 22/255)
    static let secondaryInk = Color(red: 101/255, green: 102/255, blue: 108/255)
    static let switchOn = Color(red: 129/255, green: 151/255, blue: 223/255)
}

extension Font {
    static func dm(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        let face = switch weight {
        case .heavy, .black: "ExtraBold"
        case .bold: "Bold"
        case .semibold: "SemiBold"
        case .medium: "Medium"
        default: "Regular"
        }
        return .custom("DMSans9pt-" + face, size: size, relativeTo: size >= 26 ? .title : .body)
    }

    static func prompt(_ bold: Bool = false) -> Font {
        .custom(bold ? "ManropeExtraLight-ExtraBold" : "ManropeExtraLight-Medium",
                size: 26, relativeTo: .title2)
    }
}

struct VaultActionStyle: ButtonStyle {
    var narrow = false
    var light = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.dm(17, .medium))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
            .frame(maxWidth: narrow ? 262 : 305, minHeight: narrow ? 58 : 56)
            .foregroundStyle(light ? Color.ink : .white)
            .background(light ? .white : Color.ink, in: Capsule())
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.85 : 1) : 0.35)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.972 : 1)
    }
}

struct VaultTextActionStyle: ButtonStyle {
    var size: CGFloat = 14
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.dm(size, .medium))
            .multilineTextAlignment(.center)
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.35)
    }
}

struct RoundButton: View {
    let name: String
    let icon: String
    var plain = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image("icon-" + icon).resizable().frame(width: 22, height: 22)
                .frame(width: 44, height: 44)
                .background(plain ? .clear : Color.white, in: Circle())
                .contentShape(Circle())
                .shadow(color: .black.opacity(plain ? 0 : 0.05), radius: 9, y: 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

/// Keep navigation and the one-tap lock within reach as the library scrolls.
struct VaultToolbar<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 8, content: content)
            .frame(minHeight: 44)
            .padding(.horizontal, 16)
            .padding(.top, 10).padding(.bottom, 6)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .font(.dm(15, .medium))
            .foregroundStyle(Color.ink)
            .buttonStyle(.plain)
            .background(Color.appCanvas.ignoresSafeArea(edges: .top))
    }
}

struct PageTitle: View {
    let text: String
    var face: String? = nil
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack {
            Text(text).font(.dm(33, .heavy)).tracking(-0.95)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let face {
                Image("face-" + face).resizable().scaledToFit().frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                    .keyframeAnimator(initialValue: 0.0, trigger: face) { [reduceMotion] view, degrees in
                        view.rotationEffect(.degrees(reduceMotion || text != "search." ? 0 : degrees))
                    } keyframes: { _ in
                        CubicKeyframe(-10, duration: 0.2)
                        CubicKeyframe(0, duration: 0.35)
                    }
            }
        }
        .multilineTextAlignment(.leading)
    }
}

struct Illustration: View {
    let name: String
    var height: CGFloat = 162

    var body: some View {
        Image("scene-" + name).resizable().scaledToFit()
            .frame(height: height)
            .accessibilityHidden(true)
    }
}

// Keep the review actions within reach even when a folder contains thousands of files.
struct ReviewList<Rows: View>: View {
    let count: Int
    @ViewBuilder let rows: () -> Rows

    var body: some View {
        if count > 12 {
            ScrollView {
                LazyVStack(spacing: 2, content: rows)
            }
            .frame(height: 340)
            .scrollIndicators(.visible)
        } else {
            VStack(spacing: 2, content: rows)
        }
    }
}

/// Flexible spacers keep the action near the bottom until Dynamic Type or a
/// short screen needs the whole page to scroll.
struct VaultPage<Content: View>: View {
    var canvas: Color = .appCanvas
    var bottom: CGFloat = 40
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0, content: content)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, max(6, bottom - proxy.safeAreaInsets.bottom))
                    .frame(maxWidth: 560, minHeight: proxy.size.height, alignment: .top)
                    .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(canvas.ignoresSafeArea())
    }
}
