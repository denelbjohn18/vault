# Before distributing Vault

Working checklist for the publisher. Independent legal review is pending.

## Publisher decisions

- The publisher is an independent developer in India. Use the name in the current [privacy notice](privacy.md) and [terms](terms.md). The intended audience is adults aged 18 and over worldwide. The product is free with no subscriptions or paid features. The app does not collect dates of birth or verify ages.
- The draft keeps Indian law and leaves the court unspecified. Confirm this change for each intended market. The policies take effect on first sharing. Enter the actual date then and specify how to communicate future changes.
- The publisher personally handles requests and complaints through **vault@denelbjohn.in**. A test message arrived. Acknowledge receipt within seven calendar days and track resolution separately. Forwarding is inbound only. Verify the public reply identity without disclosing the developer’s personal address. Routine support correspondence is scheduled for deletion 90 days after resolution, subject to applicable retention duties. Resolve the [open publication questions](publication-review.md) before sharing.
- Welcome links directly to **Privacy and deletion** and **Terms and conditions**. Settings offers **Privacy and deletion → View terms**. The app reads the privacy notice, terms, code license, branding policy, Vault attribution and third-party notices from the bundle. Rebuild after every edit to these files.

## App privacy answers to verify

The working answer is **Data Not Collected**, subject to review of the exact distribution build. [Apple’s App Privacy guidance](https://developer.apple.com/app-store/app-privacy-details/) focuses on data the developer or a partner can access off device. The [privacy manifest](../../Vault/PrivacyInfo.xcprivacy) and [package check](../../scripts/check-release.py) are supporting evidence. Neither establishes runtime behavior.

| Area | Current behavior | What to verify |
| --- | --- | --- |
| Photos, video, sound and files | The system picker supplies selected items. Camera and optional microphone capture stay local. Original metadata can survive import. | Confirm the purpose strings and that microphone access is requested only for a recording with sound. Check the signed app with downloaded fixtures. |
| Patterns, recovery and preferences | An installation value stays in the device-only Keychain. Recovery copy is local and expires after one minute. Preferences and retry delays stay local. | Test the clipboard across lock, regeneration and expiry. Review user defaults, user-selected folder timestamps and on-device import space checks against the [required API reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons?language=objc), currently CA92.1, 3B52.1 and E174.1 respectively. |
| Files destinations | An encrypted backup or plaintext export goes where the user chooses. A provider can synchronize it. | Verify local destinations, cancellation and interrupted cleanup. Document any new service receiving files or metadata. |
| Tracking and diagnostics | No ads, developer analytics, tracking domains or crash-reporting SDK are present. Device diagnostics depend on system settings. | Repeat dependency, entitlement and traffic checks after any SDK or networking change. |
| Support | A person can email the published address separately. Vault has no in-app submission flow. The mailbox receives the sender address and message. | Verify handling by the forwarding service and mailbox. Revisit email address, support content and diagnostics disclosures before adding any in-app contact form or automated logs. |

### Support correspondence

Keep requests out of public issues. Never request unlock patterns, recovery words, backups, private media or complete device logs. For a deletion request, distinguish correspondence held by the publisher from vaults and exports held by the user. The publisher cannot remotely erase those files. Track resolution dates, review the inbox, sent mail, attachments and deleted items, and verify the 90-day deletion process with a synthetic case. Check provider retention and any exceptions with the reviewer before making a public commitment. Vault itself cannot enforce mailbox deletion.

## Checking the text in a build

While the documents are in review, the package checker reports a preview warning. Keep the planned sharing date open until it is known. Before first sharing, finish the independent review, replace the date line in both approved documents with `**Effective date:** YYYY-MM-DD` using the actual date, and rebuild from the same revision.

Run `python3 -B scripts/check-release.py --require-final-disclosures /path/to/Vault.xcarchive` on the new archive. Both preview and final checks compare bundled documents and licenses with their sources and check the agreed publisher, age statement, contact and support provider addresses. The final check also rejects draft markers and requires identical calendar dates in the specified format. Run `python3 -B scripts/test_release.py` for the regression tests. These checks cannot verify legal approval, the public policy URL or operation of the mailbox. Complete the [private support drills](publication-review.md#operational-checks) separately.

## Before release

- [ ] Confirm who owns the code, designs, samples and name. Check for conflicting app names and trademarks in intended markets. Obtain necessary permissions from contributors and review [third-party notices](notices.md).
- [x] Apply [Apache 2.0](../../LICENSE) to the original code, document [reserved branding](../../BRANDING.md) and identify third-party licenses.
- [ ] Approve the final publisher information, territories, audience and effective date. Review [privacy and deletion](privacy.md) and [preview terms](terms.md) for applicable privacy and consumer laws. Check how these disclosures interact with [Apple’s standard or custom license agreement](https://developer.apple.com/help/app-store-connect/manage-app-information/provide-a-custom-license-agreement/).
- [ ] Verify the approved copies at [privacy](https://denelbjohn.in/privacy) and [terms](https://denelbjohn.in/terms) against the bundled text. Confirm the links inside the app and add the privacy URL in App Store Connect. Check [Apple’s privacy rules](https://developer.apple.com/app-store/review/guidelines/#privacy).
- [ ] Match the answers above to the actual distribution build. Confirm the support reply and deletion workflow. Record the release commit and date of review.
- [ ] Complete [Apple’s encryption export assessment](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) before distribution. Document the use of CryptoKit and CommonCrypto to protect local files and portable backups. Confirm classification, territories and any documentation required before declaring an exemption.
- [ ] Show recovery and loss warnings before setup and export. Test deletion, device loss, interrupted restore and upgrades. Arrange an independent security review before recommending personal media. See [release testing](../release.md).
