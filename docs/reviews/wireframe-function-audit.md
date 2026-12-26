# Wireframe and native functionality audit

Reviewed the [21 original flows](../design/vault-ui/flows.md), the original Files/Viewer/Details/Edit screens, current native routes, and changes against `6c3cf22` (before the Photos viewer) and `5c33037` (first full-screen viewer). The comparison covers source behavior and focused simulator tests. Physical checks are listed separately.

**Lock now** stays at the top right of Files, Folders, Settings, folder contents, Search, selection and Trash. The empty vault, import and export reviews, unlocked backup screen and viewer with controls visible also have a direct lock button. Tapping it uses the existing lock action.

## Photos changes and current corrections

| Area | Original behavior | Earlier Photos change and current implementation |
| --- | --- | --- |
| Viewer appearance | Light Vault canvas and consistent app controls. | Black canvas began in `5c33037`, followed by forced dark appearance in the viewer, Info and Editor. The current correction uses the light Vault canvas and dark controls throughout those views and the photo pages. Synthetic screenshots confirmed the light viewer, Info sheet and editor. |
| Library actions | Direct Search and Lock buttons; native Trash button also showed an accessible count. | The Photos pass moved all three into Library options. The current Files toolbar restores direct Search, Trash and Lock buttons, including the accessible Trash count. The toolbar remains visible while the library scrolls. Direct lock controls also remain available on the other library screens listed above. |
| Visible action labels | Favorite/Saved, Edit and Share labels in the design; earlier native Delete also had a label. | The Photos pass reduced these to icons. The current viewer restores visible Share, Favorite/Saved, Info, Edit and Trash labels. Edit appears for supported images. |
| Navigation and context | Previous/Next buttons, visible item count and filename. | Previous/Next were removed in `5c33037`, and count later moved into Info. The current viewer restores direct Previous/Next controls, filename and item count in the header. An available capture date supplements the filename instead of replacing it. The thumbnail strip remains hidden in compact height, where Previous/Next flank the action bar. Hidden-name settings still apply. |
| Grouping | Imported/sample-date sections in the earlier native library. | The continuous three-column grid remains, in catalog order. Real-import relative order remains; mixed sample/import ordering can differ. The earlier sections were not complete real capture-date groups. |
| Editing | Prototype saves the transform and immediately displays the edited item. | New native editor saves a separate encrypted PNG, returns to the original, and shows the copy in the library. Originals remain intact. Neither earlier native baseline had a working editor. This behavior differs from F11. |
| Non-photo readability | Media preview inherited the app foreground style. | The earlier audit found forced dark photo pages around white text/fallback cards, a possible contrast problem. The dark override has been removed and the pages now use the light Vault canvas. Text, unsupported-file and error states still need visual verification. |

Evidence: [library actions](../../Vault/LibraryView.swift), [viewer and Info](../../Vault/LibraryView.swift), [pager host](../../Vault/PhotoPager.swift), [preview cards](../../Vault/MediaViewer.swift), [editor](../../Vault/PhotoEditor.swift).

The current correction retains tile expansion, interactive return, horizontal paging, the continuous filmstrip and zoom preservation. See the checks below.

## Original flow coverage

“Preserved” below means the native route remains implemented and was not removed by the Photos changes. Runtime coverage is listed separately.

| Flow | Current native behavior | Parity assessment |
| --- | --- | --- |
| F01 Create | Create, confirm, recovery words, verify words, local-storage notice, empty vault. | Preserved. Word verification and offline storage replace the prototype storage choice; they predate Photos. |
| F02 Return/lock | Existing vault uses pattern entry; manual lock returns there. Welcome says Open vault. | Preserved. One tap on the padlock returned to pattern entry in Files, Folders, the viewer, import review, export review and backup. |
| F03 Unmatched pattern | Empty result, retry or create; valid attempted patterns can be reused. | Preserved. Existing creation validation can require drawing again. |
| F04 Recover | Matching recovery words reset the pattern for the same local vault. | Preserved. Backup settings restore an archive; local recovery starts from Unlock or Change pattern. |
| F05 Import photos | System picker/bundled samples, destination review, import, completion. | Preserved. General real-file duplicate review remains an older backlog gap. |
| F06 Retry import | Sample pause/retry and in-session retry after real failure. | Preserved. Durable resume after relaunch is not implemented; backgrounding cancels pending imports. This predates Photos. |
| F07 Private camera | Native photo/video capture, review, import, explicit silent recording. | Preserved. Physical camera checks remain manual. |
| F08 Files/Paste | Files and nested-folder import with review. | Files preserved. Paste has no native route; older backlog V018. |
| F09 Notes | Text-file import/preview exists, but no note composer or note editing. | Older prototype-to-native gap, backlog V027. |
| F10 Browse/search | Search results scope the viewer; Back returns to search; Info available. | Preserved. Direct Search, light appearance, action labels, Previous/Next and filename/count are restored in the current correction. |
| F11 Edit | Rotate, flip, square crop, reset, Save copy. | New partial native implementation. Copy-saving differs from editing the current displayed item in the prototype. |
| F12 Organize | Selection, Select all, folder creation and moving items. | Preserved. |
| F13 Share link | Review fixed selection and export originals through Files. | Intentional offline substitution predating Photos. No shared link or location-removal control; original metadata is retained and disclosed. |
| F14 Link permissions | No recipient permissions or expiry management. | Prototype-only connected feature, already outside the native offline scope. |
| F15 Revoke link | No remotely revocable sharing; exported copies cannot be recalled. | Prototype-only connected feature, already outside scope. |
| F16 Invitations | No incoming invitation or restricted recipient viewer. | Prototype-only connected feature, already outside scope. |
| F17 Privacy/locking | Idle lock, hidden names/covers/pattern trail, background/protected-data/capture locking, recovery-based pattern change. | Open vaults lock immediately when switching apps. Only the screen showing new recovery words can resume setup, for up to a minute and subject to the idle limit. |
| F18 Backup | Save encrypted file, test backup, restore through Files. | Preserved offline replacement for automatic backup enable/pause/resume. |
| F19 Pair device | Manual migration through backup/restore; no pairing or automatic sync. | Already deferred. The wireframe explicitly calls pairing simulated. |
| F20 Favorites | Per-item persistence and Favorites filter. | Preserved. The earlier Photos pass replaced the illustrated toast with text; the current correction restores the illustration when adding a favorite. |
| F21 Folders | Create/browse folders; viewer stays scoped to the visible folder items. | Preserved. Edited copies retain folder membership. |

Scope references: [prototype limits](../design/vault-ui/README.md), [native build plan](../build-plan.md), [backlog](../backlog.md), [offline export](offline-export.md), [release scope](../release.md). Connected features must not be enabled to imitate prototype screens.

## Verification and follow-up

- On the isolated iPhone 17 simulator, a quick app switch preserved the setup words and the clipboard copy. After more than a minute away, first-time setup returned to Welcome. Leaving the confirmation field still locked immediately.
- The earlier UI test helper opened Library options automatically. That hid the extra step. It now requires direct controls. Tests confirmed one-tap locking from Files, Folders and the viewer, successful reopening, and access to the actions at larger text sizes.
- Import, export review and backup each returned to pattern entry with one tap. Reopening preserved the saved samples and discarded the unconfirmed import. The recovery, relaunch, background lock, offline guide, Trash, storage check and larger-text screens passed their simulator checks.
- The full-screen browsing test covered Previous/Next, position, zoom, paging, Info, editing a copy and returning to the grid. Synthetic screenshots confirmed light styling across the grid, viewer, Info and editor.
- The scrolled Files and Search returns, filmstrip synchronization, selection, folder creation, moving twelve samples, reopening the folder and locking from it passed. Backup review and restore entry passed after the UI test used the keyboard Return action.
- The walkthrough build passed offline package and development-signature checks and was installed in place on the paired iPhone. Top-level Documents and Library modification times matched before and after installation. No personal files were opened.
- The iPhone walkthrough was completed before the final review fixes. Recheck Flip followed by clockwise Rotate and locking during a swipe on the next device build. VoiceOver traversal, uncommon media and error cards, and edited-copy color fidelity remain manual checks. The opt-in portrait rotation test now expects magnification to survive rotation and requires a seeded 9:16 image.
- Editor copies are 8-bit sRGB PNGs without original embedded metadata. They do not retain the original HDR or wide-gamut representation. The original file is unchanged.

See the [physical checklist](manual-device-checks.md) for the next device pass.
