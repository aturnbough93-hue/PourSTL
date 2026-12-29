#!/usr/bin/env python3
"""Export the native seed recipes and ingredient names to the browser app."""

import argparse
import hashlib
import json
from pathlib import Path
import re
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
STRING = r'"(?:\\.|[^"\\])*"'
RECIPE = re.compile(
    rf"^        SeedRecipe\(\s+name: ({STRING}), glass: ({STRING}), method: ({STRING}),\s+"
    rf"instructions: ({STRING}),\s+garnish: ({STRING}|nil),\s+tags: (\[[^\n]*\]),\s+"
    r"lines: \[\n(.*?)^            \]\s+^        \),",
    re.MULTILINE | re.DOTALL,
)
LINE = re.compile(
    rf"\s*SeedLine\(({STRING}), ([\d.]+), ({STRING})"
    rf"(?:, optional: (true|false))?(?:, note: ({STRING}))?\),?\s*"
)
IMAGES = {
    "negroni": "negroni", "daiquiri": "daiquiri",
    "old-fashioned": "old-fashioned", "boulevardier": "boulevardier",
}


def slug(text):
    folded = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
    return re.sub(r"[^a-z0-9]+", "-", folded.lower().replace("'", "")).strip("-")


def export():
    source = (ROOT / "PourSTL/Services/SeedData.swift").read_text()
    recipes = []
    approvals_path = ROOT / "docs/RECIPE_PHOTOGRAPHY_APPROVALS.json"
    approved = json.loads(approvals_path.read_text())["approved"] if approvals_path.exists() else {}
    for recipe in RECIPE.finditer(source):
        name, glass, method, instructions, garnish, tags, lines = recipe.groups()
        name = json.loads(name)
        recipe_id = slug(name)
        ingredients = []
        for line in lines.strip().splitlines():
            ingredient = LINE.fullmatch(line)
            if not ingredient:
                raise ValueError(f"Unsupported seed ingredient in {name}: {line}")
            label, amount, unit, optional, note = ingredient.groups()
            ingredients.append(dict(
                name=json.loads(label), amount=json.loads(amount), unit=json.loads(unit),
                optional=optional == "true", note=json.loads(note) if note else "",
            ))
        photo = IMAGES.get(recipe_id)
        new_photo = approved.get(recipe_id, {}).get("web", {}).get("path")
        if new_photo is not None:
            expected = f"website/assets/recipes/{recipe_id}.webp"
            if (new_photo != expected or not (ROOT / expected).is_file()
                    or hashlib.sha256((ROOT / expected).read_bytes()).hexdigest() != approved[recipe_id]["web"].get("sha256")):
                raise ValueError(f"Missing approved photo: {recipe_id}")
        image_path = new_photo.removeprefix("website/") if new_photo else f"assets/{photo}.webp" if photo else None
        recipes.append(dict(
            id=recipe_id, name=name, glass=json.loads(glass), method=json.loads(method),
            instructions=json.loads(instructions), garnish=None if garnish == "nil" else json.loads(garnish),
            tags=json.loads(tags), ingredients=ingredients, image=image_path,
        ))
    if len(recipes) != len(re.findall(r"^        SeedRecipe\(", source, re.MULTILINE)) or not recipes:
        raise ValueError("Unsupported native seed recipe format")
    if len({recipe["id"] for recipe in recipes}) != len(recipes):
        raise ValueError("Duplicate recipe IDs")
    return (
        "// Generated from the native recipe library by scripts/export_web_catalog.py.\n"
        "const pourRecipeCatalog = " + json.dumps(recipes, ensure_ascii=False, indent=2) + ";\n"
        "if (typeof module === 'object' && module.exports) module.exports = pourRecipeCatalog;\n"
    )


def export_names():
    """Names that mean the same ingredient, so the site matches a bar the way the app does."""
    source = (ROOT / "PourSTL/Services/IngredientNormalizer.swift").read_text()
    table = re.search(r"static let aliasMap: \[String: String\] = \[\n(.*?)^    \]", source, re.MULTILINE | re.DOTALL)
    entries = re.sub(r"^\s*//.*$", "", table.group(1), flags=re.MULTILINE) if table else ""
    pairs = re.findall(rf"({STRING}): ({STRING}),", entries)
    if not pairs or re.sub(rf"{STRING}: {STRING},|\s", "", entries):
        raise ValueError("Unsupported native ingredient name format")
    keys = [json.loads(alias) for alias, _ in pairs]
    if len(set(keys)) != len(keys):
        raise ValueError("Repeated ingredient names crash the iPhone app at launch")
    names = {}
    owner = {}
    for alias, canonical in pairs:
        alias, canonical = slug(json.loads(alias)), slug(json.loads(canonical))
        if owner.setdefault(alias, canonical) != canonical:
            raise ValueError(f"Two ingredients share the name {alias}")
        others = names.setdefault(canonical, [])
        if alias != canonical and alias not in others:
            others.append(alias)
    if any(owner.get(canonical) != canonical for canonical in names):
        raise ValueError("Every ingredient must keep its own name")
    return (
        "// Generated from the native ingredient names by scripts/export_web_catalog.py.\n"
        "const pourIngredientNames = " + json.dumps(names, indent=2) + ";\n"
        "if (typeof module === 'object' && module.exports) module.exports = pourIngredientNames;\n"
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    for name, data in (("recipe-catalog.js", export()), ("ingredient-names.js", export_names())):
        path = ROOT / "website" / name
        if args.check:
            if not path.exists() or path.read_text() != data:
                parser.exit(1, "Run python3 scripts/export_web_catalog.py to sync the browser catalog.\n")
        else:
            path.write_text(data)


if __name__ == "__main__":
    main()
