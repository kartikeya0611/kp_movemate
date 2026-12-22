#!/usr/bin/env bash
# Downloads one thumbnail per plan exercise into data/exercise-images/<slug>.jpg (git-ignored),
# and rewrites the image table in DATA_SOURCES.md.
#
# Usage: scripts/fetch-exercise-images.sh [--force]
#   --force  re-download images that already exist
#
# Sources (see data/exercise-images.json):
#   wger  — https://wger.de (per-image licence recorded in DATA_SOURCES.md)
#   fedb  — https://github.com/yuhonas/free-exercise-db (image licence unconfirmed)
# The images are for personal use only and must never be committed: this repo is public.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/data/exercise-images"
FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

mkdir -p "$OUT"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

echo "Fetching wger catalogue…"
curl -fsSL --max-time 180 -o "$WORK/wger.json" "https://wger.de/api/v2/exerciseinfo/?limit=2000"

# Resolve every mapping row to: slug <TAB> url <TAB> source <TAB> licence <TAB> author <TAB> exercise
python3 -I - "$ROOT/data/exercise-images.json" "$WORK/wger.json" > "$WORK/rows.tsv" <<'PY'
import json, re, sys
mapping = json.load(open(sys.argv[1]))
wger = json.load(open(sys.argv[2]))["results"]
LICENCES = {1: "CC BY-SA 3.0", 2: "CC BY-SA 4.0", 3: "CC0", 4: "CC BY 4.0", 5: "ODbL"}

def slug(name):  # must match ExerciseSlug.slug in WorkoutCore
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")

by_name = {}
for ex in wger:
    for t in ex.get("translations", []):
        if t.get("language") == 2 and t.get("name"):
            by_name.setdefault(t["name"], ex)

missing = []
for row in mapping:
    name, source, ref = row["exercise"], row["source"], row["ref"]
    if source == "wger":
        ex = by_name.get(ref)
        images = (ex or {}).get("images") or []
        ranked = sorted(images, key=lambda i: (bool(i.get("is_ai_generated")), not i.get("is_main")))
        if not ranked:
            missing.append(f"{name} (wger: {ref})")
            continue
        img = ranked[0]
        url = (img.get("thumbnails") or {}).get("medium") or img["image"]
        licence = LICENCES.get(img.get("license"), f"wger licence {img.get('license')}")
        author = img.get("license_author") or "unknown"
    elif source == "fedb":
        url = f"https://raw.githubusercontent.com/yuhonas/free-exercise-db/main/exercises/{ref}/0.jpg"
        licence, author = "Unconfirmed (see free-exercise-db README)", "free-exercise-db"
    else:
        missing.append(f"{name} (unknown source {source})")
        continue
    print("\t".join([slug(name), url, source, licence, author, name]))

if missing:
    sys.stderr.write("Could not resolve:\n  " + "\n  ".join(missing) + "\n")
    sys.exit(1)
PY

present=0; downloaded=0
while IFS=$'\t' read -r slug url source licence author exercise; do
  dest="$OUT/$slug.jpg"
  if [[ -f "$dest" && $FORCE -eq 0 ]]; then
    present=$((present + 1)); continue
  fi
  curl -fsSL --max-time 60 -o "$WORK/raw" "$url"
  sips -s format jpeg -s formatOptions 80 -Z 300 "$WORK/raw" --out "$dest" >/dev/null
  downloaded=$((downloaded + 1))
done < "$WORK/rows.tsv"

# Rewrite the generated table in DATA_SOURCES.md.
python3 -I - "$ROOT/DATA_SOURCES.md" "$WORK/rows.tsv" <<'PY'
import sys
path, rows_path = sys.argv[1], sys.argv[2]
start, end = "<!-- images:start -->", "<!-- images:end -->"
lines = ["| Exercise | Source | URL | Licence | Author |", "|---|---|---|---|---|"]
for line in open(rows_path):
    slug, url, source, licence, author, exercise = line.rstrip("\n").split("\t")
    lines.append(f"| {exercise} | {source} | {url} | {licence} | {author} |")
table = "\n".join(lines)
text = open(path).read()
head, rest = text.split(start, 1)
_, tail = rest.split(end, 1)
open(path, "w").write(f"{head}{start}\n{table}\n{end}{tail}")
PY

echo "$present present, $downloaded downloaded → $OUT"
