#!/usr/bin/env python3
"""Build a factual, pinned Bar Assistant catalog extension from a local Git checkout.

No network access; no source prose, artwork, taste ratings or health estimates are imported.
The original 63 house recipes remain byte-for-byte unchanged. Run with --check to verify.
"""
import argparse
import collections
import decimal
import hashlib
import json
import math
from pathlib import Path
import re
import subprocess
import sys
import unicodedata

from export_web_catalog import RECIPE, slug

ROOT = Path(__file__).resolve().parents[1]
PIN = "5bad994720ebd6815b740d396a40885455ab115e"
SOURCE_REPO = "https://github.com/bar-assistant/data"
MARKER = "    // BEGIN GENERATED BAR ASSISTANT FACTUAL CATALOG"
END_MARKER = "    // END GENERATED BAR ASSISTANT FACTUAL CATALOG"
METHODS = {"Shake": "Shaken", "Stir": "Stirred", "Build": "Built", "Blend": "Blended",
           "Muddle": "Muddled", "Layer": "Layered"}
GLASSES = {"Lowball": "Rocks", "Coupe": "Coupe", "Highball": "Highball", "Cocktail": "Cocktail",
           "Nick and Nora": "Nick and Nora", "Wine": "Wine", "Hurricane": "Hurricane",
           "Tiki": "Tiki", "Champagne": "Champagne", "Glass mug": "Glass mug", "Fizzio": "Fizzio",
           "Julep": "Julep", "Shot": "Shot", "Absinthe": "Absinthe", "Coconut shell": "Coconut shell",
           "Margarita": "Margarita", "Copper mug": "Copper mug"}
# Restrict to the units represented accurately by BOTH existing clients.
UNITS = {
    "ml": "ml", "oz": "oz", "dash": "dash", "dashes": "dash", "barspoon": "barspoon",
    "topup": "topUp", "top": "topUp", "whole": "each", "leaves": "leaf", "leaf": "leaf",
    "slice": "slice", "slices": "slice", "part": "part", "parts": "part",
    "sprigs": "sprig", "sprig": "sprig", "pinch": "pinch", "wedge": "wedge",
    "wedges": "wedge", "cube": "cube", "rinse": "rinse",
    "scoop": "scoop", "scoops": "scoop", "drop": "drop", "drops": "drop",
    "teaspoon": "tsp", "tsp": "tsp", "splash": "splash", "wheels": "wheel", "piece": "piece",
}
def fail(reason):
    raise ValueError(reason)
def check(condition, reason):
    if not condition: fail(reason)
def text(value, max_length=250):
    check(isinstance(value, str) and bool(value.strip()) and len(value) <= max_length
          and not any(ord(c) < 32 or ord(c) == 127 or unicodedata.category(c) in {"Cf", "Cs"} for c in value),
          "invalid text")
    return value.strip()
def unique_pairs(pairs):
    result = {}
    for key, value in pairs:
        check(key not in result, "duplicate JSON key")
        result[key] = value
    return result
def strict_json(contents):
    return json.loads(contents, object_pairs_hook=unique_pairs,
                      parse_constant=lambda _: fail("invalid JSON constant"))
def sha(contents):
    return hashlib.sha256(contents).hexdigest()
def git(repo, *args):
    return subprocess.check_output(["git", "-C", str(repo), *args])
def swift_string(value):
    return json.dumps(value, ensure_ascii=False)
def swift_amount(value):
    return format(decimal.Decimal(str(value)), "f")
def metadata(value):
    if value is None or (isinstance(value, str) and not value.strip()):
        return None
    if type(value) is int:
        return value
    return text(value, 500)
def collect(repo, existing_ids):
    check(git(repo, "rev-parse", "HEAD").decode().strip() == PIN, "unexpected source checkout")
    paths = git(repo, "ls-tree", "-r", "--name-only", PIN).decode().splitlines()
    ingredient_paths = [p for p in paths if re.fullmatch(r"data/ingredients/[a-zA-Z0-9_-]+/data.json", p)]
    cocktail_paths = [p for p in paths if p.startswith("data/cocktails/") and p.endswith("/data.json")]
    check(len(cocktail_paths) == 800, "upstream recipe count changed")
    def read(path):
        raw = git(repo, "show", PIN + ":" + path)
        return raw, strict_json(raw)
    license_raw = git(repo, "show", PIN + ":LICENSE")
    check(license_raw.startswith(b"MIT License\n\nCopyright (c) 2026 Bar Assistant\n"),
          "upstream license changed")
    ingredient_data = {}
    for path in ingredient_paths:
        raw, row = read(path)
        check(isinstance(row, dict) and row.get("_id") == path.split("/")[2], "bad ingredient record")
        ingredient_data[row["_id"]] = (text(row.get("name")), sha(raw))
    records = []
    results = []
    source_ids = set()
    accepted_ids = set(existing_ids)
    for path in sorted(cocktail_paths):
        raw = git(repo, "show", PIN + ":" + path)
        source_id = path.split("/")[2]
        entry = {"source_id": source_id, "source_path": path, "source_sha256": sha(raw)}
        try:
            r = strict_json(raw)
            check(isinstance(r, dict) and r.get("_id") == source_id and source_id not in source_ids,
                  "invalid source ID")
            source_ids.add(source_id)
            name = text(r.get("name"))
            id_ = slug(name)
            check(id_ and len(id_) <= 250, "invalid normalized recipe ID")
            entry["name"] = name
            for key in ("author", "source", "year", "origin_bar"):
                entry[key] = metadata(r.get(key))
            # Validate before deduplicating, so every source record gets a structural check.
            check(r.get("method") in METHODS, "missing or unsupported method")
            check(r.get("glass") in GLASSES, "missing or unsupported glass")
            glass, method = GLASSES[r["glass"]], METHODS[r["method"]]
            check(isinstance(r.get("ingredients"), list) and 1 <= len(r["ingredients"]) <= 40,
                  "invalid ingredient collection")
            lines = []
            refs = []
            seen_refs = set()
            for i in r["ingredients"]:
                check(isinstance(i, dict), "invalid ingredient record")
                ref = i.get("_id")
                check(isinstance(ref, str) and ref in ingredient_data, "unknown ingredient reference")
                check(ref not in seen_refs, "duplicate ingredient reference")
                seen_refs.add(ref)
                label, ingredient_hash = ingredient_data[ref]
                check(text(i.get("name")) == label, "ingredient name mismatch")
                check(type(i.get("amount")) in (int, float) and math.isfinite(i["amount"]) and
                      0 <= i["amount"] <= 10000, "invalid ingredient quantity")
                check(i.get("units") in UNITS, "unsupported unit")
                unit = UNITS[i["units"]]
                check(i["amount"] > 0 or unit in ("topUp", "rinse"), "non-positive measured amount")
                check(i.get("amount_max") is None, "ingredient range requires review")
                check(type(i.get("optional")) is bool, "invalid optional flag")
                check(type(i.get("is_specified")) is bool and not i["is_specified"],
                      "specific ingredient constraint requires review")
                # A top-up is not interchangeable with a measured amount; reject conflicting data.
                check(unit != "topUp" or i["amount"] == 0 or i["amount"] == 1,
                      "ambiguous top-up quantity")
                # Preserve ordered structured lines rather than inventing missing steps.
                # topUp's display is quantity-independent in both clients.
                amount = 0 if unit == "topUp" else i["amount"]
                lines.append((label, amount, unit, i["optional"], bool(i.get("note"))))
                refs.append({"id": ref, "ingredient_sha256": ingredient_hash,
                             "source_units": i["units"], "source_amount": i["amount"]})
            if id_ in accepted_ids:
                entry.update(status="duplicate", reason="normalized name already in catalog", recipe_id=id_)
            else:
                accepted_ids.add(id_)
                records.append((name, glass, method, lines))
                entry.update(status="accepted", recipe_id=id_, ingredient_references=refs)
        except (ValueError, TypeError, KeyError) as error:
            entry.update(status="rejected", reason=str(error))
        results.append(entry)
    return records, results, license_raw

def render(records, license_raw):
    output = [MARKER, "    // Generated by scripts/import_bar_assistant_catalog.py; do not edit.",
              '    static let importedCatalogLicense = """']
    output.extend("    " + line if line else "" for line in license_raw.decode().strip().splitlines())
    output.append('    """')
    for offset in range(0, len(records), 40):
        output.append(f"    private static let importedRecipes{offset//40}: [SeedRecipe] = [")
        for name, glass, method, lines in records[offset:offset+40]:
            instructions = (f"Preparation reference: {method.lower()}. Serving vessel: {glass}. "
                            "The measured ingredients are listed below. Detailed mixing sequence, garnish, "
                            "and variations are not included; verify the full recipe before preparation.")
            q = swift_string
            output.extend([
                "        SeedRecipe(",
                f"            name: {q(name)}, glass: {q(glass)}, method: {q(method)},",
                f"            instructions: {q(instructions)},",
                f'            garnish: nil, tags: ["catalog", "{method.lower()}"],',
                "            lines: [",
            ])
            for label, amount, unit, optional, has_note in lines:
                option = ", optional: true" if optional else ""
                if has_note:
                    option += ", note: " + q("Source has an additional ingredient specification; verify before preparing.")
                output.append(f"                SeedLine({q(label)}, {swift_amount(amount)}, {q(unit)}{option}),")
            output.extend(["            ]", "        ),"])
        output.append("    ]")
    output.append("    private static let recipes: [SeedRecipe] = [houseRecipes,")
    for index in range((len(records)+39)//40):
        output.append(f"        importedRecipes{index},")
    output.append("    ].flatMap { $0 }")
    output.append(END_MARKER)
    return "\n".join(output) + "\n"

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source_checkout", type=Path)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    seed = ROOT / "PourSTL/Services/SeedData.swift"
    current = seed.read_text()
    house = current.split(MARKER)[0] if MARKER in current else current.rsplit("}", 1)[0]
    house = house.replace("private static let recipes: [SeedRecipe] = [",
                          "private static let houseRecipes: [SeedRecipe] = [")
    house = house.rstrip() + "\n\n"
    existing_ids = {slug(json.loads(match.group(1))) for match in RECIPE.finditer(house)}
    check(len(existing_ids) == 63, "unexpected house catalog size")
    records, audit, license_raw = collect(args.source_checkout, existing_ids)
    manifest = {
        "source_repository": SOURCE_REPO, "source_commit": PIN,
        "source_license": "MIT", "license_sha256": sha(license_raw),
        "scope": "Factual measured ingredients, structured method and glass; no third-party prose or art.",
        "original_recipe_count": 63,
        "counts": dict(collections.Counter(row["status"] for row in audit)),
        "records": audit,
    }
    files = {
        seed: house + render(records, license_raw) + "}\n",
        ROOT / "docs/BAR_ASSISTANT_CATALOG_PROVENANCE.json": json.dumps(manifest, ensure_ascii=False, indent=2) + "\n",
        ROOT / "website/catalog-license.txt": license_raw.decode(),
    }
    for path, expected in files.items():
        if args.check:
            check(path.is_file() and path.read_text() == expected, f"generated file differs: {path}")
        else:
            path.write_text(expected)
    print(json.dumps({"counts": manifest["counts"], "combined_catalog": 63+len(records),
                      "rejected_reasons": collections.Counter(x["reason"] for x in audit if x["status"] == "rejected")},
                     indent=2))
if __name__ == "__main__":
    main()
