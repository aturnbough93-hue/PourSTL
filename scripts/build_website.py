#!/usr/bin/env python3
"""Build the static site for Cloudflare Pages without guessing its public URL.

Cloudflare: python3 scripts/build_website.py (output: dist/).
Local: SITE_URL=https://your-confirmed-domain.example python3 scripts/build_website.py

SITE_URL is an optional production-origin override. The canonical origin is
https://pourstl.com. When SITE_URL is unset, CF_PAGES_URL identifies the Pages
project; deployment hashes and branch prefixes are removed from its
*.pages.dev hostname. The pourstl project hostname maps to https://pourstl.com.
Other projects keep their own *.pages.dev origin. Source metadata uses
https://pourstl.com; the build rewrites that origin when the selected origin
differs.

APPLE_TEAM_ID is optional. When set, the build publishes the Apple app site
association file, so iPhones open shared recipe links in PourSTL and offer to
save PourSTL passwords. Without it, the file is left out.
"""

import argparse
import hashlib
import json
from pathlib import Path
import os
import re
import shutil
import tempfile
from urllib.parse import urlsplit


REPOSITORY = Path(__file__).resolve().parents[1]
OLD_ORIGIN = "https://pourstl.com"
# Pages project hostnames whose public canonical origin is a custom domain.
# Cloudflare builds for pourstl do not set SITE_URL, so the project hostname
# must not become the canonical URL.
CANONICAL_ORIGINS = {"pourstl.pages.dev": "https://pourstl.com"}
EXTENSIONLESS_PAGES = ("privacy", "try", "support")
APP_BUNDLE_ID = "bar.pourstl.app"
ASSOCIATION_PATH = ".well-known/apple-app-site-association"
MARKER = ".pourstl-generated-site"
MARKER_CONTENT = "PourSTL static website build v1\n"
LEGACY_MARKER = ".pour-generated-site"
LEGACY_MARKER_CONTENT = "Pour static website build v1\n"
TEAM_ID = re.compile(r"[A-Z0-9]{10}\Z")
DNS_LABEL = re.compile(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\Z")
TAG = re.compile(r"<(?:link|meta)\b[^>]*>", re.IGNORECASE)
ATTRIBUTE = re.compile(r'''([\w:-]+)\s*=\s*(["'])(.*?)\2''', re.DOTALL)
ANCHOR_HREF = re.compile(
    r'''(<a\b[^>]*?\bhref\s*=\s*)(["'])([^"']+)\2''',
    re.IGNORECASE | re.DOTALL,
)
INTERNAL_PAGE_HREF = re.compile(
    r"^(?:\./)?/?(privacy|try|support)(?:\.html)?$"
)


def validate_origin(value):
    """Accept an HTTPS DNS origin, excluding paths, ports, and credentials."""
    try:
        parsed = urlsplit(value)
        hostname = parsed.hostname or ""
        valid = (not any(character.isspace() for character in value)
                 and "?" not in value and "#" not in value and parsed.scheme == "https"
                 and parsed.username is None and parsed.password is None
                 and parsed.port is None and parsed.path in ("", "/")
                 and not parsed.query and not parsed.fragment
                 and len(hostname) <= 253 and len(hostname.split(".")) >= 2
                 and all(DNS_LABEL.fullmatch(label) for label in hostname.split(".")))
    except ValueError:
        valid = False
    if not valid:
        raise ValueError("Site URL must be an HTTPS origin with no path, port, credentials, query, or fragment")
    return f"https://{hostname}"


def deployment_settings(environment):
    explicit = environment.get("SITE_URL", "")
    if explicit:
        origin = validate_origin(explicit)
    else:
        deployment_url = environment.get("CF_PAGES_URL", "")
        if not deployment_url:
            raise ValueError("Set SITE_URL to a confirmed public origin, or build inside Cloudflare Pages (CF_PAGES_URL)")
        deployment_origin = validate_origin(deployment_url)
        labels = urlsplit(deployment_origin).hostname.split(".")
        if len(labels) < 3 or labels[-2:] != ["pages", "dev"]:
            raise ValueError("CF_PAGES_URL must identify a *.pages.dev deployment; use SITE_URL for a custom domain")
        project_host = ".".join(labels[-3:])
        origin = CANONICAL_ORIGINS.get(project_host, "https://" + project_host)
    branch = environment.get("CF_PAGES_BRANCH", "")
    production_branch = environment.get("SITE_PRODUCTION_BRANCH", "main")
    preview = bool(branch and branch != production_branch)
    return origin, preview


def without_html_extension(url):
    """Cloudflare Pages serves these routes without the .html suffix."""
    for page in EXTENSIONLESS_PAGES:
        if url.endswith(f"/{page}.html"):
            return url[:-5]
    return url


def clean_internal_href(href):
    """Point internal page links at Cloudflare Pages' extensionless routes."""
    parsed = urlsplit(href)
    if parsed.scheme or parsed.netloc:
        return href
    match = INTERNAL_PAGE_HREF.fullmatch(parsed.path)
    if not match:
        return href
    cleaned = f"/{match.group(1)}"
    if parsed.query:
        cleaned += f"?{parsed.query}"
    if parsed.fragment:
        cleaned += f"#{parsed.fragment}"
    return cleaned


def rewrite_internal_links(html):
    """Rewrite same-site page anchors so deployed navigation skips .html 308s."""
    def rewrite_anchor(match):
        href = clean_internal_href(match.group(3))
        return f"{match.group(1)}{match.group(2)}{href}{match.group(2)}"
    return ANCHOR_HREF.sub(rewrite_anchor, html)


def rewrite_metadata(html, origin):
    """Rewrite public metadata only, leaving page copy and outbound links intact."""
    def rewrite_tag(match):
        tag = match.group()
        attributes = list(ATTRIBUTE.finditer(tag))
        values = {attribute[1].lower(): attribute[3] for attribute in attributes}
        target = ("href" if values.get("rel", "").lower() == "canonical" else
                  "content" if values.get("property", "").lower() in ("og:url", "og:image")
                  or values.get("name", "").lower() == "twitter:image" else None)
        for attribute in attributes:
            if attribute[1].lower() == target and attribute[3].startswith(OLD_ORIGIN + "/"):
                start, end = attribute.span(3)
                destination = origin + attribute[3][len(OLD_ORIGIN):]
                if target == "href" or values.get("property", "").lower() == "og:url":
                    destination = without_html_extension(destination)
                return tag[:start] + destination + tag[end:]
        return tag
    return TAG.sub(rewrite_tag, html)


def apple_app_association(team_id):
    """Link the website to the app. Only shared recipe links open the app."""
    if not TEAM_ID.match(team_id):
        raise ValueError("APPLE_TEAM_ID must be the 10-character Team ID from the Apple Developer account")
    app = f"{team_id}.{APP_BUNDLE_ID}"
    return json.dumps({
        "applinks": {"details": [
            {"appIDs": [app], "components": [{"/": "/try", "?": {"recipe": "?*"}}]},
        ]},
        "webcredentials": {"apps": [app]},
    }, indent=2) + "\n"


def build_site(source, output, origin, preview=False, apple_team_id=""):
    """Create a complete site in a staging directory; never overwrite user files."""
    origin = validate_origin(origin)
    association = apple_app_association(apple_team_id) if apple_team_id else None
    source = Path(source).resolve(strict=True)
    requested_output = Path(output)
    if requested_output.is_symlink():
        raise ValueError("Output must not be a symlink")
    output = requested_output.resolve()
    if output == source or output in source.parents or source in output.parents:
        raise ValueError("Output must be separate from the source directory and its ancestors")
    if output.exists():
        marker = output / MARKER
        allowed_contents = {MARKER_CONTENT, LEGACY_MARKER_CONTENT}
        if not marker.exists() and not marker.is_symlink():
            marker = output / LEGACY_MARKER
            allowed_contents = {LEGACY_MARKER_CONTENT}
        if (not output.is_dir() or not marker.is_file() or marker.is_symlink()
                or marker.read_text() not in allowed_contents):
            raise ValueError(f"Refusing to replace an unrecognized existing output directory: {output}")
    if any(path.is_symlink() for path in source.rglob("*")):
        raise ValueError("Website source must not contain symlinks")
    if not (source / "index.html").is_file():
        raise ValueError("Website source must contain index.html")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=f".{output.name}-build-", dir=output.parent) as temporary:
        stage = Path(temporary) / "site"
        shutil.copytree(source, stage, ignore=shutil.ignore_patterns("README.md"))
        # iOS and some crawlers request these paths at the site root and ignore
        # the <link rel="apple-touch-icon"> tag that points at /assets/.
        touch_icon = stage / "assets" / "apple-touch-icon.png"
        for filename in ("apple-touch-icon.png", "apple-touch-icon-precomposed.png"):
            shutil.copy2(touch_icon, stage / filename)
        for page in stage.rglob("*.html"):
            page.write_text(rewrite_internal_links(rewrite_metadata(page.read_text(), origin)))
        sitemap = stage / "sitemap.xml"
        sitemap_text = sitemap.read_text().replace(OLD_ORIGIN + "/", origin + "/")
        for page in EXTENSIONLESS_PAGES:
            sitemap_text = sitemap_text.replace(f"{origin}/{page}.html", f"{origin}/{page}")
        sitemap.write_text(sitemap_text)
        robots = stage / "robots.txt"
        robots.write_text("User-agent: *\nDisallow: /\n" if preview else
                          robots.read_text().replace(OLD_ORIGIN + "/", origin + "/"))
        if preview:
            headers = stage / "_headers"
            lines = headers.read_text().splitlines()
            if "/*" not in lines:
                lines.append("/*")
            lines.insert(lines.index("/*") + 1, "  X-Robots-Tag: noindex, nofollow")
            headers.write_text("\n".join(lines) + "\n")
        if association:
            association_file = stage / ASSOCIATION_PATH
            association_file.parent.mkdir(exist_ok=True)
            association_file.write_text(association)
            # The file has no extension, so its content type must be stated.
            with (stage / "_headers").open("a") as headers:
                headers.write(f"\n/{ASSOCIATION_PATH}\n  Content-Type: application/json\n")
        worker = stage / "web-app-worker.js"
        if worker.is_file():
            digest = hashlib.sha256()
            for file in sorted(path for path in stage.rglob("*") if path.is_file()):
                digest.update(file.relative_to(stage).as_posix().encode())
                digest.update(file.read_bytes())
            worker.write_text(worker.read_text().replace("__POURSTL_BUILD__", digest.hexdigest()[:16]))
        (stage / MARKER).write_text(MARKER_CONTENT)
        backup = Path(temporary) / "previous"
        if output.exists():
            output.rename(backup)
        try:
            stage.rename(output)
        except OSError:
            if backup.exists():
                backup.rename(output)
            raise
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=REPOSITORY / "dist")
    args = parser.parse_args()
    try:
        origin, preview = deployment_settings(os.environ)
        output = build_site(REPOSITORY / "website", args.output, origin, preview,
                            os.environ.get("APPLE_TEAM_ID", ""))
    except (OSError, ValueError) as error:
        parser.exit(1, f"Website build failed: {error}\n")
    print(f"Built {output}: canonical origin {origin}; {'preview (noindex)' if preview else 'production'}")


if __name__ == "__main__":
    main()
