"""Offline regression checks for the development profile policy. No keychain or device access."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
from runpy import run_path
import unittest

checks = run_path(str(Path(__file__).with_name("check-release.py")))
check_identity = checks["check_development_identity"]
disclosure_status = checks["disclosure_status"]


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


class DisclosureTests(unittest.TestCase):
    notice = "**Effective date:** 2026-01-05\n\nContact vault@denelbjohn.in"

    def test_matching_dated_notices_allow_ordinary_draft_references(self):
        self.assertIsNone(disclosure_status(self.notice + "\nCamera drafts expire.", self.notice))

    def test_editor_notes_or_draft_text_block_sharing(self):
        for marker in ("[Insert the date]", "**Draft for the offline development preview.**",
                       "Independent legal review is pending."):
            with self.subTest(marker=marker):
                self.assertIn("draft", disclosure_status(self.notice, self.notice + "\n" + marker))

    def test_missing_invalid_duplicate_or_different_dates(self):
        for other in ("", self.notice.replace("01-05", "02-30"), self.notice + "\n" + self.notice,
                      self.notice.replace("01-05", "01-06")):
            with self.subTest(other=other):
                self.assertIn("date", disclosure_status(self.notice, other))

    def test_both_documents_need_the_contact(self):
        no_contact = self.notice.splitlines()[0]
        for pair in ((no_contact, self.notice), (self.notice, no_contact)):
            self.assertIn("contact", disclosure_status(*pair))


if __name__ == "__main__":
    unittest.main()
