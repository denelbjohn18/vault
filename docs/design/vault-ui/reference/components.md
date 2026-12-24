# Vault interface reference

Use [tokens.json](tokens.json) for baseline values. The phone in the tour measures 390 × 844 logical points. Divide pixel coordinates in exported images by the export scale. The tour’s rail, arrows and outer frame belong to the preview. Let the OS draw the status and home indicators and use its safe areas on other devices.

## Layout and type

- Start with 16 pt side margins, leaving 358 pt of content. The top bar begins 10 pt below the 43 pt status area. Keep the main content scrollable. Use flexible space to place bottom actions 40 pt above the reference phone’s lower edge.
- Setup, pattern access and recovery use the warmer gray canvas. The library and settings use the cooler canvas. Cards and unselected choices are white.
- Use DM Sans for controls and most text. The lowercase **vault.** wordmark uses Plus Jakarta Sans ExtraBold. Large setup prompts use Manrope Medium with ExtraBold emphasis. Preserve these roles while supporting larger text.
- Group controls with 8 pt gaps. Use 16 pt between groups. Rows in a panel have 2 pt gaps and 7 pt corners, clipped by a 22 pt outer radius.

## Controls and behavior

| Surface | What to build |
| --- | --- |
| Actions | Center dark pills with white labels. Welcome and backup choice use a narrower primary action. Secondary pills are white with a subtle shadow. Show disabled buttons at 35% opacity. |
| Selection | Backup choices are mutually exclusive. The selected option or filter has a near-black fill and white label. Show a checkmark on selected media. Switches move the thumb to the right and turn blue when on. |
| Pattern | Use a 5 × 5 pad. In the tour, the eighth unique dot enables submission. Retracing to the previous dot undoes the last step. Hiding the trail suppresses the line and highlighted dots. |
| Navigation | Float Files, Folders and Settings over a translucent white bar. Files adds a centered plus above it. Reserve 170 pt below Files content and 126 pt in other tab roots. Hide the bar for nested destinations and folder picking. |
| Library | Use square thumbnails in three columns and folder covers in two columns. Support swiping in the viewer. Outline the current filmstrip thumbnail. |
| Feedback | Show a dark toast for 2.4 seconds with a white face and text. Pair each expression with a clear label or message. Hide decorative mascot artwork from screen readers. |

## Squirrel placement

Use the shield icon and the approved black-and-white squirrel. Fit the complete vector inside each box without stretching or cropping. Preserve the seated body, curled tail and paws. Vary the face, ears and head angle.

| Location | Treatment |
| --- | --- |
| Welcome | Center the branch and key in a 327 pt tall box. Keep the original curious face. |
| Scenes | Use a 162 pt tall box by default. Use 85 pt for saving recovery words, 136 pt inside the camera tile, 116 pt for Privacy and 206 pt for the empty vault. |
| Small faces | Place a 40 pt wide face beside titles, a 44 pt face in the pattern bar and a 28 pt inverted face in toasts. |
| Privacy | Close the eyes after the first dot. Return to Curious when cleared. Use Unsure for a mismatch. Keep the key and closed eyes on recovery. |
| Files | Use Excited for the empty first vault, Happy with an acorn after saving, and the X eye when import pauses. Search changes from Searching to Happy for matches or Focused for no results. |
| Connections | Use Looking up when backup is off, Proud when enabled and the X eye when paused. Pair two greeting squirrels for device sync. Use the heart eye for Favorites and the receiving squirrel in shared files. |

With motion enabled, blink every five seconds. Lift the squirrel 12 pt on a successful save and settle it in 550 ms. The toast face hops over 500 ms. The search face tilts 10 degrees counterclockwise and returns over 550 ms. With Reduce Motion enabled, show the resting poses directly. With Reduce Transparency enabled, make the dock opaque.
