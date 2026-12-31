import SwiftUI

extension View {
    /// Puts the cursor in a field that has just appeared, by asking until the cursor has
    /// moved. After a click on the Mac a screen appears before its fields are in the
    /// window, and a request made then is lost without a word.
    ///
    /// A text at rest has no field to put it in, so the one meant is told to open.
    ///
    /// `isWanted` has to turn false once a field has the cursor, or a screen shown again
    /// asks again.
    func putCursor<Field: Hashable>(
        in field: Field,
        of focus: FocusState<Field?>.Binding,
        when isWanted: Bool
    ) -> some View {
        transformEnvironment(\.fieldAwaitingCursor) { awaiting in
            if isWanted { awaiting = AnyHashable(field) }
        }
        .task(id: isWanted) {
            let before = focus.wrappedValue
            guard isWanted, before != field else { return }
            // On its way from another field the cursor can be in none for a moment.
            while focus.wrappedValue == before || focus.wrappedValue == nil {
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

extension EnvironmentValues {
    /// The field of the screen that is to open for the cursor, which is on its way.
    @Entry var fieldAwaitingCursor: AnyHashable?
}
