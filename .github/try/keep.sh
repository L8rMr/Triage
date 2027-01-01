TAG=$(cat .github/try/TAG); mkdir -p "out/${TAG:?}"; cp .github/try/ID "out/$TAG/ID"; [ -f "out/$TAG/log.txt" ] || echo "(no log)" > "out/$TAG/log.txt"
url="https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git"; here=$PWD
for try in 1 2 3 4 5 6; do
  K=$(mktemp -d)/k; git clone -q --depth 1 --branch new-home-out "$url" "$K"; cd "$K"; git rm -rq --ignore-unmatch "$TAG"; mkdir -p "$TAG"; cp -R "$here/out/$TAG/." "$TAG/"; git add -A
  git -c user.name="Alen Lvovich" -c user.email="L8rMr@users.noreply.github.com" commit -qm "$TAG" || exit 0
  git push -q origin new-home-out && exit 0; cd "$here"; sleep $((RANDOM%8+2))
done; exit 1
