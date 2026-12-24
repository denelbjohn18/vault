# Vault interface design

## Approved iPhone UI

Use the [squirrel handoff](design/vault-ui/README.md) for implementation. The [screen browser](design/vault-ui/index.html), [interactive prototype](design/vault-ui/tour.html) and [user flows](design/vault-ui/flows.md) cover the iPhone design. The approved app icon is the [squirrel in a shield](design/vault-ui/assets/app-icon/shield.svg).

The [iPad concept](design/tablet.png) below explores a three-column layout. The iPad visual design is still open. The earlier phone palette, illustrations and navigation below are historical references.

## Initial gallery concepts

The working name is Vault. Give it the feel of a small photo album, with warm paper, deep green ink, expressive headings and one terracotta action. Keep attention on the photographs. The lock screen reveals no family names, account avatar, gallery counts or cloud status. The sample artwork and screen compositions were made for this proposal.

![Phone concepts for drawing a pattern, viewing a private weekend gallery and reviewing a selected-items invitation](design/phone.png)

## Navigation

- **Cold launch.** Show the access screen even when launched from an invitation. Make Create, Recover, Open invitation and Help explicit. Defer system permission prompts to the corresponding action. A link must never unlock an existing gallery.
- **First vault.** Explain local-only storage, draw or tap a sequence twice, offer generated recovery words, confirm them in a private setting, then choose backup. Finish at an empty library with Add photos, Take a photo and Import from Files. A lower-visibility practice workspace uses only included sample illustrations.
- **Return.** One 5 by 5 grid accepts a gesture or tap sequence. Do not reveal other vaults on an unmatched sequence. Show an empty gallery with Lock, Try again and explicit creation. Creating requires confirmation. Never interpret an unavailable Keychain as an empty installation.
- **Inside a vault.** The header shows this vault's title, backup status and Lock. Search, Select and the dated grid lead to a full-screen viewer. The thumb toolbar contains Add, Folders, Share and More. More contains pending items, duplicates, storage, recovery, backup, devices and appearance.
- **Viewer.** Tap for tools. Swipe to move, pinch to zoom, and use a filmstrip, Info, Edit and Export. Show destructive replacements explicitly. Dim the background for playback. Hide sensitive metadata until requested.
- **Sharing.** Start from a selection. Show item count, total size, recipient, expiry, export policy, location handling and future-update policy in one review. Default to one named recipient, view only, seven days, export off and location removal for supported media. If redaction cannot be verified, exclude the item until explicitly resolved. A whole-vault share warns that future files and accepted contributions are included.
- **Settings.** Device-wide settings contain accessibility, language and appearance. Recovery, sync, duress and share controls are context-specific. Keep ordinary decoy creation separate from destructive setup. Require backup or offline recovery rehearsal for important vaults before setup. Warn about irreversible loss without revealing any other collection on screen.

## iPad and larger type

![Three-column iPad concept showing a single unlocked vault, a media grid and a large detail view](design/tablet.png)

Use a NavigationSplitView with the active vault's sections, a collection grid and a preview. At narrow widths collapse to the phone flow. Preserve selection, ordering and scroll position as the column count changes. Escape dismisses a sheet, arrow keys browse and Command-L locks. Display a neutral screen on external displays until the owner approves the current item. Never reveal received shares there.

## Visual system

| Element | Specification |
| --- | --- |
| Surfaces | Paper #FCFAF3, grouped surface #E8EBE2, ink #192F31 and secondary text #5C716C. Dark mode uses #152422, #203532 and #F5F2E7. |
| Actions | Terracotta #A3371B for primary actions, pine #2E6556 for verified status. In dark mode use #FFC5A3 on dark surfaces. Reserve semantic red for irreversible actions. Include explicit text and icons. |
| Type | Use the system serif design for display titles, SF Pro for controls and body and tabular digits for progress. Start at 34, 17 and 13 points, all via Dynamic Type. |
| Layout | Four-point base, 20-point phone margins, 4-point photo gutters, 12-point sheets and 44-point minimum action targets. Grid tiles adapt to available width. |
| Feedback | Short haptic on a selected dot if enabled. Hide trail on request. Let authentication finish at real speed. Avoid fixed pretend unlocking delays. Respect Reduce Motion and Increase Contrast. |

## Accessibility and failure states

Provide a focusable grid with row and column labels, an explicit finish control and private haptics. Announce progress without repeating the secret in a completion message. Offer a strong text passphrase as an alternative entry mode after the same recovery review. Test VoiceOver, Voice Control, Switch Control and hardware keyboards on real devices.

Use these states in the prototype and UI tests. Each state has an action that preserves existing data.

| Situation | Copy and action |
| --- | --- |
| Import interrupted | “18 of 22 items saved. Your originals are still in Photos.” Retry four or review them. |
| Backup paused | “This copy is only on this device.” Show last verified backup and Resume. |
| Device replaced | “Use the recovery phrase for this vault.” Explain which Apple Account is needed. |
| Share expired | “Access has ended.” Clear cached previews and return to the neutral screen. |
| Destructive setup | “Opening this vault will remove other vaults from this device.” Require a practice run and explicit opt-in. |
| No match | “No items here.” Provide Lock and Try again. Avoid any count of other collections. |

## Personal touches worth testing

1. **Travel selection.** Create a fixed, redacted family photo set from a trip. Preview exactly what another person can open. New files stay private unless deliberately added.
2. **Recovery rehearsal.** Verify a private sample from a backup without replacing the live library. Distinguish a successful sample from a complete restore. Offer a private reminder inside the unlocked vault only.
3. **Family preferences.** Choose large controls, preferred language, dark appearance and gallery density per device. Store favorites, aliases and optional color accents inside the corresponding vault. Nothing personalized appears before unlock.
4. **Portable exit.** Give the user a readable export and a separate encrypted archive. Explain who can read each. This path matters if an Ad Hoc installation expires.
