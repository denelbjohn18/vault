"""Offline checks for the development profile and bundled disclosures. No keychain or device access."""
from datetime import datetime, timedelta, timezone
from pathlib import Path
from runpy import run_path
from tempfile import TemporaryDirectory
import unittest

checks = run_path(str(Path(__file__).with_name("check-release.py")))
check_identity = checks["check_development_identity"]
disclosure_status = checks["disclosure_status"]
check_disclosure_content = checks["check_disclosure_content"]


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


class ExecutableTests(unittest.TestCase):
    def test_rehearsal_markers_in_binary_data(self):
        with TemporaryDirectory() as work:
            binary = Path(work) / "Vault"
            binary.write_bytes(b"\x00Vault\x00\xff")
            checks["check_test_controls"](binary)
            for marker in (b"VAULT_SCALE_REHEARSAL", b"VAULT_UI_TEST_ID", b"VaultTestSound"):
                binary.write_bytes(b"\xff\x00" + marker + b"\x00")
                with self.subTest(marker=marker), self.assertRaisesRegex(SystemExit, "test controls"):
                    checks["check_test_controls"](binary)


class DisclosureTests(unittest.TestCase):
    notice = "**Effective date:** 2026-01-05\n\nContact vault@denelbjohn.in"

    def test_matching_dated_notices_allow_ordinary_draft_references(self):
        self.assertIsNone(disclosure_status(self.notice + "\nCamera drafts expire.", self.notice))

    def test_editor_notes_or_draft_text_block_sharing(self):
        for marker in ("[Insert the date]", "**Draft for the offline development preview.**",
                       "Independent legal review is pending.", "The current app is a development preview."):
            with self.subTest(marker=marker):
                self.assertIn("draft", disclosure_status(self.notice, self.notice + "\n" + marker))

    def test_missing_invalid_duplicate_or_different_dates(self):
        for other in ("", self.notice.replace("01-05", "02-30"), self.notice + "\n" + self.notice,
                      self.notice.replace("01-05", "01-06")):
            with self.subTest(other=other):
                self.assertIn("date", disclosure_status(self.notice, other))

    def test_both_dates_must_use_the_calendar_template(self):
        for value in ("20260105", "2026-W02-1", "2026-01-05T00:00"):
            other = self.notice.replace("2026-01-05", value)
            with self.subTest(value=value):
                self.assertIn("YYYY-MM-DD", disclosure_status(other, other))

    def test_both_bundled_documents_keep_the_approved_details(self):
        legal = Path(__file__).resolve().parents[1] / "docs/legal"
        documents = [(legal / name).read_text(encoding="utf-8") for name in ("privacy.md", "terms.md")]
        check_disclosure_content(*documents)
        for index in range(2):
            for field, replacement, error in (
                ("vault@denelbjohn.in", "other-vault@denelbjohn.in", "contact"),
                ("vault@denelbjohn.in", "vault@denelbjohn.in.example", "contact"),
                ("Denel B John", "", "publisher"), ("18 and over", "", "age"),
            ):
                changed = documents.copy()
                changed[index] = changed[index].replace(field, replacement)
                with self.subTest(index=index, replacement=replacement, error=error):
                    with self.assertRaisesRegex(SystemExit, error):
                        check_disclosure_content(*changed)
        for host in ("improvmx.com", "policies.google.com"):
            with self.subTest(host=host), self.assertRaisesRegex(SystemExit, "provider"):
                check_disclosure_content(documents[0].replace(host, "example.org"), documents[1])


if __name__ == "__main__":
    unittest.main()
