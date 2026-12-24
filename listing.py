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
