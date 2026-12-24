# Vault demo flow review

## Product flow

Draw a pattern to open one vault. Files, folders, notes, settings, backup and outgoing share links belong to that vault. The lock screen never lists saved vaults. Recovery uses nine words pasted into one field. There is no Keychain recovery.

The review covered all 34 original screens. The active tour now has 31 screens. The Home dashboard, shortcut setup and morning/evening reminder screens were removed from navigation and the overview.

## Changes by screen

| Original screen | Result |
| --- | --- |
| Welcome | Begin creates a fresh, empty vault record. |
| Personalize | Removed from setup and tour. |
| Create pattern | Repeat to confirm. Retracing removes the last dot. No sample-pattern shortcut inside the app. |
| Recovery words | Nine random demo words, copy together, regenerate before saving. |
| Storage choice | Backup choice applies to this vault. |
| First vault | Starts empty, with Add files. |
| Unlock | Pattern selects a matching demo record. No sample-vault bypass. |
| Recover access | Words select a matching record. Changing its pattern preserves its files. |
| Home | Removed. Unlock opens Files directly. |
| Library | Renamed Files. Only the opened vault’s contents appear. |
| Folders | Belong to this vault. Import can target the vault root or a folder. |
| Search | Searches this vault’s sample files. |
| Viewer | Shows only the selected files. Removed the misleading Note attachment action. |
| Item details | Applies to the viewed item. |
| Select items | Select files for sharing or folder organization. |
| Add items | Photo import, camera, Files and notes remain. |
| Private camera | Simulated camera, with no actual device capture. |
| Choose media | Select sample files to import. |
| New note | Removed the fixed diary date. Editing updates the existing note. Drafts clear on lock. |
| Review import | Folder destination stays within this vault. |
| Import complete | Direct wording and View files action. |
| Share files | Named sample link, expiry, export and location options. View-only preview. |
| Shared preview | Shows only the selected copy. |
| Shared files | Outgoing links from this vault. Removed the received-vault inbox. |
| Open invitation | Shared files open independently. Close returns to the pattern screen. |
| Vault settings | Files, backup, sync, sharing and recovery apply only to this vault. |
| Privacy | Removed nonfunctional decoy creation. Duress remains clearly labeled as unimplemented. |
| Backup and restore | Applies to this vault. No reminder scheduler. |
| Add a device | Labeled Sync this vault. Pairing remains simulated. |
| Storage | Current-vault file and note counts replace the invented history chart. |
| Reminders | Removed from navigation and tour. |
| Unknown pattern | No existing content is shown. Offers vault creation or another pattern. |
| Edit image | Rotation and mirroring remain within the current vault. |
| Import paused | Correctly states that nothing has been saved yet. Retry imports the batch. |

## Validation

A Node VM exercised all 31 active screen functions and compiled their inline click handlers. Checks covered separate vault creation, import isolation, correct and incorrect recovery, pattern changes, retracing, lock cleanup of note drafts and selections, note editing without duplication, and closing an invitation without opening private files. Both standalone demos and their source template use the same implementation. The existing Python frontend build completed successfully in a temporary directory and produced the tested script. Editable share names are escaped before display.

The local-file browser policy prevented visual inspection. These checks do not establish pixel layout, touchscreen behavior, production encryption, forensic deniability or secure persistence. All secrets and records in this HTML demo remain ordinary in-memory JavaScript data and reset on reload. Device sync, cloud backup, sharing and duress remain simulations or explanatory previews.

The external screen picker deliberately bypasses the app flow for design review. Its arrows preview isolated screens. Use the controls inside the phone to test a complete flow.

The reference for the product flow was [Vaultaire’s public feature description](https://vaultaire.app/). This implementation preserves Vault’s agreed manual recovery and selected-file sharing design rather than claiming full Vaultaire feature parity.
