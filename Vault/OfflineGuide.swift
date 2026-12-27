import SwiftUI

struct OfflineGuide: View {
    var body: some View {
        PageTitle(text: "offline guide.", face: "curious")
        settingsSection("Access")
        settingsGroup {
            question("What if I forget my pattern?",
                     "Tap Recover on the lock screen. Enter your nine recovery words in order, then draw a new pattern twice. Vault only shows the words during setup. Without them, you can’t reset a forgotten pattern.")
            divider
            question("How do I open another vault?",
                     "Tap the padlock and draw the other vault’s pattern. To start a separate vault, tap Create a vault on the lock screen. Drawing an unknown pattern won’t erase anything.")
            divider
            question("When does Vault lock?",
                     "Switching apps locks Vault immediately and can interrupt transfers. Set the idle timer in Privacy & locking. Recording a video pauses it. Vault locks if it detects screen recording or mirroring. Screenshots are still possible.")
        }

        settingsSection("Backups & recovery")
        settingsGroup {
            question("Can I recover deleted files?",
                     "Open Files → Trash, select the items and tap Restore. Trash still uses space. New backups skip it. After permanent deletion, look for an earlier backup or the original in Photos or Files. Recovery words alone can’t bring files back.")
            divider
            question("How do I save and test a backup?",
                     "In Backup & restore, choose Save a backup. Enter your nine words and tap Save encrypted file. Save to a separate drive and keep the words elsewhere. Choose Test a backup to verify the file without changing this vault.")
            divider
            question("How do I rescue files on this phone?",
                     "Tap Recover, enter your nine words and tap Rescue files. For a saved backup, tap Restore a backup, choose the file, enter its words and tap Open read-only. Select items and tap Save encrypted selection for a separate backup with new words. Exported originals are unencrypted.")
            divider
            question("How do I move to a new device?",
                     "On the new device, tap Restore a backup. Choose the file, enter its nine words and tap Verify backup. Set a new pattern. Check your files and folders before removing anything from the old device.")
        }

        settingsSection("Files & sharing")
        settingsGroup {
            question("What happens when I import?",
                     "Vault makes a copy. Originals stay in Photos or Files. Choose downloaded items to stay offline. Import camera recordings before leaving Vault or you may lose them.")
            divider
            question("Why won’t a file open?",
                     "Go to Vault storage → Check originals. Review Unavailable in Files and warnings in Trash. If part of a Live Photo is intact, tap Share to review the surviving file. Keep earlier backups.")
            divider
            question("What does sharing reveal?",
                     "Share → Export to Files creates an unencrypted copy. Anyone with it can see details such as names and location. A Live Photo exports as a photo and a video that may include sound. Your Files provider may sync the copies.")
        }
    }

    private var divider: some View { Divider().padding(.leading, 16) }

    private func question(_ title: String, _ answer: String) -> some View {
        ReadingTopic(title: title) {
            Text(answer).font(.dm(15)).foregroundStyle(Color.secondaryInk)
        }
    }
}

struct ReadingTopic<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @State private var expanded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(title: String, initiallyExpanded: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
        _expanded = State(initialValue: initiallyExpanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                    expanded.toggle()
                }
            } label: {
                HStack(spacing: 12) {
                    Text(title).font(.dm(16, .medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: expanded ? "minus" : "plus")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color.secondaryInk).accessibilityHidden(true)
                }
                .padding(.vertical, 12).padding(.horizontal, 16)
                .frame(minHeight: 52)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(expanded ? "Expanded" : "Collapsed")
            if expanded {
                content()
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16).padding(.bottom, 18)
            }
        }
        .multilineTextAlignment(.leading)
    }
}
