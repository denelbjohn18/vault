# Before distributing Vault

Working checklist for the publisher. This is not a legal sign-off.

- [ ] Confirm who owns the code, designs, samples and name. Check for conflicting app names and trademarks in intended markets. Obtain necessary permissions from contributors and review [third-party notices](notices.md).
- [x] Apply [Apache 2.0](../../LICENSE) to the original code, document [reserved branding](../../BRANDING.md) and identify third-party licenses.
- [ ] Name the publisher, distribution countries, intended ages, contact and effective date. Review [privacy and deletion](privacy.md) and [preview terms](terms.md) for applicable privacy and consumer laws. Include a private route for requests. Check how these disclosures interact with [Apple’s standard or custom license agreement](https://developer.apple.com/help/app-store-connect/manage-app-information/provide-a-custom-license-agreement/).
- [ ] Publish the approved privacy policy at a stable public URL. Link it inside the app and in App Store Connect. Check [Apple’s privacy rules](https://developer.apple.com/app-store/review/guidelines/#privacy).
- [ ] For [App Privacy](https://developer.apple.com/app-store/app-privacy-details/), the current candidate is **Data Not Collected**. Confirm using the signed release build, its dependencies, support flow, diagnostic handling and actual network traffic. Revisit upon any change. Check the [privacy manifest](../../Vault/PrivacyInfo.xcprivacy) and required-reason API declarations separately.
- [ ] Complete [Apple’s encryption export assessment](https://developer.apple.com/help/app-store-connect/manage-app-information/overview-of-export-compliance/) before distribution. Document the use of CryptoKit and CommonCrypto to protect local files and portable backups. Confirm classification, territories and any documentation required before declaring an exemption.
- [ ] Show recovery and loss warnings before setup and export. Test deletion, device loss, interrupted restore and upgrades. Arrange an independent security review before recommending personal media. See [release testing](../release.md).
