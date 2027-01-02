"""Validate the actual photo manifest and admitted artifacts, not synthetic completion."""
import copy
import json
from pathlib import Path
import unittest
import recipe_photography as photos

class RecipePhotographyTests(unittest.TestCase):
    def setUp(self):
        self.recipes=photos.seed_catalog()
        self.approvals=photos.approved()
        self.legacy=photos.old_web(self.recipes)
    def test_exact_manifest_coverage_and_unique_stable_destinations(self):
        manifest=photos.load(photos.MANIFEST)
        rows=manifest["records"]
        self.assertEqual(len(rows),708)
        self.assertEqual(len({r["recipe_id"] for r in rows}),708)
        for field in ("web","native","native_asset"):
            self.assertEqual(len({r["asset_targets"][field] for r in rows}),708)
        self.assertEqual(len({r["original_generation_prompt"] for r in rows}),708)
        self.assertEqual(manifest["approved_count"],len(self.approvals))
        self.assertEqual(manifest["pending_count"],708-len(self.approvals))
    def test_approved_artifacts_and_catalog_mapping(self):
        photos.check_records(self.approvals,self.recipes,self.legacy)
        self.assertIn("bellini",self.approvals)
        self.assertNotIn("martini",self.approvals)
        for recipe in self.recipes:
            if recipe["id"] in self.approvals:
                row=self.approvals[recipe["id"]]
                self.assertEqual(recipe["image"],row["web"]["path"].removeprefix("website/"))
                self.assertIn(row["native_asset"],photos.THEME.read_text())
            elif recipe["id"] not in self.legacy:
                self.assertIsNone(recipe["image"])
        self.assertEqual(len(self.legacy),0)
        self.assertEqual(len(photos.load(photos.LEGACY)["native"]),31)
    def test_tampered_hash_and_mismatched_path_rejected(self):
        for change in ("hash","path"):
            corrupted=copy.deepcopy(self.approvals)
            if change=="hash":
                corrupted["bellini"]["web"]["sha256"]="0"*64
            else:
                corrupted["bellini"]["web"]["path"]="website/assets/recipes/another.webp"
            with self.assertRaises(ValueError):
                photos.check_records(corrupted,self.recipes,self.legacy)
    def test_unique_prompt_preserves_actual_glass_and_available_garnish(self):
        for recipe in self.recipes:
            prompt=photos.prompt_for(recipe)
            self.assertIn(f'Vessel: {recipe["glass"]}',prompt)
            self.assertIn(recipe["name"],prompt)
            for ingredient in recipe["ingredients"]:
                self.assertIn(ingredient["name"],prompt)
            if not recipe["garnish"]:
                self.assertIn("No garnish specified",prompt)
            self.assertIn("no unsupported garnish",prompt)
    def test_path_traversal_rejected(self):
        for bad in ("../martini","martini/other","", "two--words", "MARTINI"):
            with self.assertRaises(ValueError):
                photos.paths(bad)
    def test_generation_reproducibility(self):
        photos.generate(check=True)

if __name__=="__main__":
    unittest.main()
