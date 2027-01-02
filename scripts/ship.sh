#!/usr/bin/env bash
# Merge a pull request into master, only if every check on it passed.
#
#   scripts/ship.sh <number>     (or: make ship PR=<number>)
#
# Merging is the whole deploy: a push to master runs rebuild.yml, which
# builds, scans and publishes the image, and the homelab pulls it overnight.
# Refuses a draft, a PR into another branch, and any check that failed, is still
# running or never ran: "no checks" is not "green". The merge names the commit
# that was checked, so a push made since is refused.
set -Eeuo pipefail

die() { echo "ship: $*" >&2; exit 1; }

repo="${SHIP_REPO:-mattew124/FlareSolverr}"
pr="${1:-}"
[[ "$pr" =~ ^[0-9]+$ ]] || die "usage: scripts/ship.sh <number>"
# One merge at a time across checkouts, where the machine has a queue for it.
if [ -z "${SHIP_QUEUED:-}" ] && command -v ship-queue >/dev/null 2>&1; then
    exec ship-queue --repo "$repo" --pr "$pr" -- "$0" "$@"
fi

info="$(gh api "repos/$repo/pulls/$pr")" || die "can't read PR #$pr"
[ "$(jq -r .state <<<"$info")" = open ] || die "PR #$pr is not open"
[ "$(jq -r .draft <<<"$info")" = false ] || die "PR #$pr is a draft"
[ "$(jq -r .base.ref <<<"$info")" = master ] || die "PR #$pr does not target master"
head="$(jq -r .head.sha <<<"$info")"

checks="$(gh api "repos/$repo/commits/$head/check-runs?per_page=100")" || die "can't read the checks"
[ "$(jq '.check_runs | length' <<<"$checks")" -gt 0 ] || die "no checks ran on ${head:0:7}, so it isn't green"
# "Publish" is skipped on a pull request by design; skipped is not a failure.
bad="$(jq -r '.check_runs[] | select(.conclusion != "success" and .conclusion != "skipped") | "  \(.name): \(.conclusion // .status)"' <<<"$checks")"
[ -z "$bad" ] || die "not green, not merging PR #$pr:
$bad"

gh api -X PUT "repos/$repo/pulls/$pr/merge" -f merge_method=squash -f sha="$head" --jq .message \
    || die "merge refused"
echo "ship: PR #$pr merged; rebuild.yml now builds and publishes the image."
