#!/bin/sh
# Tags the current commit with the version in the code. Pushes nothing.
set -eu
cd "$(dirname "$0")/.."

version=$(sed -n 's/.*sdkVersion = "\([0-9]*\.[0-9]*\.[0-9]*\)".*/\1/p' Sources/Lynq/LynqCheckoutViewController.swift)
fail() { echo "error: $1" >&2; exit 1; }

[ -n "$version" ] || fail "no sdkVersion found"
[ "$(git branch --show-current)" = main ] || fail "not on main"
[ -z "$(git status --porcelain)" ] || fail "there are uncommitted changes"
git fetch --quiet --tags origin main
git merge-base --is-ancestor origin/main HEAD || fail "main is behind origin/main"
! git rev-parse --quiet --verify "refs/tags/$version" >/dev/null || fail "$version is already tagged"

Scripts/test.sh
git tag --annotate "$version" --message "release $version"
echo "Tagged $version. Publish it with: git push --follow-tags"
