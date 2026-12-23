# Family and commercial configurations

**Ship Family first.** All privacy and organization features are available to every family member. Installation never confers access to a relative’s media. No ad identifiers, support backend, analytics SDK, entitlement check or subscription service is necessary to unlock, recover or export. The public repository contains plans and mockups only.

## Decisions that differ from the reference

| Area | Published reference | Recommended family behavior |
| --- | --- | --- |
| Data and billing | Free quotas and paid entitlements | Unlimited local vaults and imports subject to capacity. No gate on inviting others. |
| Storage | Optimization and encrypted iCloud backup on by default | Original quality and backup off until explicitly chosen. Show a local-only warning and offer a verified archive. |
| Privacy | Analytics, crash diagnostics and attribution start enabled | Omit third-party diagnostics. Local health checks show coarse errors. Permit a reviewed, explicit export with no filenames or identifiers. |
| Invitation | Signed bearer link to a whole vault | Default to a curated selection and named person. Make the whole-vault link and future updates explicit choices. |
| Appearance | Seven utility icons and a dark gallery option | Seven related illustrations, adaptive light and dark palettes, accessible grid input and one unlocked workspace. |
| Recovery | Nine words or a validated custom phrase | Preserve both, require a verification exercise before relying on a backup and support offline archive restore. |
| Data layout | Vendor format is private | Versioned format with per-resource keys, independently verified streaming reads and a migration reader. |

I recommend scheduling V071 and V072 during M3, followed by V073 and V074 during M5. These four proposals go beyond the reference scope. Include them in the family pilot if time permits. Delay the pilot for irreplaceable data until portable recovery and a full restore pass.

## Optional commercial parity track

Implement this track only in a separate distribution configuration. Every input is a synthetic test value in the development environment. Do not use another company's product IDs, API credentials, pricing copy or remote services.

- **C01 / Entitlements.** Define a StoreKit 2 catalog for weekly, monthly, annual, lifetime and supported family plans. Include promotional offers, trial eligibility, a purchase review, Restore Purchases and subscription management. Verify signed transactions and handle revocation and offline entitlement caching. Use [StoreKit testing](https://developer.apple.com/documentation/storekit/testing-in-app-purchases-in-xcode).
- **C02 / Quotas.** Model the [listed free plan](https://apps.apple.com/us/app/photo-vault-vaultaire/id6758529311) of three vaults, 100 photo and ten video imports per install. Free includes encrypted backup, decoys and accepting a share. Test the last available import and partial batches. Enforce premium creation only for extra capacity, multi-device sync, duress, outgoing shares and icon options. Never delete files, hide owned content or block export on a downgrade.
- **C03 / Subscription changes.** Test renewal, refund, pending purchases, family eligibility and trial-end reminders with permission. Give active outgoing shares the [documented 16-day grace interval](https://vaultaire.app/features/secure-sharing/) after the plan ends, then suspend publication. Test recovery and resubscription. A reminder never mentions media on the lock screen.
- **C04 / Feedback.** Offer an optional rating prompt and encrypted draft, then an explicit send step with optional reply address. If a service is warranted, choose an owned Cloudflare Worker in front of D1. Document retention, rate limiting, abuse handling and deletion. Never receive vault files, credentials, share URLs or raw paths.
- **C05 / Measurement.** If needed later, test opt-in PostHog events and Apple AdServices separately from the core product. Use a strict list of non-sensitive event names and test total silence when disabled. Assess crash data, prompts and attribution separately. No measurement is needed for the private edition. The [reference privacy policy](https://vaultaire.app/privacy/) describes a broader collection model.

The storefront, sales website and paid advertisements are outside the requested native app. No external account setup, billing, analytics project, notification or public app release is part of this planning deliverable.
