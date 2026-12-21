#!/usr/bin/env bash
# After a release: point the site's download tile at the new file, so triage.fyi always hands out the current version.
#   site_link.sh MAC_DMG_URL https://github.com/L8rMr/Triage/releases/download/v1.2.0/Triage-1.2.0.dmg
# Needs GH_TOKEN (contents: write). Rewrites one `const NAME = '…';` line in config.js on the site branch.
set -euo pipefail
name="$1"; url="$2"
case "$url" in https://github.com/L8rMr/Triage/releases/download/*) ;; *) echo "not a release URL: $url"; exit 1 ;; esac
repo="https://x-access-token:${GH_TOKEN}@github.com/${GITHUB_REPOSITORY}.git"
for try in 1 2 3; do
  rm -rf sitecfg
  git clone -q --depth 1 --branch site "$repo" sitecfg
  cd sitecfg
  grep -q "^const ${name} = '" config.js || { echo "config.js has no ${name}"; exit 1; }
  sed -i.bak -E "s#^(const ${name} = ')[^']*(')#\\1${url}\\2#" config.js && rm -f config.js.bak
  if git diff --quiet; then echo "site already links ${url}"; exit 0; fi
  git -c user.name="Alen Lvovich" -c user.email="L8rMr@users.noreply.github.com" commit -qam "Site: download ${url##*/download/}"
  if git push -q origin site; then echo "site now links ${url}"; exit 0; fi
  cd ..; sleep 5
done
exit 1
