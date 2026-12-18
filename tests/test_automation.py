"""Offline safety checks for release automation. Uses the same packages as apple_signing.py."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch, Mock

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / ".github" / "scripts"))
import apple_signing as signing


class ReleaseTests(unittest.TestCase):
    def test_apple_outage_does_not_trigger_certificate_rotation(self):
        with tempfile.TemporaryDirectory() as tmp:
            (Path(tmp) / "cert.json").write_text('{"id":"mine"}')
            with (patch.dict(os.environ, CERT_CACHE=tmp, P12_PASSWORD="abc", ASC_KEY_P8="dummy"),
                  patch.object(signing, "token", return_value="dummy"),
                  patch.object(signing.requests, "get", return_value=Mock(status_code=503)),
                  patch.object(signing, "call") as call):
                with self.assertRaises(SystemExit):
                    signing.main(tmp)
                call.assert_not_called()

    def test_only_matching_profile_is_replaced(self):
        with patch.object(signing, "call") as call:
            call.return_value = {"data": [
                {"id": "1", "attributes": {"name": "CI app.widgets"}},
                {"id": "2", "attributes": {"name": "CI app"}},
            ]}
            signing.remove_old_profile("CI app")
            self.assertEqual([c.args for c in call.call_args_list if c.args[0] == "DELETE"],
                             [("DELETE", "/profiles/2")])

    def test_language_order_and_missing_english(self):
        with tempfile.TemporaryDirectory() as tmp:
            folder = Path(tmp)
            (folder / "l10n").mkdir()
            (folder / "public").mkdir()
            page = folder / "public/index.html"
            for lang in ("fr", "it", "es"):
                (folder / f"l10n/{lang}.json").write_text(json.dumps({"Hallo": lang}))
            def generate():
                return subprocess.run([sys.executable, ROOT / "site/l10n/apply.py"], cwd=tmp, capture_output=True)
            page.write_text('<p data-en="Hi" id="hi" data-de="Hallo">Hallo</p>')
            self.assertEqual(generate().returncode, 0)
            self.assertIn('data-fr="fr"', page.read_text())
            bad = '<p data-de="Hallo" data-en="">Hallo</p>'
            page.write_text(bad)
            self.assertNotEqual(generate().returncode, 0)
            self.assertEqual(page.read_text(), bad)


if __name__ == "__main__":
    unittest.main()
