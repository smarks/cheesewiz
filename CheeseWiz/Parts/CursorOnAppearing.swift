import SwiftUI

extension View {
    /// Puts the cursor in a field that has just appeared, by asking until the cursor has
    /// moved. After a click on the Mac a screen appears before its fields are in the
    /// window, and a request made then is lost without a word.
    ///
    /// `isWanted` has to turn false once a field has the cursor, or a screen shown again
    /// asks again.
    func putCursor<Field: Hashable>(
        in field: Field,
        of focus: FocusState<Field?>.Binding,
        when isWanted: Bool
    ) -> some View {
        task(id: isWanted) {
            let before = focus.wrappedValue
            guard isWanted, before != field else { return }
            while focus.wrappedValue == before {
                focus.wrappedValue = field
                do {
                    try await Task.sleep(for: .milliseconds(20))
                } catch {
                    // The cursor has moved, or the screen is gone.
                    return
                }
            }
        }
    }
}
