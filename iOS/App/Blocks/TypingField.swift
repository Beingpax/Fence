import SwiftUI

/// UIKit reports every key press; SwiftUI's field merges quick ones, so fast typing looked like a paste.
struct TypingField: UIViewRepresentable {
    @Binding var text: String
    let limit: Int

    func makeUIView(context: Context) -> UITextField {
        let field = Field()
        field.delegate = context.coordinator
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.spellCheckingType = .no
        field.smartInsertDeleteType = .no
        field.inlinePredictionType = .no
        field.keyboardType = .asciiCapable
        field.textColor = .clear
        field.tintColor = .clear
        field.accessibilityLabel = "Code"
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) { context.coordinator.parent = self }
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: TypingField
        init(parent: TypingField) { self.parent = parent }

        func textField(_ field: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
            let isTyping = string.count <= 1 && (field.text?.count ?? 0) + string.count - range.length <= parent.limit
            if !isTyping { Haptics.shared.refuse() }
            return isTyping
        }

        @objc func changed(_ field: UITextField) { parent.text = field.text ?? "" }
    }

    private final class Field: UITextField {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil { becomeFirstResponder() }
        }

        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { false }
        override func closestPosition(to point: CGPoint) -> UITextPosition? { endOfDocument }
    }
}
