# Independent PourSTL drink catalog

## Source and reuse
- 31 existing PourSTL recipes are unchanged. This first expansion adds 32 independently authored home-bar specifications (16 alcoholic classics and 16 recipes without added alcoholic ingredients), bringing the original house catalog to 63.
- Pocket Bartender's connector catalog overview (2026-12-27: 717 total, 631 alcoholic, 86 non-alcoholic, 113 marked IBA) is a coverage benchmark only. No recipe text, images, curated data, IDs or taste ratings were imported. Its published terms do not establish a redistribution license: https://pocketbartender.app/tos/
- New classic specifications are house versions, not official IBA certifications. US Copyright Office guidance distinguishes recipe facts from protected expression and collections: https://copyright.gov/help/faq/faq-protect.html
- Ingredient quantities are draft home-bar specs, not nutritional or medical assessments. No drink-specific ABV, calorie figures, allergen guarantees or third-party photos are claimed. Verify ingredients and product labels; use alcohol-free products as specified.

## MIT factual catalog extension (2026-12-28)
The licensed [Bar Assistant Public Data repository](https://github.com/bar-assistant/data)
was read at commit `5bad994720ebd6815b740d396a40885455ab115e` under its MIT license.
The offline import validates all 800 recipe records and 322 ingredient records:
645 accepted factual specs, 45 duplicate names, and 110 rejected records requiring
review (see `BAR_ASSISTANT_CATALOG_PROVENANCE.json` for per-record source SHA-256,
source attribution, ingredient references, and dispositions). The resulting 708 distinct
specifications are not Pocket Bartender’s catalog, and imported entries do not include
their detailed mixing instructions, artwork, garnishes, recipe descriptions, nutrition,
taste ratings, or dietary assurances. They are clearly labelled preparation references
with structured method and measured ingredients, not verified complete recipes.
Optional ingredients are preserved; preparation/ingredient notes are not copied.
No license to Pocket Bartender's proprietary catalog is claimed. Missing or unsupported
units, ranges, constraints and glass/method metadata remain review items rather than guesses.

Regenerate from a local checkout at the exact pinned commit with
`python3 scripts/import_bar_assistant_catalog.py /path/to/checkout`. Verify reproducibility
with `--check`; rerun export and browser tests. The source license is included in
Settings > About in iOS and on the web app's catalog credits link; the web app caches it
offline. The public dataset is incorporated at build time without a runtime plugin or network dependency.

## Operation
The native Swift seed remains the source of truth; generate the browser catalog with `python3 scripts/export_web_catalog.py`. Existing installations insert missing bundled recipe names without overwriting current favorites, notes, ingredients or custom drinks. The browser already indexes the same bundled catalog for search, inventory and scaling. No new service, API key or runtime dependency is introduced. Existing assistant dietary restrictions remain unchanged; a zero-proof tag is a discovery label, not a safety assurance.

## Validation
Run `python3 scripts/export_web_catalog.py --check`, `node scripts/test_demo.cjs` and the native SeedDataTests on Xcode before merge. Test existing-store upgrades, no duplicate names, offline web search, native search, ingredient scaling and stock matching. Imported/new recipes use the existing glass icon fallback until original or appropriately licensed images are supplied.

Future work: validate full preparation methods and rejected entries, independently source or author additional categories, validated product-based ABV/calories, taste and difficulty attributes, pairing and substitution guidance, category controls, and original art. No claim of full 717-recipe parity.
