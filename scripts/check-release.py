"""Check a local Vault release archive. No upload, signing or device access."""
from pathlib import Path
import plistlib
import subprocess
import sys


def require(condition, message):
    if not condition:
        raise SystemExit(f"Release check failed: {message}")


def plist(path):
    with path.open("rb") as file:
        return plistlib.load(file)


def check(archive):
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
    privacy = plist(app / "PrivacyInfo.xcprivacy")
    require(privacy == plist(root / "Vault/PrivacyInfo.xcprivacy"), "unexpected privacy manifest")
    require(privacy.get("NSPrivacyTracking") is False and privacy.get("NSPrivacyCollectedDataTypes") == []
            and privacy.get("NSPrivacyTrackingDomains") == [], "review the offline privacy declarations")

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
                   b"VAULT_UPGRADE_REHEARSAL", b"VaultTestOutbound", b"VaultTestSound"):
        require(marker not in strings, "test controls in app executable")
    print("Offline bundle checks passed. Signing, runtime traffic and independent review are separate checks.")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 scripts/check-release.py /path/to/Vault.xcarchive")
    check(Path(sys.argv[1]))
