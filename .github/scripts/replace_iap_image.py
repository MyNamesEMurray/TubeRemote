#!/usr/bin/env python3
"""Replace the promotional image of the TubeRemote Pro in-app purchase.

Deletes the purchase's current image, then uploads the given PNG and waits for
App Store Connect to process it. With DELETE_ONLY=1 it only deletes.

Usage: replace_iap_image.py <png>

Environment: ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_P8, BUNDLE_ID, PRODUCT_ID.
"""

import hashlib
import os
import sys
import time
import urllib.parse
import urllib.request

import upload_app_store_screenshots as asc


def main():
    asc.TOKEN = asc.token()
    api = asc.api
    apps = api("GET", "/v1/apps?" + urllib.parse.urlencode({"filter[bundleId]": os.environ["BUNDLE_ID"]}))["data"]
    if not apps:
        raise RuntimeError("App not found in App Store Connect.")
    products = api("GET", f"/v1/apps/{apps[0]['id']}/inAppPurchasesV2?" + urllib.parse.urlencode(
        {"filter[productId]": os.environ["PRODUCT_ID"]}))["data"]
    if not products:
        raise RuntimeError("In-app purchase not found.")
    iap = products[0]["id"]
    print(f"In-app purchase {os.environ['PRODUCT_ID']} ({products[0]['attributes'].get('state')})")

    for version in api("GET", f"/v1/apps/{apps[0]['id']}/appStoreVersions?" + urllib.parse.urlencode(
            {"filter[platform]": "IOS", "limit": 5}))["data"]:
        print(f"App version {version['attributes']['versionString']}: {version['attributes'].get('appStoreState')}")
    for submission in api("GET", f"/v1/apps/{apps[0]['id']}/reviewSubmissions?limit=10")["data"]:
        print(f"Review submission {submission['id']}: {submission['attributes'].get('state')} ({submission['attributes'].get('platform')}, {submission['attributes'].get('submittedDate')})")
    for image in api("GET", f"/v2/inAppPurchases/{iap}/images")["data"]:
        print(f"Deleting image {image['id']} ({image['attributes'].get('fileName')}, {image['attributes'].get('state')})")
        try:
            api("DELETE", f"/v1/inAppPurchaseImages/{image['id']}")
        except RuntimeError as error:
            print(f"::warning::Could not delete it, trying the upload anyway: {error}")
    if os.environ.get("DELETE_ONLY") == "1":
        print("Deleted only.")
        return 0

    with open(sys.argv[1], "rb") as f:
        content = f.read()
    reservation = api("POST", "/v1/inAppPurchaseImages", {"data": {
        "type": "inAppPurchaseImages",
        "attributes": {"fileName": os.path.basename(sys.argv[1]), "fileSize": len(content)},
        "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap}}},
    }})["data"]
    for operation in reservation["attributes"]["uploadOperations"]:
        chunk = content[operation["offset"]:operation["offset"] + operation["length"]]
        headers = {header["name"]: header["value"] for header in operation.get("requestHeaders", [])}
        request = urllib.request.Request(operation["url"], data=chunk, method=operation["method"], headers=headers)
        with urllib.request.urlopen(request):
            pass
    api("PATCH", f"/v1/inAppPurchaseImages/{reservation['id']}", {"data": {
        "type": "inAppPurchaseImages",
        "id": reservation["id"],
        "attributes": {"uploaded": True, "sourceFileChecksum": hashlib.md5(content).hexdigest()},
    }})

    state = None
    for _ in range(60):
        time.sleep(5)
        state = api("GET", f"/v1/inAppPurchaseImages/{reservation['id']}")["data"]["attributes"].get("state")
        print(f"Image state: {state}")
        if state not in {"AWAITING_UPLOAD", "UPLOAD_COMPLETE", "PROCESSING"}:
            break
    if state == "FAILED":
        print("::error::App Store Connect could not process the image.")
        return 1
    print("Done.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
