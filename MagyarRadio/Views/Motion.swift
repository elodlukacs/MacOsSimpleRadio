import SwiftUI
import AppKit

/// Shared motion vocabulary so every transition in the popover feels like it
/// belongs to the same app.
///
/// Everything here is a one-shot, state-driven animation — no `repeatForever`,
/// which keeps the render loop pinned while the menu bar app sits idle.
/// Spatial motion drops out when the user asks for Reduce Motion.
enum Motion {
    static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// Hover highlights — colour only, so it survives Reduce Motion.
    static let hover: Animation = .easeOut(duration: 0.14)

    /// Selection, toggles, rows coming and going.
    static var snappy: Animation? {
        reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.84)
    }

    /// Larger content swaps — tabs, the now-playing title.
    static var gentle: Animation? {
        reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.9)
    }

    /// Plain crossfades between loading / error / content states.
    static var fade: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.2)
    }

    /// Image loads handed to `AsyncImage(transaction:)`.
    static var imageLoad: Transaction {
        Transaction(animation: reduceMotion ? nil : .easeOut(duration: 0.25))
    }
}

extension AnyTransition {
    /// Content settling in from just below, leaving upward.
    static var rise: AnyTransition {
        .asymmetric(
            insertion: .opacity.combined(with: .offset(y: 6)),
            removal: .opacity.combined(with: .offset(y: -6))
        )
    }

    /// Small controls appearing in place.
    static var pop: AnyTransition {
        .opacity.combined(with: .scale(scale: 0.7))
    }
}

/// `.plain` with a slight give under the pointer.
struct PressableButtonStyle: ButtonStyle {
    var pressedScale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? pressedScale : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

// MARK: - macOS 14 refinements

extension View {
    /// Morphs between SF Symbols instead of snapping (macOS 14+).
    @ViewBuilder
    func symbolReplaceTransition() -> some View {
        if #available(macOS 14.0, *) {
            contentTransition(.symbolEffect(.replace))
        } else {
            self
        }
    }

    /// Rolls digits instead of swapping the whole string (macOS 14+).
    @ViewBuilder
    func numericTextTransition(countsDown: Bool = false) -> some View {
        if #available(macOS 14.0, *) {
            contentTransition(.numericText(countsDown: countsDown))
        } else {
            self
        }
    }

    /// A single bounce whenever `value` changes (macOS 14+).
    @ViewBuilder
    func bounce<V: Equatable>(on value: V) -> some View {
        if #available(macOS 14.0, *) {
            symbolEffect(.bounce, value: value)
        } else {
            self
        }
    }
}
