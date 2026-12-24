"""Offline regression checks for the development profile policy. No keychain or device access."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
from runpy import run_path
import unittest

check_identity = run_path(str(Path(__file__).with_name("check-release.py")))["check_development_identity"]


class DevelopmentIdentityTests(unittest.TestCase):
    def setUp(self):
        self.entitlements = {
            "application-identifier": "TEST.com.denelbjohn18.Vault",
            "com.apple.developer.team-identifier": "TEST",
            "get-task-allow": True,
        }
        self.profile = {
            "TeamIdentifier": ["TEST"],
            "Entitlements": self.entitlements.copy(),
            "ExpirationDate": datetime.now(timezone.utc) + timedelta(days=1),
            "DeveloperCertificates": [b"previous", b"current"],
        }

    def test_allowed_signer_can_be_any_member(self):
        check_identity(self.entitlements, self.profile, b"current")

    def test_consistent_but_unrelated_bundle_is_rejected(self):
        self.entitlements["application-identifier"] = "TEST.other.app"
        self.profile["Entitlements"] = self.entitlements.copy()
        with self.assertRaisesRegex(SystemExit, "identity"):
            check_identity(self.entitlements, self.profile, b"current")

    def test_unlisted_signer_is_rejected(self):
        with self.assertRaisesRegex(SystemExit, "certificate"):
            check_identity(self.entitlements, self.profile, b"unknown")

    def test_expired_profile_is_rejected(self):
        self.profile["ExpirationDate"] -= timedelta(days=2)
        with self.assertRaisesRegex(SystemExit, "expired"):
            check_identity(self.entitlements, self.profile, b"current")


if __name__ == "__main__":
    unittest.main()
