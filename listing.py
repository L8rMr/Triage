import sys, json
from asc import *
if sys.argv[1] == "read":
    for v in get(f"/apps/{app()}/appStoreVersions?limit=4")["data"]:
        a = v["attributes"]; print("VERSION", a["versionString"], a["appVersionState"], a["releaseType"])
        if a["versionString"] in ("1.1.18",):
            for l in get(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]:
                print("LOC", json.dumps(l["attributes"], ensure_ascii=False))
                for s in get(f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?include=appScreenshots")["data"]:
                    print("SET", s["attributes"]["screenshotDisplayType"], len(s["relationships"]["appScreenshots"]["data"]))
            r = go("GET", f"/appStoreVersions/{v['id']}/appStoreReviewDetail"); 
            if r: print("REVIEW has notes:", bool((r["data"]["attributes"] or {}).get("notes")), "chars", len((r["data"]["attributes"] or {}).get("notes") or ""))
    for i in get(f"/apps/{app()}/appInfos")["data"]:
        print("INFO", i["attributes"].get("state"), i["attributes"].get("appStoreState"))
        for l in get(f"/appInfos/{i['id']}/appInfoLocalizations")["data"]:
            a = l["attributes"]; print("NAME", a["locale"], a["name"], "|", a["subtitle"])
if sys.argv[1] == "ship":
    # Makes 1.1.15: name, subtitle, keywords, description, What's New, screenshots, and build, then sends it to App Review.
    # Does nothing at all while 1.1.14 is still with Apple or waiting to be released.
    import glob, hashlib, os
    from text import *
    LIVE = ("READY_FOR_DISTRIBUTION", "REPLACED_WITH_NEW_VERSION")
    vs = get(f"/apps/{app()}/appStoreVersions?filter[platform]=IOS&limit=6")["data"]
    st = {x["attributes"]["versionString"]: x["attributes"]["appVersionState"] for x in vs}; print("STATE", st)
    old = next((x for x in vs if x["attributes"]["versionString"] != V and x["attributes"]["appVersionState"] not in LIVE), None)
    v = next((x for x in vs if x["attributes"]["versionString"] == V), None)
    EDITABLE = ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED")
    if v and v["attributes"]["appVersionState"] not in EDITABLE: print("STOP: already", st[V]); raise SystemExit(0)
    # the new build has to be finished at Apple before the old version gives up its place in line
    for _ in range(50):      # Apple takes a while to process an upload
        bs = get(f"/builds?filter[app]={app()}&filter[preReleaseVersion.version]={V}&sort=-uploadedDate&limit=5")["data"]
        b = next((x for x in bs[:1] if x["attributes"]["processingState"] == "VALID" and not x["attributes"]["expired"]), None)      # the newest one only, never an older one that finished first
        if b: break
        time.sleep(30)
    if not b: print("NO BUILD YET", [x["attributes"]["processingState"] for x in bs], "- setting up the listing only")
    if b and b["attributes"].get("usesNonExemptEncryption") is None: print("NOTE: export compliance not answered on the build")
    if old: print("NOT YET:", old["attributes"]["versionString"], "is", old["attributes"]["appVersionState"]); raise SystemExit(0)
    v = v or must(go("POST", "/appStoreVersions", json={"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": V, "releaseType": "AFTER_APPROVAL"},
                                                      "relationships": {"app": {"data": {"type": "apps", "id": app()}}}}}))["data"]
    patch = lambda kind, id, **a: must(go("PATCH", f"/{kind}/{id}", json={"data": {"type": kind, "id": id, "attributes": a}}))
    if b: must(go("PATCH", f"/appStoreVersions/{v['id']}/relationships/build", json={"data": {"type": "builds", "id": b["id"]}})); print("BUILD", b and b["attributes"]["version"], b and b["attributes"]["uploadedDate"])
    info = next(i for i in get(f"/apps/{app()}/appInfos")["data"] if i["attributes"].get("state") not in LIVE)
    for l in get(f"/appInfos/{info['id']}/appInfoLocalizations")["data"]:
        n = NAME.get(l["attributes"]["locale"])
        if n: patch("appInfoLocalizations", l["id"], name=n[0], subtitle=n[1])
    for l in get(f"/appStoreVersions/{v['id']}/appStoreVersionLocalizations")["data"]:
        loc = l["attributes"]["locale"]; d = l["attributes"]["description"]
        for a, z in EDITS.get(loc, []):
            if z in d: continue
            if a not in d: print("STOP: the live description changed:", a[:50]); raise SystemExit(1)
            d = d.replace(a, z, 1)
        assert len(d) <= 4000
        w = {"description": d, "whatsNew": NEW[loc]}
        if loc in KEYWORDS: w["keywords"] = KEYWORDS[loc]
        if loc in PROMO: w["promotionalText"] = PROMO[loc]
        patch("appStoreVersionLocalizations", l["id"], **w)
        if loc != "en-US": continue
        # each set is put up again only if it changed
        sets = get(f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?include=appScreenshots")["data"]
        for kind, where in (("APP_IPHONE_67", "shots"), ("APP_IPAD_PRO_3GEN_129", "ipad")):
            files = sorted(glob.glob(where + "/*.png")); assert files and len(files) <= 10, where
            big = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == kind), None)
            if big:
                old = big["relationships"]["appScreenshots"]["data"]
                up = [get(f"/appScreenshots/{x['id']}")["data"]["attributes"] for x in old]
                if [(u["fileName"], u["assetDeliveryState"]["state"], u.get("sourceFileChecksum")) for u in up] == [(os.path.basename(f), "COMPLETE", hashlib.md5(open(f, "rb").read()).hexdigest()) for f in files]:
                    print("SCREENSHOTS already up", kind, len(up)); continue
                for x in old: must(go("DELETE", f"/appScreenshots/{x['id']}"))
            else:
                big = must(go("POST", "/appScreenshotSets", json={"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": kind},
                           "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": l["id"]}}}}}))["data"]
            ids = []
            for f in files:
                raw = open(f, "rb").read()
                s = must(go("POST", "/appScreenshots", json={"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(raw)},
                         "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": big["id"]}}}}}))["data"]
                for o in s["attributes"]["uploadOperations"]:
                    r = requests.request(o["method"], o["url"], headers={h["name"]: h["value"] for h in o["requestHeaders"]}, data=raw[o["offset"]:o["offset"] + o["length"]]); r.raise_for_status()
                patch("appScreenshots", s["id"], uploaded=True, sourceFileChecksum=hashlib.md5(raw).hexdigest()); ids.append(s["id"])
            for _ in range(40):
                got = {i: get(f"/appScreenshots/{i}")["data"]["attributes"]["assetDeliveryState"]["state"] for i in ids}
                if set(got.values()) == {"COMPLETE"}: break
                if "FAILED" in got.values(): print("STOP: a screenshot failed", kind, got); raise SystemExit(1)
                time.sleep(10)
            else: print("STOP: screenshots still processing"); raise SystemExit(1)
            must(go("PATCH", f"/appScreenshotSets/{big['id']}/relationships/appScreenshots", json={"data": [{"type": "appScreenshots", "id": i} for i in ids]}))
            print("SCREENSHOTS", kind, len(ids))
    if not b: print("READY: everything but the build"); raise SystemExit(0)
    subs = get(f"/reviewSubmissions?filter[app]={app()}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW")["data"]
    sub = subs[0] if subs else must(go("POST", "/reviewSubmissions", json={"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": app()}}}}}))["data"]
    items = get(f"/reviewSubmissions/{sub['id']}/items?include=appStoreVersion")["data"] if subs else []
    if any((x["relationships"].get("appStoreVersion", {}).get("data") or {}).get("id") != v["id"] for x in items): print("STOP: something else is in the submission"); raise SystemExit(1)
    if not items: must(go("POST", "/reviewSubmissionItems", json={"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}}, "appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}}))
    a = get(f"/appStoreVersions/{v['id']}?include=build"); print("CHECK", a["data"]["attributes"]["versionString"], a["data"]["attributes"]["releaseType"], [i["attributes"]["version"] for i in a.get("included", [])])
    for l in get(f"/appInfos/{info['id']}/appInfoLocalizations")["data"]: print("CHECK", l["attributes"]["locale"], l["attributes"]["name"], "|", l["attributes"]["subtitle"])
    print("SUBMITTED", patch("reviewSubmissions", sub["id"], submitted=True)["data"]["attributes"]["state"])

if sys.argv[1] == "release":
    # puts an approved version on the App Store:  release <version>
    want = sys.argv[2]
    v = next(x for x in get(f"/apps/{app()}/appStoreVersions?filter[platform]=IOS&limit=6")["data"] if x["attributes"]["versionString"] == want)
    print("BEFORE", want, v["attributes"]["appVersionState"])
    if v["attributes"]["appVersionState"] != "PENDING_DEVELOPER_RELEASE": print("STOP: not waiting for release"); raise SystemExit(0)
    must(go("POST", "/appStoreVersionReleaseRequests", json={"data": {"type": "appStoreVersionReleaseRequests", "relationships": {"appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}}))
    for _ in range(40):
        s = get(f"/appStoreVersions/{v['id']}")["data"]["attributes"]["appVersionState"]; print("NOW", want, s)
        if s == "READY_FOR_DISTRIBUTION": break
        time.sleep(15)
if sys.argv[1] == "auto":
    # an approved version goes on the App Store by itself:  auto <version>
    v = next(x for x in get(f"/apps/{app()}/appStoreVersions?filter[platform]=IOS&limit=6")["data"] if x["attributes"]["versionString"] == sys.argv[2])
    a = must(go("PATCH", f"/appStoreVersions/{v['id']}", json={"data": {"type": "appStoreVersions", "id": v["id"], "attributes": {"releaseType": "AFTER_APPROVAL"}}}))["data"]["attributes"]
    print("NOW", a["versionString"], a["appVersionState"], a["releaseType"])
    for p in get(f"/apps/{app()}/inAppPurchasesV2?limit=20")["data"]:
        print("CHECK iap", p["attributes"]["name"], p["attributes"]["productId"], p["attributes"]["state"])
        for l in go("GET", f"/../v2/inAppPurchases/{p['id']}/inAppPurchaseLocalizations")["data"]: print("CHECK  ", l["attributes"]["locale"], l["attributes"]["name"], "|", l["attributes"]["description"], l["attributes"]["state"])
