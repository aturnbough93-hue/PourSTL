"""Exercise the release catalog check without credentials, purchases or network access."""

import contextlib
from datetime import date
import io
import json
import os
from pathlib import Path
import unittest
from unittest.mock import patch
from urllib.parse import parse_qs, urlsplit

import check_subscriptions as check


TODAY = date(2026, 6, 1)
GROUPS = "/v1/apps/app/subscriptionGroups"
PLANS = "/v1/subscriptionGroups/pro/subscriptions"
MONTH, YEAR = check.PRODUCTS


def price(point, start=None, territory="USA", preserved=False, plan="UPFRONT"):
    return {
        "attributes": {"startDate": start, "preserved": preserved, "planType": plan},
        "relationships": {
            "territory": {"data": {"id": territory}},
            "subscriptionPricePoint": {"data": {"id": point}},
        },
    }


def points(**prices):
    return [{"id": key, "type": "subscriptionPricePoints", "attributes": {"customerPrice": value}}
            for key, value in prices.items()]


class CatalogTests(unittest.TestCase):
    def setUp(self):
        self.data = {
            "/v1/apps": {"data": [{"id": "app"}]},
            GROUPS: {"data": [{"id": "pro"}]},
            PLANS: {"data": [], "included": []},
        }
        for index, (product, (period, _)) in enumerate(check.PRODUCTS.items()):
            self.data[PLANS]["data"].append({
                "id": str(index),
                "relationships": {"appStoreReviewScreenshot": {"data": {"id": str(index)}}},
                "attributes": {"productId": product, "subscriptionPeriod": period,
                               "state": "APPROVED", "groupLevel": 1, "marketSettings": ["APP_STORE"]},
            })
            self.data[f"/v1/subscriptions/{index}/planAvailabilities"] = {
                "data": [{"id": f"availability{index}", "attributes": {
                    "planType": "UPFRONT", "availableInNewTerritories": False}}],
            }
            self.data[f"/v1/subscriptions/{index}/introductoryOffers"] = {"data": []}
            self.data[f"/v1/subscriptions/{index}/subscriptionLocalizations"] = {
                "data": [{"attributes": {"locale": "en-US", "state": "APPROVED",
                                         "name": ("PourSTL Pro Monthly", "PourSTL Pro Yearly")[index]}}],
            }
            self.data[PLANS]["included"].append({
                "type": "subscriptionAppStoreReviewScreenshots", "id": str(index),
                "attributes": {"assetDeliveryState": {"state": "COMPLETE"}},
            })
            self.data[f"/v1/subscriptionPlanAvailabilities/availability{index}/availableTerritories"] = {
                "data": [{"id": "USA", "attributes": {"currency": "USD"}}],
            }
            self.data[f"/v1/subscriptions/{index}/prices"] = {
                "data": [price("standard")],
                "included": points(standard=("4.99", "39.99")[index]),
            }

    def request(self, method, url):
        self.assertEqual(method, "GET")
        path, query = urlsplit(url).path, parse_qs(urlsplit(url).query)
        if path == "/v1/apps":
            self.assertEqual(query["filter[bundleId]"], ["bar.pourstl.app"])
        if "cursor" in query:
            return self.data[path + "#next"]
        if path.endswith("/subscriptions"):
            self.assertEqual(query["include"], ["appStoreReviewScreenshot"])
        if path.endswith("/introductoryOffers"):
            self.assertEqual(query["filter[territory]"], ["USA"])
        if path.endswith("/prices"):
            self.assertEqual(query["filter[territory]"], ["USA"])
            self.assertEqual(query["filter[planType]"], ["UPFRONT"])
            self.assertEqual(query["include"], ["territory,subscriptionPricePoint"])
        return self.data[path]

    def catalog(self):
        return check.check_subscriptions(self, TODAY)

    def test_identifiers_match_the_app(self):
        swift = Path(__file__).resolve().parents[1] / "PourSTL/Services/ProProductID.swift"
        source = swift.read_text()
        self.assertIn(f'static let monthly = "{MONTH}"', source)
        self.assertIn(f'static let yearly = "{YEAR}"', source)
        self.assertEqual(check.PRODUCTS, {MONTH: ("ONE_MONTH", check.Decimal("4.99")),
                                          YEAR: ("ONE_YEAR", check.Decimal("39.99"))})
        fixture = json.loads((swift.parents[2] / "PourSTL.storekit").read_text())
        self.assertEqual(fixture["settings"]["_storefront"], "USA")
        plans = fixture["subscriptionGroups"][0]["subscriptions"]
        self.assertEqual({p["productID"]: p["displayPrice"] for p in plans},
                         {MONTH: "4.99", YEAR: "39.99"})

    def test_all_collections_paginate_and_current_price_wins(self):
        for path in (GROUPS, PLANS, "/v1/subscriptionPlanAvailabilities/availability0/availableTerritories",
                     "/v1/subscriptions/0/prices"):
            self.data[path + "#next"] = self.data[path]
            self.data[path] = {"data": [], "links": {"next": check.asc.API_BASE + path + "?cursor=2"}}
        self.data["/v1/subscriptions/0/prices"].update(
            data=[price("past", "2026-05-15"), price("new", "2026-06-01"), price("future", "2026-06-02")],
            included=points(past="2.99", future="4.99", new="4.990"),
        )
        self.assertEqual(self.catalog(), {MONTH: "USD 4.99", YEAR: "USD 39.99"})

    def test_reject_price_drift_and_swapped_plans(self):
        for index, value in [(0, "4.98"), (0, "39.99"), (1, "4.99"), (1, "40.00")]:
            page = self.data[f"/v1/subscriptions/{index}/prices"]
            with self.subTest(index=index, value=value), patch.dict(page, included=points(standard=value)):
                with self.assertRaisesRegex(ValueError, "US price"):
                    self.catalog()

    def test_future_price_change_requires_review(self):
        page = self.data["/v1/subscriptions/0/prices"]
        page["data"].append(price("future", "2026-06-02"))
        page["included"].extend(points(future="5.99"))
        with self.assertRaisesRegex(ValueError, "conflicting price scheduled"):
            self.catalog()

    def test_unauthorized_launch_offers(self):
        offers = self.data["/v1/subscriptions/1/introductoryOffers"]
        offers["data"] = [{"attributes": {"endDate": "2026-05-31"}}]
        self.assertEqual(self.catalog()[YEAR], "USD 39.99")
        for attrs in ({"endDate": "2026-06-01"}, {"startDate": "2026-07-01"}, {}):
            offers["data"] = [{"attributes": attrs}]
            with self.subTest(attrs=attrs), self.assertRaisesRegex(ValueError, "introductory offer"):
                self.catalog()

    def test_reject_foreign_and_looping_pages(self):
        for link in ("https://example.org" + GROUPS, "?limit=200"):
            with self.subTest(link=link), self.assertRaisesRegex(RuntimeError, "pagination"):
                self.data[GROUPS]["links"] = {"next": link}
                self.catalog()

    def test_missing_duplicate_and_split_subscriptions(self):
        plans = self.data[PLANS]["data"]
        yearly = plans.pop()
        with self.assertRaisesRegex(ValueError, "yearly missing"):
            self.catalog()
        self.data[GROUPS]["data"].append({"id": "other"})
        self.data["/v1/subscriptionGroups/other/subscriptions"] = {"data": [yearly]}
        with self.assertRaisesRegex(ValueError, "share a subscription group"):
            self.catalog()
        plans.append(yearly)
        with self.assertRaisesRegex(ValueError, "duplicate"):
            self.catalog()

    def test_reject_unapproved_wrong_level_period_or_market(self):
        attrs = self.data[PLANS]["data"][0]["attributes"]
        for field, value in (("state", "READY_TO_SUBMIT"), ("groupLevel", 2),
                             ("subscriptionPeriod", "ONE_WEEK"), ("marketSettings", ["APPLE_BUSINESS"])):
            with self.subTest(field=field), patch.dict(attrs, {field: value}), self.assertRaises(ValueError):
                self.catalog()

    def test_territory_must_be_available_for_each_plan(self):
        self.data["/v1/subscriptionPlanAvailabilities/availability1/availableTerritories"]["data"].clear()
        with self.assertRaisesRegex(ValueError, "yearly unavailable in USA"):
            self.catalog()

    def test_reject_other_territories_even_after_usa_on_first_page(self):
        path = "/v1/subscriptionPlanAvailabilities/availability1/availableTerritories"
        self.data[path]["links"] = {"next": check.asc.API_BASE + path + "?cursor=2"}
        self.data[path + "#next"] = {"data": [{"id": "CAN", "attributes": {"currency": "CAD"}}]}
        with self.assertRaisesRegex(ValueError, "expected only USA"):
            self.catalog()

    def test_reject_automatic_expansion_installments_and_wrong_currency(self):
        attrs = self.data["/v1/subscriptions/0/planAvailabilities"]["data"][0]["attributes"]
        with patch.dict(attrs, availableInNewTerritories=True), self.assertRaisesRegex(ValueError, "expansion"):
            self.catalog()
        with patch.dict(attrs, planType="MONTHLY"), self.assertRaisesRegex(ValueError, "upfront"):
            self.catalog()
        path = "/v1/subscriptionPlanAvailabilities/availability0/availableTerritories"
        self.data[path]["data"][0]["attributes"]["currency"] = "CAD"
        with self.assertRaisesRegex(ValueError, "USD"):
            self.catalog()

    def test_incomplete_drafts_report_all_setup_gaps(self):
        for i in (0, 1):
            self.data[PLANS]["data"][i]["attributes"]["state"] = "MISSING_METADATA"
            self.data[PLANS]["data"][i]["relationships"]["appStoreReviewScreenshot"]["data"] = None
            self.data[f"/v1/subscriptions/{i}/prices"]["data"] = []
            self.data[f"/v1/subscriptions/{i}/planAvailabilities"]["data"] = []
        loc = self.data["/v1/subscriptions/0/subscriptionLocalizations"]["data"][0]["attributes"]
        loc.update(name="PourSTL. ProMonthly", state="PREPARE_FOR_SUBMISSION")
        with self.assertRaises(ValueError) as failure:
            self.catalog()
        details = str(failure.exception)
        for product in (MONTH, YEAR):
            for problem in ("state", "missing or unfinished", "unavailable", "expected one current price"):
                self.assertIn(f"{product} {problem}", details)
        self.assertIn("PourSTL Pro Monthly", details)
        self.assertIn("localization is not approved", details)

    def test_reject_unusable_price_schedules(self):
        page = self.data["/v1/subscriptions/0/prices"]
        for rows in ([], [price("standard", "2026-06-02")], [price("standard", preserved=True)],
                     [price("standard", plan="MONTHLY")], [price("standard", territory="CAN")],
                     [price("unknown")], [price("standard"), price("other")]):
            with self.subTest(rows=rows), self.assertRaisesRegex(ValueError, "price"):
                page["data"] = rows
                self.catalog()
        page["data"] = [price("standard"), price("bad", "2026-05-01")]
        for value in ("0", "-1", "NaN", "Infinity", "invalid", None):
            with self.subTest(value=value), self.assertRaisesRegex(ValueError, "price"):
                page["included"] = points(standard="1", bad=value)
                self.catalog()

    def test_cli_cleans_up_temporary_key_after_api_failure(self):
        env = {"ASC_KEY_ID": "TEST", "ASC_ISSUER_ID": "issuer", "ASC_PRIVATE_KEY": "dummy"}
        with patch.dict(os.environ, env), patch.object(check, "check_subscriptions") as verify:
            verify.side_effect = RuntimeError("HTTP 403")
            with contextlib.redirect_stderr(io.StringIO()) as output:
                self.assertEqual(check.main(["--territory", "usa"]), 1)
            self.assertIn("HTTP 403", output.getvalue())
            self.assertNotIn("dummy", output.getvalue())
            self.assertFalse(Path(verify.call_args.args[0].key_path).parent.exists())


if __name__ == "__main__":
    unittest.main()
