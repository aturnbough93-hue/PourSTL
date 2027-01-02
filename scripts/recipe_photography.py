#!/usr/bin/env python3
"""Local-only recipe photo inventory, approval, conversion, and publication checks.

Requires Pillow for conversion/visual hash checks. Does not call a model or network.
"""
import argparse
import hashlib
import io
import json
from pathlib import Path
import re
import shutil
import subprocess
import unicodedata
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[1]
APPROVALS = ROOT / "docs/RECIPE_PHOTOGRAPHY_APPROVALS.json"
MANIFEST = ROOT / "docs/RECIPE_PHOTOGRAPHY_MANIFEST.json"
LEGACY = ROOT / "docs/RECIPE_PHOTOGRAPHY_LEGACY.json"
THEME = ROOT / "PourSTL/Design/PourTheme.swift"
NATIVE_ROOT = ROOT / "PourSTL/Assets.xcassets/RecipePhotography"
WEB_ROOT = ROOT / "website/assets/recipes"
BEGIN = "    // BEGIN GENERATED APPROVED RECIPE PHOTOS"
END = "    // END GENERATED APPROVED RECIPE PHOTOS"
GENERATION = "Original editorial drink photography; generated from factual PourSTL specifications."
IMAGE_EXT = {"PNG": ".png", "JPEG": ".jpg", "WEBP": ".webp"}
LICENSE_STATES = {"openai_imagegen_original", "user_owned_original", "licensed_original"}

def require(condition, message):
    if not condition:
        raise ValueError(message)

def sha(data):
    return hashlib.sha256(data).hexdigest()

def load(path):
    return json.loads(path.read_text())

def write_json(path, data):
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n")

def safe_id(slug):
    return isinstance(slug, str) and re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", slug)

def paths(slug):
    require(safe_id(slug), "invalid recipe ID")
    asset = "recipe-" + slug
    return {
        "web": f"website/assets/recipes/{slug}.webp",
        "native": f"PourSTL/Assets.xcassets/RecipePhotography/{asset}.imageset/photo.jpg",
        "native_asset": f"RecipePhotography/{asset}",
    }

def seed_catalog():
    from export_web_catalog import export
    text = export()
    recipes = json.loads(text.split("const pourRecipeCatalog = ",1)[1].split(";\n",1)[0])
    require(len(recipes) == 708 and len({r["id"] for r in recipes}) == 708, "unexpected 708 recipe inventory")
    return recipes

def image_info(data):
    with Image.open(io.BytesIO(data)) as im:
        fmt = im.format
        require(fmt in IMAGE_EXT, "unsupported image type")
        require(getattr(im, "n_frames", 1) == 1, "animated/multi-frame images are not supported")
        require(1 <= min(im.size) and max(im.size) <= 10000, "invalid image dimensions")
        im.verify()
    with Image.open(io.BytesIO(data)) as im:
        im = ImageOps.exif_transpose(im).convert("RGB")
        require(1 <= min(im.size) and max(im.size) <= 10000, "invalid image dimensions")
        sample = im.resize((9,8), Image.Resampling.LANCZOS).convert("L")
        px = list(sample.get_flattened_data() if hasattr(sample, "get_flattened_data") else sample.getdata())
        bits = "".join("1" if px[y*9+x] > px[y*9+x+1] else "0" for y in range(8) for x in range(8))
        return {"sha256": sha(data), "format": fmt, "width": im.width, "height": im.height,
                "bytes": len(data), "visual_dhash": f"{int(bits, 2):016x}"}

def old_web(recipes):
    originals = {"negroni":"negroni", "daiquiri":"daiquiri", "old-fashioned":"old-fashioned", "boulevardier":"boulevardier"}
    found = {}
    for slug, base in originals.items():
        path = ROOT / f"website/assets/{base}.webp"
        if path.is_file():
            found[slug] = {"path": f"website/assets/{base}.webp", **image_info(path.read_bytes()),
                           "state": "legacy_mapping_present_rights_and_visual_review_pending"}
    return found

def hints(recipe):
    # Ingredient-derived cues only. They are indicative, not measured final hue.
    rules = (
        (r"campari|aperol|red bitter", "red/orange bitter aperitif"),
        (r"grenadine|cranberry|raspberr|strawberr|hibiscus|pomegranate|cherry", "red or pink fruit/cordial"),
        (r"blue cura", "blue curaçao"),
        (r"midori|melon liqueur|green chartreuse", "green liqueur"),
        (r"pineapple|orange juice|mango|passion fruit", "yellow/orange fruit juice"),
        (r"lemon juice|lime juice|grapefruit juice", "pale citrus juice"),
        (r"coffee|espresso|cocoa|chocolate", "dark coffee/cocoa tones"),
        (r"cream|milk|yogurt|coconut cream|egg white", "pale or opaque creamy texture"),
        (r"whiskey|whisky|bourbon|rye whiskey|cognac|brandy|brown rum|dark rum|aged rum", "amber/brown spirit"),
        (r"red wine|sweet vermouth|ruby port", "red/brown fortified wine"),
        (r"champagne|prosecco|sparkling wine|soda|tonic|ginger ale|ginger beer|cola", "carbonated ingredient; natural small bubbles if appropriate"),
        (r"\b(?:vodka|white rum|gin|blanco tequila|water)\b", "clear liquid ingredient"),
        (r"mint|basil|cucumber", "fresh green produce, only visible if recipe preparation calls for it"),
    )
    found=[]
    for line in recipe["ingredients"]:
        for pattern, description in rules:
            if re.search(pattern, line["name"], re.I) and description not in found:
                found.append(description)
    return found

def prompt_for(recipe):
    labels=", ".join(f'{line["amount"]} {line["unit"]} {line["name"]}'+(" (optional)" if line["optional"] else "")
                     for line in recipe["ingredients"])
    cue=hints(recipe)
    reference="This is a factual reference; do not invent preparation details, garnish, ice type, or final color." if "catalog" in recipe["tags"] else "Use the house specification faithfully."
    garnish=f'Garnish only as specified: {recipe["garnish"]}.' if recipe["garnish"] else "No garnish specified: omit invented decorations."
    angle=("slightly elevated front view", "eye-level three-quarter view", "subtle low three-quarter view")[int(sha(recipe["id"].encode())[:4],16)%3]
    return (
        f'Create one completely original realistic editorial photograph of the actual drink "{recipe["name"]}". '
        f'Vessel: {recipe["glass"]}; method reference: {recipe["method"]}. Measured ingredients: {labels}. '
        f'Ingredient appearance cues (not an exact final color): {", ".join(cue) if cue else "not established"}. '
        + garnish + " " + reference +
        f' A distinct {angle}; show the entire glass including base and rim, centered in a 4:3 landscape frame, '
        'natural liquid optics, physically plausible reflections, understated charcoal studio backdrop, soft warm side light. '
        'Opaque vessels must remain opaque. Only one drink, no bottles, logos, text, hands, extra glasses or stock-photo composition; do not imitate or reuse any existing recipe photograph. '
        'Keep all visual features faithful to the listed ingredients; no unsupported garnish or deceptive layers.'
    )

def check_records(records, recipes, legacy_web):
    require(isinstance(records,dict), "approved state must be an object")
    known={r["id"] for r in recipes}
    expected_web={ROOT/paths(slug)["web"] for slug in records}
    expected_native={ROOT/paths(slug)["native"] for slug in records}
    require(set(WEB_ROOT.glob("*.webp"))==expected_web, "unapproved web photo present")
    require(set(NATIVE_ROOT.glob("*.imageset/photo.jpg"))==expected_native, "unapproved native photo present")
    used_hashes=set()
    visual=[]
    for slug, row in sorted(records.items()):
        require(slug in known and safe_id(slug) and row.get("recipe_id")==slug, "unknown approval")
        require(row.get("rights") in LICENSE_STATES and row.get("visual_review") and row.get("reviewer"), "missing approval evidence")
        require(row.get("original_reference") and row.get("source") and row.get("original_archive"), "missing original provenance")
        require(row.get("unique_visual_verified") is True, "uniqueness review not recorded")
        expected=paths(slug)
        require(row.get("native_asset")==expected["native_asset"], "bad native asset mapping")
        infos=[]
        for kind in ("web","native"):
            rel=expected[kind]
            actual=ROOT/rel
            require(row[kind]["path"]==rel and actual.is_file() and not actual.is_symlink(), "missing/unsafe asset")
            info=image_info(actual.read_bytes())
            require(all(row[kind].get(k)==v for k,v in info.items()), "asset checksum/dimensions mismatch")
            require(info["format"]==("WEBP" if kind=="web" else "JPEG"), "incorrect encoded format")
            infos.append(info)
        original=row["source"]
        require(re.fullmatch(r"[0-9a-f]{64}", original["sha256"]) is not None, "invalid original hash")
        hashes={original["sha256"], infos[0]["sha256"], infos[1]["sha256"]}
        require(not used_hashes & hashes, "duplicate photo content")
        used_hashes.update(hashes)
        signature=int(original["visual_dhash"],16)
        require(all((signature ^ other).bit_count()>3 for other in visual), "near-duplicate original (review required)")
        visual.append(signature)
        require(all((signature ^ int(i["visual_dhash"],16)).bit_count()>3 or old_id==slug for old_id,i in legacy_web.items()), "photo duplicates a different legacy recipe")
        contents=load((ROOT/expected["native"]).parent/"Contents.json")
        require(contents=={"images":[{"filename":"photo.jpg","idiom":"universal"}],"info":{"author":"xcode","version":1}}, "native image set metadata mismatch")

def approved():
    if not APPROVALS.exists():
        return {}
    data=load(APPROVALS)
    require(data.get("schema_version")==1 and isinstance(data.get("approved"), dict), "unsupported approval schema")
    return data["approved"]

def render_theme(records):
    current=THEME.read_text()
    require(current.count(BEGIN)==1 and current.count(END)==1, "native generated map markers missing")
    prefix,tail=current.split(BEGIN)
    _,suffix=tail.split(END)
    source=[BEGIN, "    static let approvedNames: [String: String] = ["]
    if records:
        for row in sorted(records.values(), key=lambda row:row["recipe_name"]):
            source.append(f'        {json.dumps(row["recipe_name"],ensure_ascii=False)}: {json.dumps(row["native_asset"])},')
    source.append("    ]" if records else "    :]") 
    # Empty Swift dictionary uses [:], not [].
    if not records: source=[BEGIN,"    static let approvedNames: [String: String] = [:]"]
    return prefix+"\n".join(source)+"\n"+END+suffix

def manifest(recipes, records, legacy_web):
    legacy=load(LEGACY) if LEGACY.exists() else {"native":{}}
    rows=[]
    for r in recipes:
        slug=r["id"]
        rows.append({
            "recipe_id":slug,"recipe_name":r["name"],"glass":r["glass"],"method":r["method"],
            "ingredient_names":[x["name"] for x in r["ingredients"]],"garnish":r["garnish"],
            "appearance_cues_not_final_color":hints(r),
            "original_generation_prompt":prompt_for(r),"asset_targets":paths(slug),
            "state":"approved_original" if slug in records else "needs_original_and_visual_review",
            "approved":records.get(slug),"existing_web":legacy_web.get(slug),
            "historical_gitlab_native":legacy["native"].get(slug),
        })
    require(len({r["original_generation_prompt"] for r in rows})==len(rows), "duplicate generation prompt")
    require(len({r["asset_targets"]["web"] for r in rows})==len(rows), "duplicate web target")
    require(len({r["asset_targets"]["native_asset"] for r in rows})==len(rows), "duplicate native target")
    return {"schema_version":1,"catalog_count":len(rows),"approved_count":len(records),
            "legacy_web_count":len(legacy_web),"historical_native_count":len(legacy["native"]),
            "pending_count":len(rows)-len(records),"records":rows}

def generate(check=False, archive_dir=None):
    recipes=seed_catalog()
    records=approved()
    legacy_web=old_web(recipes)
    check_records(records, recipes, legacy_web)
    if archive_dir is not None:
        for slug,row in records.items():
            p=archive_dir/row["original_archive"]
            require(p.parent==archive_dir and p.is_file() and not p.is_symlink(), "original archive missing")
            require(image_info(p.read_bytes())==row["source"], "original archive checksum mismatch")
    require(all(records[r["id"]]["recipe_name"]==r["name"] for r in recipes if r["id"] in records),"recipe name mismatched")
    output={MANIFEST:json.dumps(manifest(recipes,records,legacy_web),ensure_ascii=False,indent=2)+"\n",
            THEME:render_theme(records)}
    for p,value in output.items():
        if check: require(p.exists() and p.read_text()==value,f"stale generated file: {p.name}")
        else: p.write_text(value)
    print(f"{len(records)} verified original photographs; {len(recipes)-len(records)} pending; {len(recipes)} distinct prompts")

def admit(args):
    recipes=seed_catalog(); records=approved()
    slug=args.recipe_id
    recipe=next((r for r in recipes if r["id"]==slug),None)
    require(recipe is not None and slug not in records,"unknown/already approved recipe")
    require(args.rights in LICENSE_STATES and args.original_reference.strip() and args.visual_review.strip()
            and args.reviewer.strip(),"rights and review evidence required")
    require(args.source.is_file() and not args.source.is_symlink(),"actual local image required")
    original=args.source.read_bytes(); require(len(original)<=25*1024*1024,"oversized source")
    info=image_info(original)
    require(min(info["width"],info["height"])>=720,"photo source too small")
    require(info["sha256"] not in {x["source"]["sha256"] for x in records.values()},"duplicate original")
    original_hash=int(info["visual_dhash"],16)
    require(all((original_hash^int(x["source"]["visual_dhash"],16)).bit_count()>3 for x in records.values()),"near duplicate original")
    require(all((original_hash^int(x["visual_dhash"],16)).bit_count()>3 or k==slug for k,x in old_web(recipes).items()),"duplicate of another legacy recipe")
    target=paths(slug)
    args.archive_dir.mkdir(parents=True,exist_ok=True)
    archive=args.archive_dir/(slug+IMAGE_EXT[info["format"]])
    require((not archive.exists() or archive.read_bytes()==original) and not any((ROOT/target[k]).exists() for k in ("web","native")),"refusing to overwrite assets")
    with Image.open(io.BytesIO(original)) as raw:
        image=ImageOps.exif_transpose(raw).convert("RGB")
        outputs={}
        for key,size,fmt,kwargs in (("web",(960,960),"WEBP",{"quality":84,"method":6}),("native",(1024,1024),"JPEG",{"quality":87,"optimize":True,"progressive":True})):
            copy=image.copy(); copy.thumbnail(size,Image.Resampling.LANCZOS); buf=io.BytesIO();copy.save(buf,fmt,**kwargs)
            outputs[key]=buf.getvalue()
    # Validate generated encodings before writing any derivatives or approval.
    output_info={key:image_info(data) for key,data in outputs.items()}
    if not archive.exists(): archive.write_bytes(original)
    row={"recipe_id":slug,"recipe_name":recipe["name"],"rights":args.rights,
         "original_reference":args.original_reference,"source":info,"original_archive":archive.name,
         "reviewer":args.reviewer,"visual_review":args.visual_review,"unique_visual_verified":True,
         "native_asset":target["native_asset"]}
    for key,data in outputs.items():
        p=ROOT/target[key]; p.parent.mkdir(parents=True,exist_ok=True); p.write_bytes(data)
        row[key]={"path":target[key],**output_info[key]}
    write_json(NATIVE_ROOT/"Contents.json",{"info":{"author":"xcode","version":1},"properties":{"provides-namespace":True}})
    write_json((ROOT/target["native"]).parent/"Contents.json",{"images":[{"filename":"photo.jpg","idiom":"universal"}],"info":{"author":"xcode","version":1}})
    records[slug]=row
    write_json(APPROVALS,{"schema_version":1,"approved":records})
    generate()
    print(f"Archived original at {archive.name}; generated approved derivatives for {slug}.")

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    cmds=parser.add_subparsers(dest="command",required=True)
    gen=cmds.add_parser("generate"); gen.add_argument("--check",action="store_true"); gen.add_argument("--archive-dir",type=Path)
    accept=cmds.add_parser("admit")
    accept.add_argument("recipe_id"); accept.add_argument("source",type=Path)
    accept.add_argument("--archive-dir",type=Path,required=True)
    accept.add_argument("--rights",choices=sorted(LICENSE_STATES),required=True)
    accept.add_argument("--original-reference",required=True); accept.add_argument("--reviewer",required=True)
    accept.add_argument("--visual-review",required=True)
    args=parser.parse_args()
    if args.command=="generate":generate(args.check,args.archive_dir)
    else:admit(args)
if __name__=="__main__": main()
