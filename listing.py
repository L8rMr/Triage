import sys, json
from asc import *
if sys.argv[1] == "read":
    for v in get(f"/apps/{app()}/appStoreVersions?limit=4")["data"]:
        a = v["attributes"]; print("VERSION", a["versionString"], a["appVersionState"], a["releaseType"])
        if a["versionString"] in ("1.1.14",):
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
    if any(s not in LIVE for n, s in st.items() if n != V): 
        for l in get(f"/appStoreVersions/{vs[0]['id']}/appStoreVersionLocalizations")["data"]:
            for a, z in EDITS.get(l["attributes"]["locale"], []): print("TEXT", l["attributes"]["locale"], "ok" if a in l["attributes"]["description"] or z in l["attributes"]["description"] else "MISSING", a[:40])
        print("NOT YET: an earlier version isn't live"); raise SystemExit(0)
    v = next((x for x in vs if x["attributes"]["versionString"] == V), None)
    if v and v["attributes"]["appVersionState"] not in ("PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED"): print("STOP: already", st[V]); raise SystemExit(0)
    bs = get(f"/builds?filter[app]={app()}&filter[preReleaseVersion.version]={V}&sort=-uploadedDate&limit=5")["data"]
    b = next((x for x in bs if x["attributes"]["processingState"] == "VALID" and not x["attributes"]["expired"]), None)
    if not b: print("STOP: no finished", V, "build"); raise SystemExit(1)
    v = v or must(go("POST", "/appStoreVersions", json={"data": {"type": "appStoreVersions", "attributes": {"platform": "IOS", "versionString": V, "releaseType": "MANUAL"},
                                                      "relationships": {"app": {"data": {"type": "apps", "id": app()}}}}}))["data"]
    patch = lambda kind, id, **a: must(go("PATCH", f"/{kind}/{id}", json={"data": {"type": kind, "id": id, "attributes": a}}))
    must(go("PATCH", f"/appStoreVersions/{v['id']}/relationships/build", json={"data": {"type": "builds", "id": b["id"]}})); print("BUILD", b["attributes"]["version"])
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
        # the new set goes up first and is checked, then the old dark one goes
        sets = get(f"/appStoreVersionLocalizations/{l['id']}/appScreenshotSets?include=appScreenshots")["data"]
        big = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == "APP_IPHONE_67"), None)
        if big:
            for x in big["relationships"]["appScreenshots"]["data"]: must(go("DELETE", f"/appScreenshots/{x['id']}"))
        else:
            big = must(go("POST", "/appScreenshotSets", json={"data": {"type": "appScreenshotSets", "attributes": {"screenshotDisplayType": "APP_IPHONE_67"},
                       "relationships": {"appStoreVersionLocalization": {"data": {"type": "appStoreVersionLocalizations", "id": l["id"]}}}}}))["data"]
        ids = []
        for f in sorted(glob.glob("shots/*.png")):
            raw = open(f, "rb").read()
            s = must(go("POST", "/appScreenshots", json={"data": {"type": "appScreenshots", "attributes": {"fileName": os.path.basename(f), "fileSize": len(raw)},
                     "relationships": {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": big["id"]}}}}}))["data"]
            for o in s["attributes"]["uploadOperations"]:
                r = requests.request(o["method"], o["url"], headers={h["name"]: h["value"] for h in o["requestHeaders"]}, data=raw[o["offset"]:o["offset"] + o["length"]]); r.raise_for_status()
            patch("appScreenshots", s["id"], uploaded=True, sourceFileChecksum=hashlib.md5(raw).hexdigest()); ids.append(s["id"])
        for _ in range(40):
            got = {i: get(f"/appScreenshots/{i}")["data"]["attributes"]["assetDeliveryState"]["state"] for i in ids}
            if set(got.values()) == {"COMPLETE"}: break
            if "FAILED" in got.values(): print("STOP: a screenshot failed", got); raise SystemExit(1)
            time.sleep(10)
        else: print("STOP: screenshots still processing"); raise SystemExit(1)
        must(go("PATCH", f"/appScreenshotSets/{big['id']}/relationships/appScreenshots", json={"data": [{"type": "appScreenshots", "id": i} for i in ids]}))
        for s in sets:
            if s["id"] != big["id"]: must(go("DELETE", f"/appScreenshotSets/{s['id']}")); print("REMOVED old set", s["attributes"]["screenshotDisplayType"])
        print("SCREENSHOTS", len(ids))
    subs = get(f"/reviewSubmissions?filter[app]={app()}&filter[platform]=IOS&filter[state]=READY_FOR_REVIEW")["data"]
    sub = subs[0] if subs else must(go("POST", "/reviewSubmissions", json={"data": {"type": "reviewSubmissions", "attributes": {"platform": "IOS"}, "relationships": {"app": {"data": {"type": "apps", "id": app()}}}}}))["data"]
    items = get(f"/reviewSubmissions/{sub['id']}/items?include=appStoreVersion")["data"] if subs else []
    if any((x["relationships"].get("appStoreVersion", {}).get("data") or {}).get("id") != v["id"] for x in items): print("STOP: something else is in the submission"); raise SystemExit(1)
    if not items: must(go("POST", "/reviewSubmissionItems", json={"data": {"type": "reviewSubmissionItems", "relationships": {
        "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sub["id"]}}, "appStoreVersion": {"data": {"type": "appStoreVersions", "id": v["id"]}}}}}))
    print("SUBMITTED", patch("reviewSubmissions", sub["id"], submitted=True)["data"]["attributes"]["state"])
