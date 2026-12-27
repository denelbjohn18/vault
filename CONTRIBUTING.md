# Contributing to Vault

Thanks for helping make Vault easier to use and more dependable. Small, focused improvements are welcome. Vault is still in development; use sample files and keep important originals elsewhere.

## Start here

- For a normal bug or a suggestion, open a GitHub issue. Describe the problem in plain language and check whether someone has already reported it.
- For a security or privacy concern, follow [SECURITY.md](SECURITY.md) and contact **vault@denelbjohn.in** privately.
- Discuss substantial feature or storage-format changes before implementing them. The [build plan](docs/build-plan.md) and [requirements](docs/backlog.md) explain the current scope.

## Work on a change

1. Fork the repository and create a branch for one change.
2. Open `Vault.xcodeproj` in Xcode, select the Vault scheme and an iPhone or iPad simulator, then press **⌘R**. A Mac is needed to build the native app.
3. Make the smallest complete change that solves the problem. Keep unrelated formatting and generated files out of the pull request.
4. Run the relevant existing tests with **⌘U**. For changes to packaging or disclosures, also run `python3 -B scripts/test_release.py`. Record anything you could not test. A simulator does not replace physical-device testing.
5. Open a pull request explaining the problem, the resulting behavior and how you checked it. For interface changes, include screenshots made with disposable sample data.

Keep credentials, signing profiles, device identifiers, real media, vault files, recovery words and raw device logs out of commits, screenshots and public reports. Do not add analytics, external services or new dependencies without discussing their purpose and privacy impact.

## Permissions and credit

Submit only work you have permission to contribute. Original code intentionally submitted for inclusion is contributed under Apache 2.0, as described in section 5 of [LICENSE](LICENSE), unless explicitly stated otherwise. Credit third-party work and include its license. You keep your copyright; contributing does not transfer ownership.

The [license scope](docs/legal/notices.md) separates code from reserved branding and other non-code material. For artwork, sample media or documentation contributions, state the proposed license or permission in the pull request so it can be agreed before merging. Do not assume that the code license grants use of the Vault name or characters in your own released app; see [BRANDING.md](BRANDING.md).

Be respectful, explain disagreements and keep discussion about the work. The maintainer may request changes or decline a contribution. There is no promised review or release date.
