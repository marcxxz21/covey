#!/bin/bash
# Puts today's logo on the `logo` branch, which the README shows. Pass a date to try another day.
set -euo pipefail
cd "$(dirname "$0")"
today=${1:-$(TZ=Asia/Manila date +%F)}
name=$(awk -v today="$today" '!/^#/ && $1 <= today { name = $2 } END { print name }' schedule.txt)
echo "$today: $name"

tree=$(printf '100644 blob %s\tlogo.png\n' "$(git hash-object -w "$name.png")" | git mktree)
if git fetch -q --depth 1 origin logo 2>/dev/null && [[ $(git rev-parse 'FETCH_HEAD^{tree}') == "$tree" ]]; then
    echo "Already showing"
    exit
fi
git push -q --force origin "$(git commit-tree "$tree" -m "docs: show the $name logo"):refs/heads/logo"
echo "Changed"
