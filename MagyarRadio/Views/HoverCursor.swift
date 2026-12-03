import SwiftUI
import AppKit

/// Pointing-hand cursor that can't leak.
///
/// The hand-rolled `.onHover { push() } else { pop() }` pairs dotted around the
/// views leaked whenever the hovered row was destroyed — removing a station,
/// or just switching tabs — because the exit callback never fires and the
/// unbalanced `NSCursor` stack leaves the hand cursor stuck app-wide.
struct PointingHandCursor: ViewModifier {
    let onHoverChange: ((Bool) -> Void)?

    @State private var isHovering = false

    func body(content: Content) -> some View {
        content
            .onHover { hovering in
                guard hovering != isHovering else { return }
                isHovering = hovering
                if hovering { NSCursor.pointingHand.push() } else { NSCursor.pop() }
                onHoverChange?(hovering)
            }
            .onDisappear {
                guard isHovering else { return }
                isHovering = false
                NSCursor.pop()
                onHoverChange?(false)
            }
    }
}

extension View {
    /// Shows the pointing hand while hovered, reporting the state back so rows
    /// can drive their own highlight.
    func pointingHandCursor(onHoverChange: ((Bool) -> Void)? = nil) -> some View {
        modifier(PointingHandCursor(onHoverChange: onHoverChange))
    }
}
