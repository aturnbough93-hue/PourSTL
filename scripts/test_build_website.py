"""Regression tests for Cloudflare metadata, preview indexing, and output safety."""

import hashlib
import json
from pathlib import Path
import plistlib
import shutil
import tempfile
import unittest

from build_website import (CANONICAL_ORIGINS, MARKER, MARKER_CONTENT, OLD_ORIGIN, REPOSITORY,
                           build_site, clean_internal_href, deployment_settings,
                           rewrite_internal_links, rewrite_metadata, validate_origin)


def fingerprints(directory):
    return {str(path.relative_to(directory)): hashlib.sha256(path.read_bytes()).hexdigest()
            for path in directory.rglob("*") if path.is_file()}


class CloudflareBuildTests(unittest.TestCase):
    def test_source_canonical_origin_is_the_custom_domain(self):
        self.assertEqual(OLD_ORIGIN, "https://pourstl.com")

    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory()
        self.addCleanup(self.temporary.cleanup)
        self.output = Path(self.temporary.name) / "dist"
        self.source = REPOSITORY / "website"

    def test_web_app_cache_version_is_stable_and_changes_with_assets(self):
        origin = "https://pourstl.com"
        self.source = self.output.parent / "site"
        shutil.copytree(REPOSITORY / "website", self.source)
        filename = "web-app-worker.js"
        build_site(self.source, self.output, origin)
        worker = (self.output / filename).read_text()
        self.assertRegex(worker, r"cachePrefix \+ '[0-9a-f]{16}'")
        build_site(self.source, self.output, origin)
        self.assertEqual((self.output / filename).read_text(), worker)
        with (self.source / "try.css").open("a") as stylesheet:
            stylesheet.write("\n/* cache version test */\n")
        build_site(self.source, self.output, origin)
        self.assertNotEqual((self.output / filename).read_text(), worker)

    def test_production_build_rewrites_metadata_and_preserves_source_assets_headers(self):
        before = fingerprints(self.source)
        origin = "https://confirmed-pourstl.pages.dev"
        build_site(self.source, self.output, origin)
        self.assertEqual(fingerprints(self.source), before)
        for name in ["index.html", "privacy.html", "try.html", "support.html", "sitemap.xml", "robots.txt"]:
            output = (self.output / name).read_text()
            self.assertNotIn(OLD_ORIGIN, output)
            self.assertIn(origin, output)
        self.assertEqual((self.output / "_headers").read_bytes(), (self.source / "_headers").read_bytes())
        self.assertEqual((self.output / "site.js").read_bytes(), (self.source / "site.js").read_bytes())
        self.assertEqual(fingerprints(self.output / "assets"), fingerprints(self.source / "assets"))
        touch_icon = (self.source / "assets" / "apple-touch-icon.png").read_bytes()
        self.assertEqual((self.output / "apple-touch-icon.png").read_bytes(), touch_icon)
        self.assertEqual((self.output / "apple-touch-icon-precomposed.png").read_bytes(), touch_icon)
        self.assertFalse((self.output / "README.md").exists())
        self.assertTrue((self.output / MARKER).exists())
        self.assertTrue((self.output / "404.html").is_file())
        for page in ("privacy", "try", "support"):
            html = (self.output / f"{page}.html").read_text()
            sitemap = (self.output / "sitemap.xml").read_text()
            self.assertIn(f'href="{origin}/{page}"', html)
            self.assertIn(f'property="og:url" content="{origin}/{page}"', html)
            self.assertNotIn(f"{origin}/{page}.html", html)
            self.assertIn(f"<loc>{origin}/{page}</loc>", sitemap)
            self.assertNotIn(f"{origin}/{page}.html", sitemap)
            self.assertIn(f'content="{origin}/assets/og-image.jpg"', html)
        self.assert_extensionless_internal_links(self.output)
        self.assertEqual((self.output / "demo-core.js").read_bytes(), (self.source / "demo-core.js").read_bytes())

    def test_metadata_rewriting_preserves_copy_and_regular_links(self):
        html = f'<p>{OLD_ORIGIN}/privacy.html</p><a href="{OLD_ORIGIN}/privacy.html">Old site</a>'
        self.assertEqual(rewrite_metadata(html, "https://different.example.com"), html)
        self.assertEqual(rewrite_internal_links(html), html)

    def test_internal_page_links_are_rewritten_to_extensionless_routes(self):
        html = (
            '<a href="try.html">App</a>'
            '<a href="privacy.html">Privacy</a>'
            '<a href="support.html">Support</a>'
            '<a href="/try.html">Root html</a>'
            '<a href="./privacy.html#top">Fragment</a>'
            '<a href="/try">Already clean</a>'
            '<a href="/#plans">Plans</a>'
            '<a href="https://pourstl.com/privacy.html">Absolute</a>'
        )
        rewritten = rewrite_internal_links(html)
        self.assertIn('<a href="/try">App</a>', rewritten)
        self.assertIn('<a href="/privacy">Privacy</a>', rewritten)
        self.assertIn('<a href="/support">Support</a>', rewritten)
        self.assertIn('<a href="/try">Root html</a>', rewritten)
        self.assertIn('<a href="/privacy#top">Fragment</a>', rewritten)
        self.assertIn('<a href="/try">Already clean</a>', rewritten)
        self.assertIn('<a href="/#plans">Plans</a>', rewritten)
        self.assertIn('<a href="https://pourstl.com/privacy.html">Absolute</a>', rewritten)
        self.assertEqual(clean_internal_href("try.html"), "/try")
        self.assertEqual(clean_internal_href("/support.html"), "/support")

    def assert_extensionless_internal_links(self, directory):
        for name in ("index.html", "privacy.html", "try.html", "support.html", "404.html"):
            html = (directory / name).read_text()
            with self.subTest(page=name):
                for stale in ("try.html", "privacy.html", "support.html"):
                    self.assertNotIn(f'href="{stale}"', html)
                    self.assertNotIn(f'href="/{stale}"', html)
                    self.assertNotIn(f"href='{stale}'", html)
        homepage = (directory / "index.html").read_text()
        self.assertIn('href="/try"', homepage)
        self.assertIn('href="/privacy"', homepage)
        self.assertIn('href="/support"', homepage)
        self.assertIn('href="/privacy"', (directory / "try.html").read_text())
        self.assertIn('href="/support"', (directory / "try.html").read_text())

    def test_infers_stable_project_origin_and_explicit_custom_domain_takes_precedence(self):
        for deployment in ["https://abc123.confirmed-pourstl.pages.dev", "https://feature.confirmed-pourstl.pages.dev/", "https://confirmed-pourstl.pages.dev"]:
            self.assertEqual(deployment_settings({"CF_PAGES_URL": deployment, "CF_PAGES_BRANCH": "main"}),
                             ("https://confirmed-pourstl.pages.dev", False))
        self.assertEqual(deployment_settings({"SITE_URL": "https://pourstl.example.com/", "CF_PAGES_URL": "https://hash.project.pages.dev"}),
                         ("https://pourstl.example.com", False))

    def test_preview_is_noindex_with_production_canonical_and_preserved_security(self):
        origin, preview = deployment_settings({"CF_PAGES_URL": "https://hash.confirmed-pourstl.pages.dev", "CF_PAGES_BRANCH": "feature/review"})
        self.assertTrue(preview)
        build_site(self.source, self.output, origin, preview)
        headers = (self.output / "_headers").read_text()
        self.assertIn("X-Robots-Tag: noindex, nofollow", headers)
        self.assertIn("Content-Security-Policy:", headers)
        self.assertEqual((self.output / "robots.txt").read_text(), "User-agent: *\nDisallow: /\n")
        self.assertIn('href="https://confirmed-pourstl.pages.dev/"', (self.output / "index.html").read_text())
        self.assertFalse(deployment_settings({"SITE_URL": origin, "CF_PAGES_BRANCH": "release", "SITE_PRODUCTION_BRANCH": "release"})[1])

    def test_team_id_publishes_the_apple_app_association(self):
        build_site(self.source, self.output, "https://pourstl.com", apple_team_id="ABCDE12345")
        association = json.loads((self.output / ".well-known" / "apple-app-site-association").read_text())
        app = "ABCDE12345.bar.pourstl.app"
        self.assertEqual(association["webcredentials"], {"apps": [app]})
        self.assertEqual(association["applinks"]["details"],
                         [{"appIDs": [app], "components": [{"/": "/try", "?": {"recipe": "?*"}}]}])
        headers = (self.output / "_headers").read_text()
        self.assertTrue(headers.startswith((self.source / "_headers").read_text()))
        self.assertTrue(headers.endswith(
            "/.well-known/apple-app-site-association\n  Content-Type: application/json\n"))

    def test_no_association_file_without_a_team_id(self):
        build_site(self.source, self.output, "https://pourstl.com", apple_team_id="")
        self.assertFalse((self.output / ".well-known").exists())

    def test_rejects_a_malformed_team_id(self):
        for value in ("95243524", "abcde12345", "ABCDE12345\n", "ABCDE1234\""):
            with self.subTest(value=value), self.assertRaises(ValueError):
                build_site(self.source, self.output, "https://pourstl.com", apple_team_id=value)

    def test_app_entitlements_match_the_association(self):
        entitlements = plistlib.loads((REPOSITORY / "PourSTL" / "PourSTLAccount.entitlements").read_bytes())
        self.assertEqual(entitlements["com.apple.developer.associated-domains"],
                         ["applinks:pourstl.com", "webcredentials:pourstl.com"])

    def test_rejects_invalid_or_missing_origins(self):
        for value in ["http://example.com", "https://user:pass@example.com", "https://example.com/path", "https://example.com:443", "https://example.com?x=1", "https://example.com?", "https://example.com/#anchor", "https://example.com#", "https://bad_host.example", "https://example.com\n", "https://exam\nple.com", "https://example.com%0aevil", "https://[broken"]:
            with self.subTest(value=value), self.assertRaises(ValueError):
                validate_origin(value)
        for environment in [{}, {"CF_PAGES_URL": "https://example.com"}, {"CF_PAGES_URL": "https://pages.dev"}]:
            with self.subTest(environment=environment), self.assertRaises(ValueError):
                deployment_settings(environment)

    def test_repeat_build_removes_stale_generated_files(self):
        build_site(self.source, self.output, "https://first.example.com")
        (self.output / "stale.html").write_text("old")
        build_site(self.source, self.output, "https://second.example.com")
        self.assertFalse((self.output / "stale.html").exists())
        self.assertIn("https://second.example.com", (self.output / "index.html").read_text())

    def test_rebuild_recognizes_the_previous_brand_generated_marker(self):
        build_site(self.source, self.output, "https://first.example.com")
        (self.output / MARKER).unlink()
        legacy_marker = self.output / ".pour-generated-site"
        legacy_marker.write_text("Pour static website build v1\n")
        (self.output / "stale.html").write_text("old generated content")
        build_site(self.source, self.output, "https://pourstl.com")
        self.assertFalse((self.output / "stale.html").exists())
        self.assertFalse(legacy_marker.exists())
        self.assertEqual((self.output / MARKER).read_text(), MARKER_CONTENT)
        built = (self.output / "index.html").read_text()
        self.assertIn('href="https://pourstl.com/"', built)
        self.assertNotIn("pourstl.pages.dev", built)
        self.assertNotIn("pourstl.pages.dev", (self.output / "sitemap.xml").read_text())
        self.assertNotIn("pourstl.pages.dev", (self.output / "robots.txt").read_text())

    def test_refuses_invalid_or_symlinked_legacy_marker_without_deleting_data(self):
        self.output.mkdir()
        keep = self.output / "keep.txt"
        keep.write_text("user work")
        legacy_marker = self.output / ".pour-generated-site"
        legacy_marker.write_text(MARKER_CONTENT)
        with self.assertRaises(ValueError):
            build_site(self.source, self.output, "https://example.com")
        self.assertEqual(keep.read_text(), "user work")

        legacy_marker.unlink()
        outside_marker = Path(self.temporary.name) / "outside-marker"
        outside_marker.write_text("Pour static website build v1\n")
        legacy_marker.symlink_to(outside_marker)
        with self.assertRaises(ValueError):
            build_site(self.source, self.output, "https://example.com")
        self.assertEqual(keep.read_text(), "user work")
        self.assertEqual(outside_marker.read_text(), "Pour static website build v1\n")

    def test_pourstl_pages_project_uses_custom_domain_without_site_url(self):
        """Production build with only CF_PAGES_URL for the pourstl project."""
        environment = {
            "CF_PAGES_URL": "https://abc123.pourstl.pages.dev",
            "CF_PAGES_BRANCH": "main",
        }
        self.assertNotIn("SITE_URL", environment)
        self.assertEqual(CANONICAL_ORIGINS["pourstl.pages.dev"], "https://pourstl.com")
        origin, preview = deployment_settings(environment)
        self.assertEqual((origin, preview), ("https://pourstl.com", False))
        build_site(self.source, self.output, origin, preview)
        for name in ("index.html", "privacy.html", "try.html", "support.html"):
            html = (self.output / name).read_text()
            with self.subTest(page=name):
                self.assertIn('rel="canonical" href="https://pourstl.com/', html)
                self.assertIn('property="og:url" content="https://pourstl.com/', html)
                self.assertIn('property="og:image" content="https://pourstl.com/assets/og-image.jpg"', html)
                self.assertNotIn("pourstl.pages.dev", html)
        sitemap = (self.output / "sitemap.xml").read_text()
        robots = (self.output / "robots.txt").read_text()
        self.assertIn("https://pourstl.com", sitemap)
        self.assertNotIn("pourstl.pages.dev", sitemap)
        self.assertIn("Sitemap: https://pourstl.com/sitemap.xml", robots)
        self.assertNotIn("pourstl.pages.dev", robots)
        self.assert_extensionless_internal_links(self.output)

    def test_pourstl_preview_keeps_disallow_and_custom_canonical(self):
        """Preview builds stay noindex, but the canonical origin is still pourstl.com."""
        environment = {
            "CF_PAGES_URL": "https://abc123.pourstl.pages.dev",
            "CF_PAGES_BRANCH": "feature/review",
        }
        self.assertNotIn("SITE_URL", environment)
        origin, preview = deployment_settings(environment)
        self.assertEqual((origin, preview), ("https://pourstl.com", True))
        build_site(self.source, self.output, origin, preview)
        self.assertEqual((self.output / "robots.txt").read_text(), "User-agent: *\nDisallow: /\n")
        html = (self.output / "index.html").read_text()
        self.assertIn('rel="canonical" href="https://pourstl.com/"', html)
        self.assertIn('property="og:url" content="https://pourstl.com/"', html)
        self.assertIn('property="og:image" content="https://pourstl.com/assets/og-image.jpg"', html)
        self.assertNotIn("pourstl.pages.dev", html)
        self.assertIn("X-Robots-Tag: noindex, nofollow", (self.output / "_headers").read_text())

    def test_other_pages_projects_keep_their_own_origin(self):
        self.assertEqual(
            deployment_settings({"CF_PAGES_URL": "https://abc123.barpour.pages.dev", "CF_PAGES_BRANCH": "main"}),
            ("https://barpour.pages.dev", False),
        )
        self.assertEqual(
            deployment_settings({"CF_PAGES_URL": "https://abc123.confirmed-pourstl.pages.dev", "CF_PAGES_BRANCH": "main"}),
            ("https://confirmed-pourstl.pages.dev", False),
        )

    def test_refuses_unrecognized_output_source_or_symlink_without_deleting_data(self):
        self.output.mkdir()
        keep = self.output / "keep.txt"
        keep.write_text("user work")
        with self.assertRaises(ValueError):
            build_site(self.source, self.output, "https://example.com")
        self.assertEqual(keep.read_text(), "user work")
        for output in [self.source, self.source.parent, self.source / "nested-output"]:
            with self.subTest(output=output), self.assertRaises(ValueError):
                build_site(self.source, output, "https://example.com")
        symlink = Path(self.temporary.name) / "linked-output"
        symlink.symlink_to(self.output, target_is_directory=True)
        with self.assertRaises(ValueError):
            build_site(self.source, symlink, "https://example.com")
        self.assertEqual(keep.read_text(), "user work")


if __name__ == "__main__":
    unittest.main(verbosity=2)
