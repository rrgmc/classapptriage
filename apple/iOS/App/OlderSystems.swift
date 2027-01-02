import SwiftUI

// What looks or works differently before iOS 26. The app runs from iOS 17 on.

extension ButtonRole {
    /// The button that saves and closes a sheet.
    static var confirmIfKnown: ButtonRole? { if #available(iOS 26, *) { .confirm } else { nil } }
    /// The button that closes something.
    static var closeIfKnown: ButtonRole? { if #available(iOS 26, *) { .close } else { nil } }
}

/// Closes a sheet that has nothing to save. The system draws a cross from iOS 26 on.
struct CloseButton: View {
    let action: () -> Void

    var body: some View {
        if #available(iOS 26, *) { Button(role: .close, action: action) } else { Button(.Actions.done, action: action) }
    }
}

/// Leaves a sheet without saving.
struct CancelButton: View {
    let action: () -> Void

    var body: some View {
        if #available(iOS 26, *) {
            Button(role: .cancel, action: action)
        } else {
            Button(.Account.cancel, role: .cancel, action: action)
        }
    }
}

/// The background of a bar that floats over a list. The tint keeps the words below it from showing through its own.
struct FloatingBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.glassEffect(.regular.tint(Color(.systemBackground).opacity(0.7)), in: .rect(cornerRadius: 24))
        } else {
            content
                .background(.regularMaterial, in: .rect(cornerRadius: 16))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 2)
        }
    }
}

/// The look of a button that lies on a picture.
struct ButtonOnPicture: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.buttonStyle(.glass)
        } else {
            content.buttonStyle(.bordered).background(.regularMaterial, in: .capsule)
        }
    }
}
