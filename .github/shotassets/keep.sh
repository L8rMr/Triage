url="https://x-access-token:$TOKEN@github.com/$GITHUB_REPOSITORY.git"
for try in 1 2 3 4; do
  rm -rf /tmp/k; git clone -q --depth 1 --branch ux-shots-out "$url" /tmp/k 2>/dev/null || { mkdir /tmp/k; git -C /tmp/k init -q -b ux-shots-out; git -C /tmp/k remote add origin "$url"; }
  rm -rf /tmp/k/$1; cp -R out/$1 /tmp/k/$1; cd /tmp/k; git add -A
  git -c user.name="Alen Lvovich" -c user.email="L8rMr@users.noreply.github.com" commit -qm "Every $1 screen" || exit 0
  git push -q origin ux-shots-out && exit 0; cd - >/dev/null; sleep 5
done; exit 1
