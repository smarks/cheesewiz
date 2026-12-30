import SwiftUI

/// What the reader is asked before something is done for good. It holds words and no
/// records: the question is still on its way out when the thing is done, and a record that
/// is gone cannot be read.
struct Question {
    let title: LocalizedStringResource
    let message: LocalizedStringResource
    /// On the button that does it.
    let confirm: LocalizedStringResource
    var isDestructive = true
    let yes: @MainActor () -> Void
    var no: @MainActor () -> Void = {}
}

extension View {
    func asks(_ question: Binding<Question?>) -> some View {
        alert(
            Text(question.wrappedValue?.title ?? .cancel),
            isPresented: Binding {
                question.wrappedValue != nil
            } set: { isPresented in
                if !isPresented { question.wrappedValue = nil }
            },
            presenting: question.wrappedValue
        ) { asked in
            Button(asked.confirm, role: asked.isDestructive ? .destructive : nil, action: asked.yes)
            Button(.cancel, role: .cancel, action: asked.no)
        } message: { asked in
            Text(asked.message)
        }
    }
}
