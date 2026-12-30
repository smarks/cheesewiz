#if os(macOS)
    import AppKit

    /// Says at a quit that the last change is not saved, and why, and asks what to do.
    @MainActor
    enum UnsavedChangeAlert {
        enum Answer: CaseIterable {
            case tryAgain
            /// The app stays open, and the change stays in it.
            case goBack
            case leaveUnsaved

            fileprivate var title: LocalizedStringResource {
                switch self {
                case .tryAgain: .troubleRetry
                case .goBack: .quitCancel
                case .leaveUnsaved: .quitWithoutSaving
                }
            }
        }

        static func ask(about trouble: Trouble) -> Answer {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = String(localized: trouble.message)
            alert.informativeText = trouble.reason
            let answers = Answer.allCases
            for answer in answers {
                let button = alert.addButton(withTitle: String(localized: answer.title))
                if answer == .goBack { button.keyEquivalent = "\u{1B}" }  // not displayed
                button.hasDestructiveAction = answer == .leaveUnsaved
            }
            let first = NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
            let pressed = alert.runModal().rawValue - first
            // Something other than a button can end the question, and that loses nothing.
            return answers.indices.contains(pressed) ? answers[pressed] : .goBack
        }
    }
#endif
