# PourSTL asset sources and photo credits

This inventory records where the 1.0 recipe data and shipped photographs came from,
which license or credit each set carries, and which photographs remain in the website
and iPhone bundle after the January 2027 credit review. It does not guess a license.

## Recipe data

- House catalog: 63 PourSTL recipes documented in `docs/INDEPENDENT_RECIPE_CATALOG.md`.
- Factual extension: 645 recipes imported from [bar-assistant/data](https://github.com/bar-assistant/data) at commit `5bad994720ebd6815b740d396a40885455ab115e`.
- Upstream `LICENSE` is MIT, Copyright (c) 2026 Bar Assistant. The import script copies that notice into `website/catalog-license.txt` and the iOS About screen.
- The MIT notice covers the repository software and associated documentation files. Image files in that repository carry a separate `images[].copyright` field. MIT on the data repo is not treated here as a license for those photographs.
- Imported recipes keep measured ingredients, glass, and method. They do not copy upstream instructions, descriptions, garnishes, or artwork through `scripts/import_bar_assistant_catalog.py`.
- Attribution: MIT requires the copyright notice and permission notice to travel with copies of the software. Image credits are recorded below from the pinned upstream `data.json` files.

## Photograph sets

| Set | Location | Count now shipped | Credit / license status |
| --- | --- | ---: | --- |
| AI-credited recipe photos | `website/assets/recipes/*.webp` and `PourSTL/Assets.xcassets/RecipePhotography` | 10 | Kept. Upstream credit is `AI (openai)` or `AI (gemini)`. |
| Third-party or uncredited recipe photos | same paths, removed | 0 shipped / 106 removed | Removed from the website and app bundle. Recipes fall back to glass icons or historical DrinkArt. |
| Legacy homepage photos | `website/assets/{negroni,daiquiri,old-fashioned,boulevardier}.*` | 0 | Removed. Upstream credits were Kitchen Swagger/Reddit, A Couple Cooks, Epicurious, and Reddit. |
| Native DrinkArt | `PourSTL/Assets.xcassets/DrinkArt` | 31 | Low launch risk, rights not independently confirmed. See DrinkArt below. No third-party photography. |
| Site chrome | favicons, app icons, `og-image.jpg`, `hero-old-fashioned.*` | unchanged | Not part of the Bar Assistant recipe-photo set. No separate license file was found in-repo. |

`scripts/check_photo_credits.py` fails if any shipped recipe photo lacks an allowed AI credit, or if a removed legacy homepage photo is still present.

## DrinkArt

The 31 images in `PourSTL/Assets.xcassets/DrinkArt` were generated on November 18, 2026 with Grok Imagine (xAI). Release QA ran c2patool 0.27.23 on all 31 raw JPGs. Each has a C2PA manifest naming Grok Imagine with `digitalSourceType` `trainedAlgorithmicMedia`, and each passes the integrity/hash check. All 31 are signed with a `Self-signed ephemeral certificate (Content Authenticity SDK) -- LOCAL USE ONLY` (`signingCredential.untrusted`), so no trusted issuer is established. The shipped PNGs are pixel-equivalent exports of those JPGs; the export stripped the manifests. Low launch risk, rights not independently confirmed. These images are not third-party photography.

`docs/RECIPE_PHOTOGRAPHY_LEGACY.json` still inventories the same 31 files by path and checksum. That inventory predates this provenance note.

## Kept recipe photos

| Recipe ID | Upstream `images[].copyright` | Status |
| --- | --- | --- |
| `100-year-old-cigar` | AI (openai) | ok (AI-credited) |
| `8-amaro-sazerac` | AI (Gemini) | ok (AI-credited) |
| `a-serious-man` | AI (openai) | ok (AI-credited) |
| `airbag-cocktail` | AI (gemini) | ok (AI-credited) |
| `alabama-slammer` | AI (openai) | ok (AI-credited) |
| `alchemystique` | AI (openai) | ok (AI-credited) |
| `apple-pop` | AI (openai) | ok (AI-credited) |
| `augie-march` | AI (openai) | ok (AI-credited) |
| `autumn-leaves` | AI (openai) | ok (AI-credited) |
| `bellini` | AI (gemini) | ok (AI-credited) |

## Removed recipe photos

| Recipe ID | Upstream `images[].copyright` | Status |
| --- | --- | --- |
| `1934-cosmo` | LiberAndCo \| Caer Maiko Ferguson | not licensed (third-party publisher or site) |
| `2-to-2` | LiberAndCo \| Juliet Beletic | not licensed (third-party publisher or site) |
| `20th-century` | Imbibe Magazine | not licensed (third-party publisher or site) |
| `212` | TuxedoNo2 | not licensed (third-party publisher or site) |
| `21st-and-1-4-century` | (no upstream slug / no credit) | not licensed (no credit) |
| `7-long-years` | Imbibe Magazine \| Alex Staniloff | not licensed (third-party publisher or site) |
| `absent-stars` | LiberAndCo \|  Scott Kallstrand | not licensed (third-party publisher or site) |
| `absinthe-colada` | LiberAndCo | not licensed (third-party publisher or site) |
| `absinthe-frappe` | LiberAndCo \| ﻿Juliet ﻿﻿Beletic | not licensed (third-party publisher or site) |
| `absinthe-old-fashioned` | LiberAndCo \|  Scott Kallstrand | not licensed (third-party publisher or site) |
| `adonis` | Liquor.com / Tim Nusog | not licensed (third-party publisher or site) |
| `affinity` | John Valls | not licensed (third-party publisher or site) |
| `after-all-imperial` | TuxedoNo2 | not licensed (third-party publisher or site) |
| `airmail` | Punch \|  Daniel Krieger \| Imbibe Magazine | not licensed (third-party publisher or site) |
| `alabazam` | TuxedoNo2 | not licensed (third-party publisher or site) |
| `alaska` | Punch | not licensed (third-party publisher or site) |
| `alexander` | Liquor.com / Tim Nusog | not licensed (third-party publisher or site) |
| `algonquin` | Imbibe | not licensed (third-party publisher or site) |
| `amalfi-frappe` | Imbibe Magazine \| RECIPE: Ross Simon, Little Rituals, Phoenix | not licensed (third-party publisher or site) |
| `amaretto-sour-jeffrey-morgenthaler` | Punch / Kimberley Hasselbrink | not licensed (third-party publisher or site) |
| `amaretto-sour` | The Spruce Eats | not licensed (third-party publisher or site) |
| `amari-palmer` | Imbibe Magazine \| Jeff Fierberg | not licensed (third-party publisher or site) |
| `amaro-highball` | Imbibe | not licensed (third-party publisher or site) |
| `americano` | Liquor.com / Tim Nusog | not licensed (third-party publisher or site) |
| `amoxicillin` | Punch Staff \| Lizzie Munro | not licensed (third-party publisher or site) |
| `ancho-problem` | Punch Staff \| Lizzie Munro | not licensed (third-party publisher or site) |
| `andalusian-buck` | Jeffrey Morgenthaler | not licensed (third-party publisher or site) |
| `angel-face` | Wine Enthusiast / Tyler Zieliniski | not licensed (third-party publisher or site) |
| `angie` | Imbibe Magazine \| Andrea Grujic | not licensed (third-party publisher or site) |
| `annas-revenge` | Imbibe Magazine \| Cole Saladino | not licensed (third-party publisher or site) |
| `apapacho-cafe` | Imbibe Magazine \| Courtesy of Zapote Bar/Rosewood Mayakoba | not licensed (third-party publisher or site) |
| `apb-melrose-gin-tonic` | Imbibe Magazine \| Kristina Cox/@Kodawari_Global | not licensed (third-party publisher or site) |
| `apero-spritz` | (blank credit) | not licensed (no credit) |
| `aperol-spritz` | Kitchen Swagger | not licensed (third-party publisher or site) |
| `appetizer-a-litalienne` | Imbibe Magazine \| RECIPE: Adaptation courtesy of Frederic Yarm, Drink, Boston | not licensed (third-party publisher or site) |
| `apple-amaretto-sour` | Epicurious \| Lizzie Munro | not licensed (third-party publisher or site) |
| `apple-kickin` | LiberAndCo \|  Scott Kallstrand | not licensed (third-party publisher or site) |
| `apples-all-the-way-down` | LiberAndCo | not licensed (third-party publisher or site) |
| `apricot-and-coffee-highball` | Imbibe Magazine \| Alex Caffall | not licensed (third-party publisher or site) |
| `archangel` | Punch Staff \| Daniel Krieger | not licensed (third-party publisher or site) |
| `army-navy` | Punch Staff | not licensed (third-party publisher or site) |
| `arsenic-and-old-lace` | Punch Staff \| Shawn Campbell | not licensed (third-party publisher or site) |
| `art-of-choke` | LiberAndCo \|  Scott Kallstrand | not licensed (third-party publisher or site) |
| `artichoke-hold` | Punch Staff \| Reddit | not licensed (third-party publisher or site) |
| `aspen-crud` | Punch Staff \| Matthew Snell | not licensed (third-party publisher or site) |
| `assunta` | Imbibe Magazine \| C3 Creative | not licensed (third-party publisher or site) |
| `autoretrato` | grouchy bartender | not licensed (third-party publisher or site) |
| `aviation` | Food and Wine | not licensed (third-party publisher or site) |
| `banana-cocoa-shake` | (no upstream slug / no credit) | not licensed (no credit) |
| `bees-knees` | Kitchen Swagger | not licensed (third-party publisher or site) |
| `berry-oat-smoothie` | (no upstream slug / no credit) | not licensed (no credit) |
| `black-russian` | Liquor.com / Tim Nusog | not licensed (third-party publisher or site) |
| `boulevardier` | Reddit | not licensed (third-party publisher or site) |
| `cape-codder` | (no upstream slug / no credit) | not licensed (no credit) |
| `cinnamon-hot-cocoa` | (no upstream slug / no credit) | not licensed (no credit) |
| `clover-club` | A Couple Cooks | not licensed (third-party publisher or site) |
| `corpse-reviver-2` | Punch Drink | not licensed (third-party publisher or site) |
| `cosmopolitan` | Amanda's Cookin' | not licensed (third-party publisher or site) |
| `cranberry-orange-sparkler` | (no upstream slug / no credit) | not licensed (no credit) |
| `cuba-libre` | Jamie Oliver | not licensed (third-party publisher or site) |
| `cucumber-lime-cooler` | (no upstream slug / no credit) | not licensed (no credit) |
| `daiquiri` | A Couple Cooks | not licensed (third-party publisher or site) |
| `dark-n-stormy` | The Spruce / Madhumita Sathishkumar | not licensed (third-party publisher or site) |
| `espresso-martini` | It's Liv B. | not licensed (third-party publisher or site) |
| `french-75` | Sip and Feast | not licensed (third-party publisher or site) |
| `french-connection` | Punch Drink | not licensed (third-party publisher or site) |
| `gimlet` | A Couple Cooks | not licensed (third-party publisher or site) |
| `gin-and-tonic` | (no upstream slug / no credit) | not licensed (no credit) |
| `godfather` | A Couple Cooks | not licensed (third-party publisher or site) |
| `grapefruit-rosemary-fizz` | (no upstream slug / no credit) | not licensed (no credit) |
| `greyhound` | (no upstream slug / no credit) | not licensed (no credit) |
| `hemingway-daiquiri` | TuxedoNo2 | not licensed (third-party publisher or site) |
| `hibiscus-berry-punch` | (no upstream slug / no credit) | not licensed (no credit) |
| `honey-lemon-iced-tea` | (no upstream slug / no credit) | not licensed (no credit) |
| `irish-coffee` | VinePair | not licensed (third-party publisher or site) |
| `kir-royale` | (no upstream slug / no credit) | not licensed (no credit) |
| `last-word` | Punch \| Gastronomer Lifestyle | not licensed (third-party publisher or site) |
| `mai-tai` | Reddit \| TuxedoNo2 | not licensed (third-party publisher or site) |
| `mango-yogurt-smoothie` | (no upstream slug / no credit) | not licensed (no credit) |
| `manhattan` | A Spicy Perspective \| Sainsbury's Magazine / Toby Scott | not licensed (third-party publisher or site) |
| `maple-iced-latte` | (no upstream slug / no credit) | not licensed (no credit) |
| `margarita` | Punch | not licensed (third-party publisher or site) |
| `martini` | Punch \|  Lizzie Munro \| Getty Images/iStockphoto | not licensed (third-party publisher or site) |
| `mimosa` | Inspired Taste | not licensed (third-party publisher or site) |
| `mint-apple-fizz` | (no upstream slug / no credit) | not licensed (no credit) |
| `mint-julep` | Liquor.com / Tim Nusog | not licensed (third-party publisher or site) |
| `mojito` | Bon Apetite | not licensed (third-party publisher or site) |
| `moscow-mule` | Bake It With Love | not licensed (third-party publisher or site) |
| `negroni` | Kitchen Swagger \| Reddit | not licensed (third-party publisher or site) |
| `old-fashioned` | Epicurious | not licensed (third-party publisher or site) |
| `orange-cold-brew-tonic` | (no upstream slug / no credit) | not licensed (no credit) |
| `paloma` | Epicurious | not licensed (third-party publisher or site) |
| `paper-plane` | Bon Apetite \| Reddit | not licensed (third-party publisher or site) |
| `peach-iced-tea` | (no upstream slug / no credit) | not licensed (no credit) |
| `pineapple-coconut-cooler` | (no upstream slug / no credit) | not licensed (no credit) |
| `roy-rogers` | (no upstream slug / no credit) | not licensed (no credit) |
| `rusty-nail` | Serious Eats | not licensed (third-party publisher or site) |
| `sazerac` | The Spruce Eats \| Steve The Bartender | not licensed (third-party publisher or site) |
| `screwdriver` | Julia Zakrzewski | not licensed (third-party publisher or site) |
| `sea-breeze` | Liquor.com / Tim Nusog | not licensed (third-party publisher or site) |
| `shirley-temple` | Spruce | not licensed (third-party publisher or site) |
| `sidecar` | A Couple Cooks | not licensed (third-party publisher or site) |
| `tequila-sunrise` | Homemade Hooplah | not licensed (third-party publisher or site) |
| `tom-collins` | (no upstream slug / no credit) | not licensed (no credit) |
| `whiskey-sour` | VinePair | not licensed (third-party publisher or site) |
| `white-russian` | Brent Hofackereber | not licensed (third-party publisher or site) |

## Notes

- Shipped files were matched to upstream credits by recipe slug. Byte hashes of the shipped WebP/JPEG derivatives did not match the upstream WebP files; the credit decision uses the upstream `images[].copyright` value for that slug, as approved for this launch review.
- House recipes with no Bar Assistant slug were treated as uncredited and removed.
- Andrew approved removing the third-party and uncredited photographs. DrinkArt provenance is recorded in the DrinkArt section above.
