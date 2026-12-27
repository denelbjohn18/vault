"""Check a local Vault release archive. No upload, signing or device access."""
import argparse
from datetime import date, datetime, timezone
from pathlib import Path
import plistlib
import re
import subprocess
from tempfile import TemporaryDirectory


BUNDLE_ID = "com.denelbjohn18.Vault"


def require(condition, message):
    if not condition:
        raise SystemExit(f"Release check failed: {message}")


def plist(path):
    with path.open("rb") as file:
        return plistlib.load(file)


def check_development_identity(signed, profile, signer):
    require(set(signed) == {"application-identifier", "com.apple.developer.team-identifier", "get-task-allow"},
            "review the development app's signed entitlements")
    team = signed["com.apple.developer.team-identifier"]
    require(signed["application-identifier"] == f"{team}.{BUNDLE_ID}" and signed["get-task-allow"] is True,
            "unexpected development app identity or debug entitlement")
    require(team in profile["TeamIdentifier"] and
            profile["Entitlements"]["application-identifier"] == signed["application-identifier"] and
            profile["Entitlements"].get("get-task-allow") is True,
            "embedded profile does not match the development app")
    require(profile["ExpirationDate"].replace(tzinfo=timezone.utc) > datetime.now(timezone.utc),
            "expired development profile")
    require(signer and signer in profile.get("DeveloperCertificates", []),
            "signing certificate is absent from the development profile")


def check_development_signature(app):
    # Do not log personal identifiers or leave certificates in the checkout.
    subprocess.run(["codesign", "--verify", "--strict", "--deep", app], check=True)
    with TemporaryDirectory() as directory:
        prefix = Path(directory) / "cert"
        signed = plistlib.loads(subprocess.check_output(
            ["codesign", "--display", "--xml", "--entitlements", "-", f"--extract-certificates={prefix}", app],
            stderr=subprocess.DEVNULL))
        leaf = Path(directory) / "cert0"
        require(leaf.is_file(), "missing development signing certificate")
        signer = leaf.read_bytes()
    profile = plistlib.loads(subprocess.check_output(
        ["security", "cms", "-D", "-i", app / "embedded.mobileprovision"]))
    check_development_identity(signed, profile, signer)
    print("Development signature, Vault ID, signer membership, expiry and entitlements passed. "
          "Distribution approval and publisher identity require separate review.")


def check_disclosure_content(privacy, terms):
    """Keep approved details in preview and final bundles, even while dates are pending."""
    for name, text in (("privacy", privacy), ("terms", terms)):
        require("Denel B John" in text, f"{name} is missing the publisher")
        require("18 and over" in text, f"{name} is missing the intended age")
        require(re.search(r"(?<![\w.+@-])vault@denelbjohn\.in(?![\w@-]|\.\w)", text),
                f"{name} is missing the privacy contact")
    for provider in ("https://improvmx.com/transparency/privacy-policy/", "https://policies.google.com/privacy"):
        require(f"]({provider})" in privacy, "review the support provider policy addresses")


def disclosure_status(privacy, terms):
    """Check our two release templates. Legal approval is a separate decision."""
    dates = []
    for name, text in (("privacy", privacy), ("terms", terms)):
        markers = ("**draft", "development preview", "[insert ", "review is pending", "pending legal review")
        if any(marker in text.casefold() for marker in markers):
            return f"{name} still contains draft text"
        lines = [line for line in text.splitlines() if line.startswith("**Effective date:**")]
        if len(lines) != 1:
            return f"{name} needs a single effective date"
        value = lines[0].removeprefix("**Effective date:**").strip()
        try:
            parsed = date.fromisoformat(value)
            if parsed.isoformat() != value:
                raise ValueError
        except ValueError:
            return f"{name} needs a calendar date (YYYY-MM-DD)"
        dates.append(parsed)
    if dates[0] != dates[1]:
        return "privacy and terms effective dates differ"
    return None


def check_disclosures(root, app, require_final):
    privacy = root / "docs/legal/privacy.md"
    terms = root / "docs/legal/terms.md"
    for source in (privacy, terms, root / "LICENSE", root / "NOTICE", root / "BRANDING.md",
                   *(root / "Vault").rglob("*-LICENSE.txt")):
        copy = app / source.name
        require(copy.is_file() and copy.read_bytes() == source.read_bytes(),
                f"bundled {source.name} is missing or differs from the repository")
    texts = privacy.read_text(encoding="utf-8"), terms.read_text(encoding="utf-8")
    check_disclosure_content(*texts)
    issue = disclosure_status(*texts)
    if issue:
        require(not require_final, issue)
        print(f"Development preview only. Review before sharing: {issue}.")


def check_test_controls(executable):
    # Mach-O string extraction can skip bytes outside the usual literal sections.
    binary = executable.read_bytes()
    for marker in (b"VAULT_", b"VaultTestOutbound", b"VaultTestSound"):
        require(marker not in binary, "test controls in app executable")


def check(archive, development_signed=False, require_final=False):
    root = Path(__file__).resolve().parents[1]
    app = archive / "Products/Applications/Vault.app"
    require(app.is_dir(), "expected a Vault .xcarchive")
    info = plist(app / "Info.plist")
    require(info.get("CFBundleIdentifier") == BUNDLE_ID, "unexpected Vault bundle identifier")
    require(info.get("CFBundleSupportedPlatforms") == ["iPhoneOS"], "expected an iOS device build")
    for key in ("NSCameraUsageDescription", "NSMicrophoneUsageDescription"):
        require(info.get(key, "").strip(), f"missing {key}")
    for key in ("NSPhotoLibraryUsageDescription", "NSPhotoLibraryAddUsageDescription",
                "NSLocalNetworkUsageDescription", "UIBackgroundModes", "UIFileSharingEnabled",
                "LSSupportsOpeningDocumentsInPlace", "NSBonjourServices", "NSUserTrackingUsageDescription",
                "NSAppTransportSecurity"):
        require(not info.get(key), f"review changed app capabilities for {key}")

    types = info.get("UTExportedTypeDeclarations", [])
    require(any(entry.get("UTTypeIdentifier") == "com.denelbjohn18.vault.backup" and
                "vaultbackup" in entry.get("UTTypeTagSpecification", {}).get("public.filename-extension", [])
                for entry in types), "backup file registration is missing")
    check_disclosures(root, app, require_final)
    privacy = plist(app / "PrivacyInfo.xcprivacy")
    require(privacy == plist(root / "Vault/PrivacyInfo.xcprivacy"), "unexpected privacy manifest")
    require(privacy.get("NSPrivacyTracking") is False and privacy.get("NSPrivacyCollectedDataTypes") == []
            and privacy.get("NSPrivacyTrackingDomains") == [], "review the offline privacy declarations")

    reasons = {entry["NSPrivacyAccessedAPIType"]: entry["NSPrivacyAccessedAPITypeReasons"]
               for entry in privacy["NSPrivacyAccessedAPITypes"]}
    expected = {"NSPrivacyAccessedAPICategoryDiskSpace": ["E174.1"],
                "NSPrivacyAccessedAPICategoryFileTimestamp": ["3B52.1"],
                "NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"]}
    require(len(reasons) == len(privacy["NSPrivacyAccessedAPITypes"]) and reasons == expected,
            "review the purposes of the required-reason APIs")

    word_list = root / "Vault/eff-long-v1.txt"
    require((app / word_list.name).read_bytes() == word_list.read_bytes(), "recovery word list changed")
    require(len(set(word_list.read_text().splitlines())) == 7776, "unexpected recovery word count")
    for font in info.get("UIAppFonts", []):
        require((app / font).is_file(), f"missing bundled font: {font}")

    for index in range(1, 13):
        fixture = f"fixture-{index}.png"
        require((root / "Vault/Originals" / fixture).read_bytes() == (app / fixture).read_bytes(),
                f"archived practice original changed: {fixture}")
    for path in app.rglob("*"):
        require(path.name.casefold() not in {"publication-review.md", "release-checklist.md"},
                "internal publication notes in the app bundle")
        require(not path.name.startswith("VaultTest") and
                path.suffix.lower() not in (".vaultbackup", ".xctest", ".xcresult", ".p8", ".p12"),
                "test data, archive or private signing material in the app bundle")

    executable = app / info["CFBundleExecutable"]
    linked = subprocess.check_output(["xcrun", "otool", "-L", executable])
    for framework in (b"CloudKit", b"StoreKit", b"AdSupport", b"AppTrackingTransparency"):
        require(framework + b".framework/" not in linked, f"unexpected direct link to {framework.decode()}")
    check_test_controls(executable)
    if development_signed:
        check_development_signature(app)
    print("Offline bundle checks passed. Runtime traffic and independent review are separate checks.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--development-signed", action="store_true",
                        help="also validate an existing local Apple Development signature and embedded profile")
    parser.add_argument("--require-final-disclosures", action="store_true",
                        help="reject draft notices, missing contact or inconsistent effective dates")
    args = parser.parse_args()
    check(args.archive, args.development_signed, args.require_final_disclosures)
