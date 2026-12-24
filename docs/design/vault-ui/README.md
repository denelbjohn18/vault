# Vault · iPhone UI handoff

Use this folder for the approved squirrel design. Start with the [screen browser](index.html), then follow a path in the [interactive prototype](tour.html). Both open locally. Keep this directory together so the screen browser can find its images.

![Welcome, import complete, files and invitation](reference/overview.png)

## Build references

| Need | Start here |
| --- | --- |
| Screen layout and text | [31 screen PNGs](screens/) and [50 additional states](states/) |
| Navigation and outcomes | [21 user flows](flows.md) with [visual boards](flows/) |
| Screen IDs, state parents, paths, actions and expressions | [manifest.json](manifest.json) |
| Spacing, typography, colors, motion and control states | [Component notes](reference/components.md) and [tokens.json](reference/tokens.json) |
| Editable behavior and styling | [tour.html](tour.html) contains the HTML, CSS, JavaScript and SVG definitions |
| App icon | [Shield SVG](assets/app-icon/shield.svg) and [iOS app icon set](assets/app-icon/AppIcon.appiconset/) |
| Mascot | [Interactive sheet](reference/character-sheet.html), [full bodies](reference/expressions.svg), [faces](reference/faces.svg), [scenes](reference/scenes.png) and [in-app comparison](reference/compare.html) |

## Read the screens

- The phone is 390 × 844 pt. Each 1170 × 2532 PNG is a 3× export. Divide pixel measurements by three. The images include the status area and home indicator for alignment. Use native system chrome and safe areas on device.
- IDs 01–31 follow the tour arrow order. The prototype uses separate numeric route IDs. Use the manifest to translate between them. S01–S50 are alternate states. Each points to its parent screen. Six longer views include a second PNG ending in `-bottom`.
- The in-phone controls determine navigation. The external arrows and screen picker jump between examples. For instance, entering the right pattern opens Files directly. The numbered tour also visits error examples.
- The approved work covers iPhone. The wider review page displays iPhone frames. The earlier iPad layout is a separate concept and has no approved squirrel screens in this pack.

## Use the artwork

The **shield** is the selected app icon. Use the opaque 1024 × 1024 PNG in the asset catalog. Let the system apply its outer mask. The rounded preview illustrates the result.

Use the squirrel with its key and branch on Welcome. Reuse the same seated body, paws and curled tail across the 12 expressions. The mouth, eyes, ear positions and head angle change. Keep the artwork black and white.

- [Full characters](assets/mascot/expressions/) and [close-ups](assets/mascot/faces/) include SVG and transparent 3× PNG files.
- [Scenes](assets/mascot/scenes/) match the larger in-app illustrations. Use the [dark faces](assets/mascot/header/) in headers and the [white faces](assets/mascot/toast/) in dark alerts. Scale them to the control sizes in the component notes.
- [Sample images](assets/samples/) are synthetic fixtures for visual comparisons. [Icons](assets/icons/) include the Phosphor license. [Fonts](assets/fonts/) are the web fonts embedded in the tour, with their licenses. For native rendering, match the listed font families and weights.
- The manifest gives the displayed artwork for each capture. Its flow steps pair a screen ID with the action that moves to the next screen. Sample counts and selections vary across the independent examples.

## Prototype limits

The demo uses temporary in-memory data. Its pattern handling, word list, camera, sharing, cloud backup, transfer and archive interactions illustrate the UI only. The recovery example and all pairing values are fictional. Implement native services separately. The duress explanation performs no action. Use the project’s engineering plan for security and persistence decisions.
