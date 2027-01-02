"""Linux tests for the shipped recipe photo credit gate."""

import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

import check_photo_credits as credits


class PhotoCreditTests(unittest.TestCase):
    def test_ai_credits_are_allowed_regardless_of_case(self):
        self.assertTrue(credits.allowed_credit(["AI (openai)"]))
        self.assertTrue(credits.allowed_credit(["AI (Gemini)"]))
        self.assertTrue(credits.allowed_credit(["AI (gemini)"]))

    def test_third_party_blank_and_missing_credits_are_rejected(self):
        self.assertFalse(credits.allowed_credit(["Punch / Kimberley Hasselbrink"]))
        self.assertFalse(credits.allowed_credit(["Imbibe Magazine"]))
        self.assertFalse(credits.allowed_credit([""]))
        self.assertFalse(credits.allowed_credit([]))
        self.assertFalse(credits.allowed_credit(None))
        self.assertFalse(credits.allowed_credit(["AI (openai)", "Reddit"]))

    def test_repository_photos_match_the_allowed_credit_inventory(self):
        self.assertEqual(credits.main(), 0)

    def test_a_third_party_file_fails_the_check(self):
        inventory = json.loads(credits.CREDITS.read_text())
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            web = root / "website/assets/recipes"
            native = root / "PourSTL/Assets.xcassets/RecipePhotography/recipe-martini.imageset"
            web.mkdir(parents=True)
            native.mkdir(parents=True)
            (web / "martini.webp").write_bytes(b"not-a-real-photo")
            (native / "photo.jpg").write_bytes(b"not-a-real-photo")
            catalog = root / "website/recipe-catalog.js"
            catalog.write_text('"image": "assets/recipes/martini.webp"\n')
            credits_path = root / "credits.json"
            credits_path.write_text(json.dumps(inventory))
            with mock.patch.object(credits, "ROOT", root), mock.patch.object(credits, "CREDITS", credits_path), mock.patch.object(credits, "WEB", web), mock.patch.object(credits, "NATIVE", root / "PourSTL/Assets.xcassets/RecipePhotography"), mock.patch.object(credits, "LEGACY_WEB", ()):
                self.assertEqual(credits.main(), 1)


if __name__ == "__main__":
    unittest.main()
