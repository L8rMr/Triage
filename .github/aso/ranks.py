"""Daily App Store keyword ranks for Triage for iPhone. Appends to ranks.csv on the aso-ranks branch and writes README.md
with today's table and the change since the last check. Uses Apple's public iTunes Search API; no keys."""
import csv, datetime, json, os, time, urllib.parse, urllib.request

APP_ID = 6839702521
COUNTRIES = ["us", "mx"]
HERE = os.path.dirname(__file__)
OUT = os.environ.get("OUT", ".")
words = [l.strip() for l in open(os.path.join(HERE, "keywords.txt")) if l.strip() and not l.startswith("#")]
today = datetime.date.today().isoformat()

def rank(term, country):
    q = urllib.parse.urlencode({"term": term, "country": country, "entity": "software", "limit": 200})
    for attempt in range(3):
        try:
            with urllib.request.urlopen("https://itunes.apple.com/search?" + q, timeout=30) as r:
                ids = [x.get("trackId") for x in json.load(r)["results"]]
            return ids.index(APP_ID) + 1 if APP_ID in ids else None
        except Exception:
            time.sleep(5 * (attempt + 1))
    return "error"

path = os.path.join(OUT, "ranks.csv")
old = list(csv.DictReader(open(path))) if os.path.exists(path) else []
last = {}
for r in old: last[(r["country"], r["keyword"])] = r["rank"]
rows = []
for c in COUNTRIES:
    for w in words:
        rows.append({"date": today, "country": c, "keyword": w, "rank": "" if (k := rank(w, c)) is None else k})
        time.sleep(3)   # Apple allows about 20 lookups a minute
new = not os.path.exists(path)
with open(path, "a", newline="") as f:
    wr = csv.DictWriter(f, fieldnames=["date", "country", "keyword", "rank"])
    if new: wr.writeheader()
    wr.writerows(rows)

def show(v): return "not in top 200" if v in ("", None) else str(v)
def move(a, b):
    try: a, b = int(a), int(b)
    except (TypeError, ValueError): return "new" if b not in ("", None, "error") and a in ("", None) else ""
    return f"up {a - b}" if b < a else f"down {b - a}" if b > a else "same"
lines = [f"# Triage for iPhone: App Store keyword ranks", "", f"Checked {today}. Lower is better. Full history in ranks.csv.", ""]
for c in COUNTRIES:
    lines += [f"## {c.upper()}", "", "| Search | Rank | Since last check |", "|---|---|---|"]
    for r in [r for r in rows if r["country"] == c]:
        lines.append(f"| {r['keyword']} | {show(r['rank'])} | {move(last.get((c, r['keyword'])), r['rank'])} |")
    lines.append("")
open(os.path.join(OUT, "README.md"), "w").write("\n".join(lines))
print("\n".join(lines))
