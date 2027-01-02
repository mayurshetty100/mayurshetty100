#!/usr/bin/env bash
set -euo pipefail

: "${GH_USER:?GH_USER must be set}"

fetch_url() {
  curl --fail --silent --show-error --location \
    --retry 3 --retry-all-errors --retry-delay 2 \
    --connect-timeout 10 --max-time 30 \
    -H "Accept: application/vnd.github+json" \
    -H "Authorization: Bearer ${GITHUB_TOKEN:-}" \
    -H "X-GitHub-Api-Version: 2022-11-28" \
    "$1"
}

current_value() {
  local file="$1"
  local value

  value=$(sed -nE '/font-size="28"/,/<\/text>/{s/^[[:space:]]*([0-9]+)\+?$/\1/p;}' "$file" | head -n 1)
  [[ "$value" =~ ^[0-9]+$ ]] || return 1
  printf '%s\n' "$value"
}

fetch_followers() {
  local response
  local value

  response=$(fetch_url "https://api.github.com/users/${GH_USER}") || return 1
  value=$(jq -er 'if (.followers | type) == "number" then .followers else error("missing numeric followers") end' <<<"$response") || return 1
  printf '%s\n' "$value"
}

fetch_stars() {
  local page=1
  local total=0
  local response
  local page_count
  local page_stars

  while :; do
    response=$(fetch_url "https://api.github.com/users/${GH_USER}/repos?per_page=100&type=owner&page=${page}") || return 1
    jq -e 'type == "array" and all(.[]; (.stargazers_count | type) == "number")' <<<"$response" >/dev/null || return 1

    page_count=$(jq 'length' <<<"$response")
    [[ "$page_count" -gt 0 ]] || break

    page_stars=$(jq '[.[].stargazers_count] | add // 0' <<<"$response")
    total=$((total + page_stars))
    [[ "$page_count" -eq 100 ]] || break
    page=$((page + 1))
  done

  printf '%s\n' "$total"
}

fetch_views() {
  local svg
  local value

  svg=$(curl --fail --silent --show-error --location \
    --retry 3 --retry-all-errors --retry-delay 2 \
    --connect-timeout 10 --max-time 30 \
    "https://komarev.com/ghpvc/?username=${GH_USER}&style=flat") || return 1
  value=$(grep -oE '>[0-9]+<' <<<"$svg" | tail -n 1 | tr -cd '0-9')
  [[ "$value" =~ ^[0-9]+$ ]] || return 1
  printf '%s\n' "$value"
}

resolve_value() {
  local label="$1"
  local file="$2"
  local fetch_function="$3"
  local value

  if value=$("$fetch_function"); then
    printf '%s\n' "$value"
    return
  fi

  echo "::warning::Could not refresh ${label}; keeping the last value in ${file}."
  current_value "$file"
}

VIEWS=$(resolve_value "profile views" "assets/stat-views.svg" fetch_views)
FOLLOWERS=$(resolve_value "followers" "assets/stat-followers.svg" fetch_followers)
STARS=$(resolve_value "repository stars" "assets/stat-stars.svg" fetch_stars)

echo "Followers: $FOLLOWERS"
echo "Stars: $STARS"
echo "Views: $VIEWS"

sed -i -E '/font-size="28"/,/<\/text>/{s/^[[:space:]]*[0-9]+\+?$/    '"${VIEWS}"'+/}' assets/stat-views.svg
sed -i -E '/font-size="28"/,/<\/text>/{s/^[[:space:]]*[0-9]+\+?$/    '"${FOLLOWERS}"'/}' assets/stat-followers.svg
sed -i -E '/font-size="28"/,/<\/text>/{s/^[[:space:]]*[0-9]+\+?$/    '"${STARS}"'/}' assets/stat-stars.svg
