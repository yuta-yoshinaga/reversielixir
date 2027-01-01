#!/usr/bin/env bash
# Wait until a site runs the expected commit or an older commit with identical site files.
# Usage: verify-deploy.sh <base-url> <commit-sha> [timeout-seconds]
set -euo pipefail
url=${1:?base URL is required}
want=${2:?commit SHA is required}
timeout=${3:-600}
[[ $want =~ ^[0-9a-f]{40}$ ]] || { echo "not a full commit SHA: $want" >&2; exit 2; }
root=$(git rev-parse --show-toplevel)
cd "$root"
site_files=(Dockerfile .dockerignore mix.exs mix.lock lib public)
have() { git cat-file -e "$1^{commit}" 2>/dev/null || git fetch -q origin "$1" 2>/dev/null; }
same_site() {
  [[ $1 =~ ^[0-9a-f]{40}$ ]] && have "$1" && have "$want" &&
    git diff --quiet "$1" "$want" -- "${site_files[@]}"
}
deadline=$((SECONDS + timeout))
while :; do
  got=$(curl -fsS --max-time 60 "$url/version" 2>/dev/null) || got='no answer'
  if [[ $got == "$want" ]]; then echo "$url runs $want"; exit 0; fi
  if same_site "$got"; then echo "$url runs $got, which has the same site files as $want: no deploy was needed"; exit 0; fi
  if (( SECONDS >= deadline )); then echo "$url runs '$got', want $want" >&2; exit 1; fi
  sleep 10
done
