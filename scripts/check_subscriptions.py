#!/usr/bin/env python3
"""Read-only App Store Connect check of the PourSTL Pro catalog for one storefront."""

import argparse
from datetime import date, datetime, timezone
from decimal import Decimal, InvalidOperation
import os
import re
import sys
import tempfile
from urllib.parse import urljoin, urlsplit

import app_store_connect as asc


PRODUCTS = {
    f"{asc.DEFAULT_BUNDLE_ID}.pro.monthly": "ONE_MONTH",
    f"{asc.DEFAULT_BUNDLE_ID}.pro.yearly": "ONE_YEAR",
}


def pages(client, path, **params):
    """Follow Apple's pagination only within the original collection."""
    endpoint = asc.API_BASE + path
    query = asc.query({"limit": 200, **params})
    seen = set()
    while True:
        if query in seen:
            raise RuntimeError(f"Repeated pagination link for {path}")
        seen.add(query)
        page = client.request("GET", path + "?" + query)
        yield page
        link = page.get("links", {}).get("next")
        if not link:
            return
        target = urlsplit(urljoin(endpoint, link))
        if target._replace(query="").geturl() != endpoint:
            raise RuntimeError(f"Unexpected pagination link for {path}")
        query = target.query


def resources(client, path):
    for page in pages(client, path):
        yield from page["data"]


def storefront_currency(client, subscription_id, territory):
    # Both subscriptions bill at the start of their period. MONTHLY here would
    # be installments on an annual commitment, a different payment plan.
    plans = resources(client, f"/v1/subscriptions/{subscription_id}/planAvailabilities")
    for plan in plans:
        if plan["attributes"]["planType"] == "UPFRONT":
            path = f"/v1/subscriptionPlanAvailabilities/{plan['id']}/availableTerritories"
            for store in resources(client, path):
                if store["id"] == territory:
                    return store["attributes"]["currency"]
    raise ValueError(f"unavailable in {territory} for upfront billing")


def current_price(client, subscription_id, territory, today):
    path = f"/v1/subscriptions/{subscription_id}/prices"
    params = {"filter[territory]": territory, "filter[planType]": "UPFRONT",
              "include": "territory,subscriptionPricePoint"}
    schedule = {}
    points = {}
    for page in pages(client, path, **params):
        for item in page.get("included", []):
            if item["type"] == "subscriptionPricePoints":
                points[item["id"]] = item["attributes"]["customerPrice"]
        for row in page["data"]:
            attrs = row["attributes"]
            links = row["relationships"]
            if (attrs.get("preserved") or attrs.get("planType", "UPFRONT") != "UPFRONT"
                    or links["territory"]["data"]["id"] != territory):
                continue
            # The initial price may have no start date. Later dates supersede it.
            start = date.fromisoformat(attrs["startDate"]) if attrs.get("startDate") else date.min
            if start <= today:
                point = links["subscriptionPricePoint"]["data"]["id"]
                schedule.setdefault(start, set()).add(point)
    if not schedule or len(schedule[max(schedule)]) != 1:
        raise ValueError(f"expected one current price for new subscribers in {territory}")
    point, = schedule[max(schedule)]
    try:
        price = Decimal(points[point])
    except (KeyError, TypeError, InvalidOperation) as exc:
        raise ValueError(f"missing or invalid customer price in {territory}") from exc
    if not price.is_finite() or price <= 0:
        raise ValueError(f"expected a positive customer price in {territory}")
    return price


def check_subscriptions(client, territory, today):
    app = asc.find_app(client, asc.DEFAULT_BUNDLE_ID)
    found = {}
    screenshots = {}
    for group in resources(client, f"/v1/apps/{app['id']}/subscriptionGroups"):
        path = f"/v1/subscriptionGroups/{group['id']}/subscriptions"
        for page in pages(client, path, include="appStoreReviewScreenshot"):
            for item in page.get("included", []):
                if item["type"] == "subscriptionAppStoreReviewScreenshots":
                    screenshots[item["id"]] = item["attributes"].get("assetDeliveryState") or {}
            for plan in page["data"]:
                product = plan["attributes"]["productId"]
                if product in PRODUCTS:
                    if product in found:
                        raise ValueError(f"duplicate subscription {product}")
                    found[product] = (group["id"], plan)

    errors = []
    prices = {}
    if len({group for group, _ in found.values()}) > 1:
        errors.append("monthly and yearly must share a subscription group")
    for product, period in PRODUCTS.items():
        if product not in found:
            errors.append(f"{product} missing from {asc.DEFAULT_BUNDLE_ID}")
            continue
        _, plan = found[product]
        attrs = plan["attributes"]
        required = {"subscriptionPeriod": period, "groupLevel": 1, "state": "APPROVED"}
        for key, expected in required.items():
            if attrs.get(key) != expected:
                errors.append(f"{product} {key} is {attrs.get(key)!r}, expected {expected}")
        if "marketSettings" in attrs and "APP_STORE" not in attrs["marketSettings"]:
            errors.append(f"{product} missing APP_STORE distribution")
        # Collect setup gaps even before Apple approves the first version.
        base = f"/v1/subscriptions/{plan['id']}"
        localizations = resources(client, base + "/subscriptionLocalizations")
        english = next((row["attributes"] for row in localizations
                        if row["attributes"]["locale"] == "en-US"), {})
        name = "PourSTL Pro " + product.rsplit(".", 1)[-1].title()
        if english.get("name") != name:
            errors.append(f"{product} expected en-US name {name!r}")
        if english.get("state") != "APPROVED":
            errors.append(f"{product} en-US localization is not approved")
        relation = plan.get("relationships", {}).get("appStoreReviewScreenshot", {})
        shot = relation.get("data") or {}
        if screenshots.get(shot.get("id"), {}).get("state") != "COMPLETE":
            errors.append(f"{product} missing or unfinished App Review screenshot")
        try:
            currency = storefront_currency(client, plan["id"], territory)
        except ValueError as exc:
            errors.append(f"{product} {exc}")
            currency = None
        try:
            price = current_price(client, plan["id"], territory, today)
            if currency:
                prices[product] = f"{currency} {price}"
            else:
                errors.append(f"{product} cannot confirm billing currency in {territory}")
        except ValueError as exc:
            errors.append(f"{product} {exc}")
    if errors:
        raise ValueError("\n".join(errors))
    return prices


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--territory", type=str.upper, required=True, help="Apple territory ID, e.g. USA")
    args = parser.parse_args(argv)
    if not re.fullmatch("[A-Z]{3}", args.territory):
        parser.error("--territory must be a three-letter Apple territory ID")
    today = datetime.now(timezone.utc).date()
    prior_dir = os.environ.get("ASC_KEY_DIR")
    try:
        with tempfile.TemporaryDirectory(prefix="pourstl-catalog-") as directory:
            os.environ["ASC_KEY_DIR"] = directory
            prices = check_subscriptions(asc.client_from_environment(), args.territory, today)
    except (OSError, RuntimeError, ValueError, KeyError, TypeError) as exc:
        print(f"Could not verify Pro subscriptions for {args.territory}: {exc}", file=sys.stderr)
        return 1
    finally:
        if prior_dir is None:
            os.environ.pop("ASC_KEY_DIR", None)
        else:
            os.environ["ASC_KEY_DIR"] = prior_dir
    print(f"Approved Pro catalog for {args.territory} on {today} UTC")
    for product, price in prices.items():
        print(f"{product}  {price}")
    print("Confirm prices with the owner. Agreements, tax, banking and sandbox purchases remain separate checks.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
