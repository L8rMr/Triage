import os, time, jwt, requests
API = "https://api.appstoreconnect.apple.com/v1"
_t = [0, ""]
def head():
    if time.time() - _t[0] > 480:
        _t[:] = [time.time(), jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 600, "aud": "appstoreconnect-v1"},
                                         os.environ["ASC_KEY_P8"], algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"]})]
    return {"Authorization": "Bearer " + _t[1]}
def go(m, path, **k):
    r = requests.request(m, API + path, headers=head(), **k)
    if not r.ok:
        print("PROBLEM", m, path.split("?")[0], r.status_code, [(e.get("title"), e.get("detail")) for e in r.json().get("errors", [])], [(k, [(x.get("code"), x.get("detail")) for x in v]) for e in r.json().get("errors", []) for k, v in ((e.get("meta") or {}).get("associatedErrors") or {}).items()]); return None
    return r.json() if r.content else {}
def get(path): 
    r = go("GET", path)
    if r is None: raise SystemExit(1)
    return r
def must(r):
    if r is None: raise SystemExit(1)
    return r
APP = None
def app():
    global APP
    APP = APP or get("/apps?filter[bundleId]=com.alenlvovich.triage.ios")["data"][0]["id"]
    return APP
