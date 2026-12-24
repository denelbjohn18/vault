"""Check a local Vault release archive. No upload, signing or device access."""
import argparse
from datetime import datetime, timezone
from pathlib import Path
import plistlib
import subprocess


def require(condition, message):
    if not condition:
        raise SystemExit(f"Release check failed: {message}")


def plist(path):
    with path.open("rb") as file:
        return plistlib.load(file)


def check_development_signature(app, bundle_id):
    # Print no personal team, device or certificate identifiers.
    subprocess.run(["codesign", "--verify", "--strict", "--deep", app], check=True)
    signed = plistlib.loads(subprocess.check_output(
        ["codesign", "--display", "--xml", "--entitlements", "-", app], stderr=subprocess.DEVNULL))
    require(set(signed) == {"application-identifier", "com.apple.developer.team-identifier", "get-task-allow"},
            "review the development app's signed entitlements")
    team = signed["com.apple.developer.team-identifier"]
    require(signed["application-identifier"] == f"{team}.{bundle_id}" and signed["get-task-allow"] is True,
            "unexpected development app identity or debug entitlement")
    profile = plistlib.loads(subprocess.check_output(
        ["security", "cms", "-D", "-i", app / "embedded.mobileprovision"]))
    require(team in profile["TeamIdentifier"] and
            profile["Entitlements"]["application-identifier"] == signed["application-identifier"] and
            profile["Entitlements"].get("get-task-allow") is True,
            "embedded profile does not match the development app")
    require(profile["ExpirationDate"].replace(tzinfo=timezone.utc) > datetime.now(timezone.utc),
            "expired development profile")
    print("Local development signature, app identity, profile and entitlements verified. Not a distribution signature.")


def check(archive, development_signed=False):
    root = Path(__file__).resolve().parents[1]
    app = archive / "Products/Applications/Vault.app"
    require(app.is_dir(), "expected a Vault .xcarchive")
    info = plist(app / "Info.plist")
    require(info.get("CFBundleSupportedPlatforms") == ["iPhoneOS"], "expected an iOS device build")
    for key in ("NSCameraUsageDescription", "NSMicrophoneUsageDescription"):
        require(info.get(key, "").strip(), f"missing {key}")
    for key in ("NSPhotoLibraryUsageDescription", "NSPhotoLibraryAddUsageDescription",
                "NSLocalNetworkUsageDescription", "UIBackgroundModes", "UIFileSharingEnabled",
                "LSSupportsOpeningDocumentsInPlace", "NSBonjourServices"):
        require(not info.get(key), f"review changed app capabilities for {key}")

    types = info.get("UTExportedTypeDeclarations", [])
    require(any(entry.get("UTTypeIdentifier") == "com.denelbjohn18.vault.backup" and
                "vaultbackup" in entry.get("UTTypeTagSpecification", {}).get("public.filename-extension", [])
                for entry in types), "backup file registration is missing")
    notice = app / "privacy.md"
    require(notice.is_file() and notice.read_bytes() == (root / "docs/legal/privacy.md").read_bytes(),
            "bundled privacy notice is missing or differs from the repository")
    privacy = plist(app / "PrivacyInfo.xcprivacy")
    require(privacy == plist(root / "Vault/PrivacyInfo.xcprivacy"), "unexpected privacy manifest")
    require(privacy.get("NSPrivacyTracking") is False and privacy.get("NSPrivacyCollectedDataTypes") == []
            and privacy.get("NSPrivacyTrackingDomains") == [], "review the offline privacy declarations")

    reasons = {entry["NSPrivacyAccessedAPIType"]: entry["NSPrivacyAccessedAPITypeReasons"]
               for entry in privacy["NSPrivacyAccessedAPITypes"]}
    require(reasons == {"NSPrivacyAccessedAPICategoryFileTimestamp": ["3B52.1"],
                        "NSPrivacyAccessedAPICategoryUserDefaults": ["CA92.1"]},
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
        require(not path.name.startswith("VaultTest") and
                path.suffix.lower() not in (".vaultbackup", ".xctest", ".xcresult", ".p8", ".p12"),
                "test data, archive or private signing material in the app bundle")

    executable = app / info["CFBundleExecutable"]
    linked = subprocess.check_output(["xcrun", "otool", "-L", executable])
    for framework in (b"CloudKit", b"StoreKit", b"AdSupport", b"AppTrackingTransparency"):
        require(framework + b".framework/" not in linked, f"unexpected direct link to {framework.decode()}")
    strings = subprocess.check_output(["xcrun", "strings", executable])
    for marker in (b"VAULT_UI_TEST_ID", b"VAULT_DEVICE_TRANSFER", b"VAULT_FILES_REHEARSAL",
                   b"VAULT_UPGRADE_REHEARSAL", b"VAULT_IDLE_REHEARSAL", b"VaultTestOutbound", b"VaultTestSound"):
        require(marker not in strings, "test controls in app executable")
    if development_signed:
        check_development_signature(app, info["CFBundleIdentifier"])
    print("Offline bundle checks passed. Runtime traffic and independent review are separate checks.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--development-signed", action="store_true",
                        help="also validate an existing local Apple Development signature and embedded profile")
    args = parser.parse_args()
    check(args.archive, args.development_signed)
