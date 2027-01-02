# PourSTL original recipe photography production plan

## Verified inventory
- 708 canonical recipe IDs. The manifest contains 708 distinct planned prompts, measured ingredient names, factual glass/method, available garnish, conservative visual cues, and unique output destinations. Cues describe ingredients, not a measured finished color. A factual recipe reference without a recorded garnish must not acquire a guessed garnish.
- The authoritative current counts, stable IDs, rights, original SHA-256 hashes, review notes, and optimized derivative checksums are in `RECIPE_PHOTOGRAPHY_MANIFEST.json` and `RECIPE_PHOTOGRAPHY_APPROVALS.json`. Each approval is an individually generated and visually reviewed original; its untouched archive is retained separately.
- Pending photos are not counted as complete. After the January 2027 credit review, 10 AI-credited recipe photos remain shipped. Third-party and uncredited recipe photos were removed; see `docs/ASSET_SOURCES.md`. The older GitLab catalog has 31 native image sets, inventoried by commit/path/checksum but not verified or counted as approved originals. Do not copy Pocket Bartender images or use generic stock photographs.
- A glass icon and “Photo pending” text (web) are placeholders, not a recipe photograph. The web UI shows “Photo unavailable” if the actual approved image cannot be loaded. Native custom drinks keep their own glass icon fallback.

## Batch and quality workflow
1. Order unapproved recipes by category: 63 house recipes first, then the 645 factual references. Prioritize representative spirits and zero-proof drinks. Work in batches of 8–12 distinct recipes; assign one owner, and a different reviewer where possible.
2. Use the exact per-recipe prompt in `RECIPE_PHOTOGRAPHY_MANIFEST.json` as a starting brief. Create a separate original realistic photo for each recipe; no contact-sheet crops, duplicated photos, copied third-party artwork, unverified stock imagery, or misleading ingredient/garnish/color details. Review the glass, full silhouette, optical appearance, actual garnishes and distinct composition against the recipe. If preparation is incomplete or ambiguous, reject and research rather than invent.
3. Use only authorized no-cost generation capacity or independently owned original photography. No external paid generation, card setup or additional credit purchases. If capacity is exhausted, pause the queue, retain completed approvals, and resume at the next unused ID when free capacity is available. Do not pretend the queue has completed.
4. Archive each untouched source image in the batch's secure local/archive location. Run the offline importer:
   ```sh
   python3 scripts/recipe_photography.py admit <recipe-id> <original-image> \
     --archive-dir <approved-originals-directory> \
     --rights openai_imagegen_original \
     --original-reference "<actual tool artifact reference or original photo provenance>" \
     --reviewer "<visual reviewer>" \
     --visual-review "<specific reviewer observations, including uniqueness>"
   python3 scripts/export_web_catalog.py
   python3 scripts/recipe_photography.py generate --check --archive-dir <approved-originals-directory>
   python3 scripts/export_web_catalog.py --check
   ```
   Local Pillow conversion is offline, strips embedded metadata and preserves full framing. It creates a 960px-max WebP (quality 84) and 1024px-max native JPEG (quality 87), both tied to one source hash. Exact and near-duplicate visual hash checks refuse reuse across recipes; similarity detection is a heuristic, not a substitute for human/independent visual review. Unknown IDs, traversal, unsupported images, oversize files, missing checksum evidence, orphan images and tampered derivatives are rejected. A valid image encoding alone is never approval.
5. Check the full manifest and all admitted derivatives after each batch. Run `node scripts/test_demo.cjs`, `python3 -m unittest discover -s scripts -p 'test_*.py'`, `python3 scripts/check_website.py`, and native Xcode tests when available. Visually inspect both optimized sizes, web detail/placeholder/load error and native asset catalog build. Preserve the no-spend and consent gates. Release only when separately authorized and tested.
6. Completion means 708/708 approved original, individually reviewed and unique photo records with verified source and both client checksums. Report partial count honestly until this exact acceptance gate passes.

## Client mapping
The canonical recipe ID is produced by the existing Swift-export slug function.
- Web: `website/assets/recipes/<recipe-id>.webp` → catalog image `assets/recipes/<recipe-id>.webp`. Exporter validates the approved path and exact derivative hash. Legacy four paths remain unchanged until reviewed replacement. New images are cached on demand after same-origin successful WebP responses; the service worker does not precache 708 large files or intercept the inference/session endpoints. Offline users who had not fetched the particular image see the explicit placeholder.
- iOS: `PourSTL/Assets.xcassets/RecipePhotography/recipe-<recipe-id>.imageset/photo.jpg`, namespace `RecipePhotography/recipe-<recipe-id>`. Exact approved recipe-name → asset map generated into the existing compiled `PourTheme.swift`. Custom recipes and missing images keep icon fallback. Existing asset catalog is already included in the Xcode project; actual native build/runtime is still required.
- The first Martini derivatives are approximately 52 KB web and 94 KB native. Use actual per-batch sizes instead of extrapolation alone; at similar sizes 708 may occupy roughly 37 MB web and 67 MB native before compression. Keep source PNG archives separately to avoid unnecessary app size and preserve original evidence.
- No runtime model, API key, paid service, external dependency or new public URL is required for browsing imported approved photos. Pillow is only a local build/verification dependency.
