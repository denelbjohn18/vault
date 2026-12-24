# Vault user flows

Each row follows the controls inside the phone. The external tour arrows step through design examples. Counts, files and permission choices vary with the sample data.

Use the [screen browser](index.html#flows) for side-by-side views or the [prototype](tour.html) to try a path.

## F01 · Create a vault

A new vault starts empty. If the patterns differ, stay on confirmation and show S03. The backup choice can switch to S04.

[Open the visual sequence](flows/F01-create.png)

| From | Action | To |
| --- | --- | --- |
| [01 Welcome](screens/01-welcome.png) | Begin | [02 Create pattern](screens/02-create-pattern.png) |
| [02 Create pattern](screens/02-create-pattern.png) | Draw eight or more dots | [S01 Pattern ready](states/S01-pattern-ready.png) |
| [S01 Pattern ready](states/S01-pattern-ready.png) | Continue | [S02 Confirm pattern](states/S02-confirm-pattern.png) |
| [S02 Confirm pattern](states/S02-confirm-pattern.png) | Repeat the same pattern and confirm | [03 Recovery words](screens/03-recovery-words.png) |
| [03 Recovery words](screens/03-recovery-words.png) | Save the words | [04 Backup choice](screens/04-backup-choice.png) |
| [04 Backup choice](screens/04-backup-choice.png) | Choose storage and continue | [05 First vault](screens/05-first-vault.png) |

## F02 · Return to a vault

Opening a matching vault goes directly to Files. A different pattern takes the separate path in F03.

[Open the visual sequence](flows/F02-unlock.png)

| From | Action | To |
| --- | --- | --- |
| [01 Welcome](screens/01-welcome.png) | I have a vault | [29 Unlock](screens/29-unlock.png) |
| [29 Unlock](screens/29-unlock.png) | Start the pattern | [S05 Pattern in progress](states/S05-drawing.png) |
| [S05 Pattern in progress](states/S05-drawing.png) | Finish a matching pattern and unlock | [13 Files](screens/13-files.png) |
| [13 Files](screens/13-files.png) | Lock | [29 Unlock](screens/29-unlock.png) |

## F03 · Unmatched pattern

The empty screen reveals nothing about existing vaults. Draw a pattern returns to 29. Creating from here reuses the attempted pattern for confirmation.

[Open the visual sequence](flows/F03-unknown.png)

| From | Action | To |
| --- | --- | --- |
| [29 Unlock](screens/29-unlock.png) | Submit an unmatched pattern | [30 Unknown pattern](screens/30-unknown-pattern.png) |
| [30 Unknown pattern](screens/30-unknown-pattern.png) | Create a vault | [S02 Confirm pattern](states/S02-confirm-pattern.png) |
| [S02 Confirm pattern](states/S02-confirm-pattern.png) | Repeat the attempted pattern and confirm | [03 Recovery words](screens/03-recovery-words.png) |

## F04 · Recover access

A mismatch shows S06. A matching recovery record keeps its files and folders. This flow also starts in Backup and restore.

[Open the visual sequence](flows/F04-recover.png)

| From | Action | To |
| --- | --- | --- |
| [29 Unlock](screens/29-unlock.png) | Recover | [31 Recover access](screens/31-recover.png) |
| [31 Recover access](screens/31-recover.png) | Enter the nine matching words | [02 Create pattern](screens/02-create-pattern.png) |
| [02 Create pattern](screens/02-create-pattern.png) | Enter a new pattern | [S02 Confirm pattern](states/S02-confirm-pattern.png) |
| [S02 Confirm pattern](states/S02-confirm-pattern.png) | Repeat and confirm | [13 Files](screens/13-files.png) |

## F05 · Import photos

Select copies and review the destination. Clearing all selections disables review. S11 shows duplicates and S10 chooses a folder.

[Open the visual sequence](flows/F05-import.png)

| From | Action | To |
| --- | --- | --- |
| [13 Files](screens/13-files.png) | Add files | [06 Add items](screens/06-add-items.png) |
| [06 Add items](screens/06-add-items.png) | Photo library | [07 Choose media](screens/07-choose-media.png) |
| [07 Choose media](screens/07-choose-media.png) | Review selection | [08 Review import](screens/08-review-import.png) |
| [08 Review import](screens/08-review-import.png) | Import sample items | [10 Import complete](screens/10-import-complete.png) |
| [10 Import complete](screens/10-import-complete.png) | View files | [S39 After import](states/S39-files-imported.png) |

## F06 · Resume an import

The paused batch has saved nothing. Review items goes back to 08 with the existing selection.

[Open the visual sequence](flows/F06-retry.png)

| From | Action | To |
| --- | --- | --- |
| [08 Review import](screens/08-review-import.png) | Preview an interruption | [09 Import paused](screens/09-import-paused.png) |
| [09 Import paused](screens/09-import-paused.png) | Retry import | [10 Import complete](screens/10-import-complete.png) |
| [10 Import complete](screens/10-import-complete.png) | View files | [S39 After import](states/S39-files-imported.png) |

## F07 · Use the private camera

The camera uses sample artwork. S42 shows a flipped view. Confirmation counts depend on the current batch.

[Open the visual sequence](flows/F07-camera.png)

| From | Action | To |
| --- | --- | --- |
| [06 Add items](screens/06-add-items.png) | Private camera | [11 Private camera](screens/11-private-camera.png) |
| [11 Private camera](screens/11-private-camera.png) | Take sample photo | [S12 Review capture](states/S12-camera-review.png) |
| [S12 Review capture](states/S12-camera-review.png) | Import sample items | [S43 One item saved](states/S43-one-saved.png) |

## F08 · Import from Files or Paste

Files enters the media picker. Paste a copy goes directly from 06 to S40, followed by S43. The review source and counts follow the selection.

[Open the visual sequence](flows/F08-file-sources.png)

| From | Action | To |
| --- | --- | --- |
| [06 Add items](screens/06-add-items.png) | Files | [S09 Files source](states/S09-file-picker.png) |
| [S09 Files source](states/S09-file-picker.png) | Review the selected file | [S44 Review file](states/S44-files-review.png) |
| [S44 Review file](states/S44-files-review.png) | Import sample items | [S43 One item saved](states/S43-one-saved.png) |

## F09 · Write a private note

Opening the saved row edits the existing note. Locking clears an unsaved draft.

[Open the visual sequence](flows/F09-note.png)

| From | Action | To |
| --- | --- | --- |
| [06 Add items](screens/06-add-items.png) | Write a note | [12 Private note](screens/12-private-note.png) |
| [12 Private note](screens/12-private-note.png) | Enter sample text | [S13 Note draft](states/S13-note-filled.png) |
| [S13 Note draft](states/S13-note-filled.png) | Save | [S14 Note saved](states/S14-note-saved.png) |
| [S14 Note saved](states/S14-note-saved.png) | View files and scroll to Notes | [S38 Library with a note](states/S38-files-with-note.png) |

## F10 · Browse and search

A query with no results shows S20. The viewer follows the current result list. Item details are available to the owner.

[Open the visual sequence](flows/F10-browse.png)

| From | Action | To |
| --- | --- | --- |
| [13 Files](screens/13-files.png) | Search | [15 Search](screens/15-search.png) |
| [15 Search](screens/15-search.png) | Choose Coast | [S19 Search results](states/S19-search-results.png) |
| [S19 Search results](states/S19-search-results.png) | Open a result | [16 Viewer](screens/16-viewer.png) |
| [16 Viewer](screens/16-viewer.png) | Item details | [17 Item details](screens/17-item-details.png) |

## F11 · Edit a photo

The viewer reflects the saved transform. Reset cancels the pending adjustments in the editor.

[Open the visual sequence](flows/F11-edit.png)

| From | Action | To |
| --- | --- | --- |
| [16 Viewer](screens/16-viewer.png) | Edit | [18 Edit image](screens/18-edit-image.png) |
| [18 Edit image](screens/18-edit-image.png) | Rotate | [S23 Rotated image](states/S23-rotated.png) |
| [S23 Rotated image](states/S23-rotated.png) | Save changes | [S45 Edited photo](states/S45-saved-edit.png) |

## F12 · Organize files

Folders belong to the open vault. 14 opens the folder grid, S18 starts a new folder, and S41 shows Select all.

[Open the visual sequence](flows/F12-organize.png)

| From | Action | To |
| --- | --- | --- |
| [13 Files](screens/13-files.png) | Select | [S24 Select mode](states/S24-unselected.png) |
| [S24 Select mode](states/S24-unselected.png) | Choose two items | [19 Select items](screens/19-select-items.png) |
| [19 Select items](screens/19-select-items.png) | Move to folder | [S25 Move to folder](states/S25-move-items.png) |
| [S25 Move to folder](states/S25-move-items.png) | Pick a destination | [S49 Files moved](states/S49-moved-files.png) |

## F13 · Create a shared link

Review a fixed set. Location and export are off initially. S26 shows both enabled. Future files remain private.

[Open the visual sequence](flows/F13-share.png)

| From | Action | To |
| --- | --- | --- |
| [13 Files](screens/13-files.png) | Select and choose items | [19 Select items](screens/19-select-items.png) |
| [19 Select items](screens/19-select-items.png) | Share selection | [20 Share files](screens/20-share-files.png) |
| [20 Share files](screens/20-share-files.png) | Preview shared files | [21 Shared preview](screens/21-shared-preview.png) |
| [21 Shared preview](screens/21-shared-preview.png) | Create sample link | [22 Shared links](screens/22-shared-links.png) |

## F14 · Manage link access

The active link shows its current settings. With no outgoing links, show S27. A new link begins at selection.

[Open the visual sequence](flows/F14-permissions.png)

| From | Action | To |
| --- | --- | --- |
| [24 Vault settings](screens/24-vault-settings.png) | Shared files | [22 Shared links](screens/22-shared-links.png) |
| [22 Shared links](screens/22-shared-links.png) | Permissions | [S36 Edit link](states/S36-edit-link.png) |
| [S36 Edit link](states/S36-edit-link.png) | Change expiry and preview | [S37 Review link changes](states/S37-save-link.png) |
| [S37 Review link changes](states/S37-save-link.png) | Save sample changes | [S48 Link updated](states/S48-link-updated.png) |

## F15 · Revoke a link

Confirmation warns about saved copies. Cancel returns to the active link.

[Open the visual sequence](flows/F15-revoke.png)

| From | Action | To |
| --- | --- | --- |
| [22 Shared links](screens/22-shared-links.png) | Revoke | [S28 Confirm revocation](states/S28-confirm-revoke.png) |
| [S28 Confirm revocation](states/S28-confirm-revoke.png) | Revoke access | [S29 Link revoked](states/S29-revoked.png) |

## F16 · Open a received invitation

Only the invited files are visible. Closing the invitation returns to the locked screen.

[Open the visual sequence](flows/F16-receive.png)

| From | Action | To |
| --- | --- | --- |
| [29 Unlock](screens/29-unlock.png) | Open invitation | [23 Open invitation](screens/23-open-invitation.png) |
| [23 Open invitation](screens/23-open-invitation.png) | Tap a file | [S30 Invitation viewer](states/S30-received-viewer.png) |
| [S30 Invitation viewer](states/S30-received-viewer.png) | Back to preview | [23 Open invitation](screens/23-open-invitation.png) |
| [23 Open invitation](screens/23-open-invitation.png) | Close shared files | [29 Unlock](screens/29-unlock.png) |

## F17 · Privacy and locking

S31 is an explanation only. The change-pattern entry on 24 uses 02 and S02. Saved recovery words use S07.

[Open the visual sequence](flows/F17-privacy.png)

| From | Action | To |
| --- | --- | --- |
| [13 Files](screens/13-files.png) | Settings | [24 Vault settings](screens/24-vault-settings.png) |
| [24 Vault settings](screens/24-vault-settings.png) | Privacy and locking | [25 Privacy and locking](screens/25-privacy.png) |
| [25 Privacy and locking](screens/25-privacy.png) | Change privacy options | [S32 Privacy options](states/S32-privacy-options.png) |
| [S32 Privacy options](states/S32-privacy-options.png) | Done | [24 Vault settings](screens/24-vault-settings.png) |

## F18 · Manage backup

The same backup page is accessible from Settings. S35 previews an archive. Recover with words opens 31.

[Open the visual sequence](flows/F18-backup.png)

| From | Action | To |
| --- | --- | --- |
| [24 Vault settings](screens/24-vault-settings.png) | Vault storage | [26 Vault storage](screens/26-storage.png) |
| [26 Vault storage](screens/26-storage.png) | Backup settings | [27 Backup and restore](screens/27-backup-restore.png) |
| [27 Backup and restore](screens/27-backup-restore.png) | Enable backup | [S33 Backup enabled](states/S33-backup-on.png) |
| [S33 Backup enabled](states/S33-backup-on.png) | Preview paused backup | [S34 Backup paused](states/S34-backup-paused.png) |
| [S34 Backup paused](states/S34-backup-paused.png) | Resume backup | [S33 Backup enabled](states/S33-backup-on.png) |

## F19 · Pair a device

Sync this vault also opens pairing directly from Settings. Cancel returns to the initiating screen. Pairing is simulated.

[Open the visual sequence](flows/F19-sync.png)

| From | Action | To |
| --- | --- | --- |
| [24 Vault settings](screens/24-vault-settings.png) | Backup and restore | [27 Backup and restore](screens/27-backup-restore.png) |
| [27 Backup and restore](screens/27-backup-restore.png) | Add another device | [28 Sync this vault](screens/28-sync.png) |
| [28 Sync this vault](screens/28-sync.png) | Confirm the matching sample code | [S50 Device added](states/S50-device-added.png) |

## F20 · Mark favorites

The control toggles per item. The toast uses a small inverted heart-eye face.

[Open the visual sequence](flows/F20-favorites.png)

| From | Action | To |
| --- | --- | --- |
| [13 Files](screens/13-files.png) | Open a file | [S46 Unsaved favorite](states/S46-not-favorited.png) |
| [S46 Unsaved favorite](states/S46-not-favorited.png) | Favorite an unsaved file | [S21 Favorite saved](states/S21-favorite-alert.png) |
| [S21 Favorite saved](states/S21-favorite-alert.png) | Back | [13 Files](screens/13-files.png) |
| [13 Files](screens/13-files.png) | Choose Favorites | [S47 Updated favorites](states/S47-favorites-updated.png) |

## F21 · Browse folders

Use the plus button on 14 to start a new folder. The viewer is scoped to the current folder.

[Open the visual sequence](flows/F21-folders.png)

| From | Action | To |
| --- | --- | --- |
| [13 Files](screens/13-files.png) | Folders | [14 Folders](screens/14-folders.png) |
| [14 Folders](screens/14-folders.png) | Open At sea | [S17 Open folder](states/S17-folder-open.png) |

