import SwiftUI

extension View {
    /// Puts the cursor in a field of a screen that has just appeared, by asking until a
    /// field has it. After a click on the Mac the screen appears before its fields are in
    /// the window, and a request made then is lost without a word.
    ///
    /// `isWanted` has to turn false once a field has the cursor, or a screen shown again
    /// asks again.
    func putCursor<Field: Hashable>(
        in field: Field,
        of focus: FocusState<Field?>.Binding,
        when isWanted: Bool
    ) -> some View {
        task(id: isWanted) {
            guard isWanted else { return }
            while focus.wrappedValue == nil {
                focus.wrappedValue = field
                do {
                    try await Task.sleep(for: .milliseconds(20))
                } catch {
                    // A field has the cursor, or the screen is gone.
                    return
                }
            }
        }
    }
}
