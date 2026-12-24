# Before distributing Vault

Working checklist for the publisher. Independent legal review is pending.

## Publisher decisions

- The plan is to publish as an individual developer in India. The proposed governing law is Indian law and the preferred courts are in Mumbai. Review these choices for each market before including a jurisdiction clause.
- **vault@denelbjohn.in** received a test message. Forwarding currently supports incoming mail only. Check the visible sender before replying, set a support retention period, and assign responsibility for requests.
- The app includes the [privacy and deletion draft](privacy.md) on the welcome screen and in Settings. Each release archive must contain the same text as this repository. The draft still needs the legal name, effective date and final review.

## Before release

- [ ] Confirm who owns the code, designs, samples and name. Check for conflicting app names and trademarks in intended markets. Obtain necessary permissions from contributors and review [third-party notices](notices.md).
- [x] Apply [Apache 2.0](../../LICENSE) to the original code, document [reserved branding](../../BRANDING.md) and identify third-party licenses.
- [ ] Confirm the legal name, distribution countries, intended ages and effective date. Review [privacy and deletion](privacy.md) and [preview terms](terms.md) for applicable privacy and consumer laws. Check how these disclosures interact with [Apple’s standard or custom license agreement](https://developer.apple.com/help/app-store-connect/manage-app-information/provide-a-custom-license-agreement/).
- [ ] Publish the approved privacy policy at a stable public URL. Link it inside the app and in App Store Connect. Check [Apple’s privacy rules](https://developer.apple.com/app-store/review/guidelines/#privacy).
- [ ] For [App Privacy](https://developer.apple.com/app-store/app-privacy-details/), the current candidate is **Data Not Collected**. Confirm using the signed release build, its dependencies, support flow, diagnostic handling and actual network traffic. Revisit upon any change. Review mail sent voluntarily outside the app separately from in-app collection. Check the [privacy manifest](../../Vault/PrivacyInfo.xcprivacy) and [required API reasons](https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons?language=objc). The current entries cover timestamps on user-selected content during folder import (3B52.1) and the app’s own preferences (CA92.1).
- [ ] Complete [Apple’s encryption export assessment](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) before distribution. Document the use of CryptoKit and CommonCrypto to protect local files and portable backups. Confirm classification, territories and any documentation required before declaring an exemption.
- [ ] Show recovery and loss warnings before setup and export. Test deletion, device loss, interrupted restore and upgrades. Arrange an independent security review before recommending personal media. See [release testing](../release.md).
