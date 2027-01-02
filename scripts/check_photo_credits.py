#!/usr/bin/env python3
"""Fail if any shipped recipe photo lacks an allowed Bar Assistant image credit.

Allowed credits are the AI labels recorded in upstream images[].copyright:
'AI (openai)' and 'AI (gemini)', compared case-insensitively. Third-party
publisher credits, empty credits, and photos with no upstream slug are rejected.
"""

from pathlib import Path
import json
import sys

ROOT = Path(__file__).resolve().parents[1]
CREDITS = ROOT / "docs/RECIPE_PHOTO_CREDITS.json"
WEB = ROOT / "website/assets/recipes"
NATIVE = ROOT / "PourSTL/Assets.xcassets/RecipePhotography"
LEGACY_WEB = (
    ROOT / "website/assets/negroni.webp",
    ROOT / "website/assets/daiquiri.webp",
    ROOT / "website/assets/old-fashioned.webp",
    ROOT / "website/assets/boulevardier.webp",
)
ALLOWED = {"ai (openai)", "ai (gemini)"}


def allowed_credit(credits):
    if not credits:
        return False
    normalized = [(credit or "").strip().lower() for credit in credits]
    return all(value in ALLOWED for value in normalized)


def shipped_slugs():
    web = {path.stem for path in WEB.glob("*.webp")}
    native = {
        path.name.removeprefix("recipe-").removesuffix(".imageset")
        for path in NATIVE.glob("recipe-*.imageset")
        if (path / "photo.jpg").is_file()
    }
    return web, native


def main():
    inventory = json.loads(CREDITS.read_text())
    recipes = inventory["recipes"]
    web, native = shipped_slugs()
    problems = []
    if web != native:
        problems.append(
            "web and native photo sets differ: "
            f"web-only={sorted(web - native)} native-only={sorted(native - web)}"
        )
    for slug in sorted(web | native):
        credits = recipes.get(slug)
        if credits is None:
            problems.append(f"{slug}: no upstream images[].copyright record")
        elif not allowed_credit(credits):
            shown = ", ".join(repr(credit) for credit in credits) or "no credit"
            problems.append(f"{slug}: credit is not allowed ({shown})")
    for path in LEGACY_WEB:
        if path.exists():
            problems.append(f"{path.relative_to(ROOT)}: legacy photo is still shipped")
    catalog = (ROOT / "website/recipe-catalog.js").read_text()
    for slug in sorted(web):
        needle = f'"image": "assets/recipes/{slug}.webp"'
        if needle not in catalog:
            problems.append(f"{slug}: catalog is missing {needle}")
    for path in WEB.glob("*.webp"):
        if f"assets/recipes/{path.name}" not in catalog:
            problems.append(f"{path.name}: shipped file is not referenced by the catalog")
    if problems:
        print("Photo credit check failed:", file=sys.stderr)
        for problem in problems:
            print(f"  {problem}", file=sys.stderr)
        return 1
    print(f"Photo credit check passed: {len(web)} shipped recipe photos have allowed AI credits.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
