#!/usr/bin/env bash
# Fails when the docs disagree with the code. Run before any PR that changes
# behavior, commands, paths or docs. Exit code is the verdict.
set -uo pipefail
cd "$(dirname "$0")/.."

fail=0
bad() { echo "FAIL: $*"; fail=1; }

DOCS=(README.md CHANGELOG.md CLAUDE.md AGENTS.md docs/*.md)

# 1. Relative markdown links resolve.
for f in "${DOCS[@]}"; do
  [ -e "$f" ] || { bad "$f is missing"; continue; }
  dir=$(dirname "$f")
  while read -r link; do
    [ -e "$dir/$link" ] || bad "$f links to missing $link"
  done < <(grep -oE '\]\([^)#]+(#[^)]*)?\)' "$f" | sed -E 's/^\]\(([^)#]+).*/\1/' | grep -vE '^(https?:|mailto:)' || true)
done

# 2. Paths and file names in backticks exist. signing-identity.local is untracked by design.
while read -r p; do
  case "$p" in Scripts/signing-identity.local) continue ;; esac
  if [[ "$p" == */* ]]; then
    [ -e "$p" ] || bad "docs mention missing path $p"
  else
    [ -n "$(find Sources Tests Scripts Resources docs -name "$p" -print -quit)" ] || [ -e "$p" ] || bad "docs mention missing file $p"
  fi
done < <(grep -ohE '`[A-Za-z0-9_./-]+\.(swift|sh|mjs|plist|json|svg|png)`|`(Sources|Scripts|Resources|Tests|docs|bin)/[A-Za-z0-9_./-]+`' README.md CLAUDE.md AGENTS.md docs/*.md | tr -d '`' | sort -u)

# 3. Environment variables the docs name exist in the code.
while read -r v; do
  grep -rqF "$v" Sources Tests || bad "docs mention $v but no code reads it"
done < <(grep -ohE 'FLING_[A-Z_]+' README.md CLAUDE.md AGENTS.md docs/*.md | sort -u)

# 4. No hardcoded test counts. They go stale on the next PR.
if grep -nE '\b[0-9]{2,4}[ -](hermetic )?tests\b|tests-[0-9]+|[0-9]{2,4} passing' README.md CLAUDE.md AGENTS.md docs/*.md; then
  bad "hardcoded test count; say 'the test suite' instead"
fi

# 5. Every launcher app in the catalog is named in the README.
while read -r app; do
  grep -qF "$app" README.md || bad "README does not list launcher app $app"
done < <(grep -oE 'TVApp\(name: "[^"]+"' Sources/FlingKit/TVApp.swift | sed -E 's/.*name: "([^"]+)"/\1/')

# 6. Platform claims match the manifests.
plist_min=$(sed -nE 's#.*<key>LSMinimumSystemVersion</key><string>([0-9]+)\..*#\1#p' Resources/Info.plist)
pkg_min=$(sed -nE 's#.*\.macOS\(\.v([0-9]+)\).*#\1#p' Package.swift)
[ "$plist_min" = "$pkg_min" ] || bad "Info.plist minimum macOS $plist_min differs from Package.swift $pkg_min"
grep -q "macOS ${pkg_min}+" README.md || bad "README does not say macOS ${pkg_min}+"
tools=$(sed -nE 's#.*swift-tools-version: *([0-9]+\.[0-9]+).*#\1#p' Package.swift)
grep -q "Swift-${tools}" README.md || bad "README Swift badge does not match swift-tools-version $tools"

# 7. Every GitHub owner/repo in docs, scripts and package.json is this repo's remote.
remote=$(git remote get-url origin 2>/dev/null | sed -E 's#.*github.com[:/]([^/]+/[^/.]+)(\.git)?$#\1#')
if [ -n "$remote" ]; then
  while read -r ref; do
    [ "$ref" = "$remote" ] || bad "references $ref but origin is $remote"
  done < <(grep -ohE '(github\.com|raw\.githubusercontent\.com|github:)/?[A-Za-z0-9_-]+/fling' README.md CHANGELOG.md docs/*.md Scripts/get-fling.sh Scripts/install.mjs package.json | sed -E 's#^(github\.com|raw\.githubusercontent\.com|github:)/?##' | sort -u)
fi

# 8. Changelog keeps its Keep a Changelog skeleton.
grep -q '^## \[Unreleased\]' CHANGELOG.md || bad "CHANGELOG.md has no [Unreleased] section"
grep -q '^\[unreleased\]: ' CHANGELOG.md || bad "CHANGELOG.md has no [unreleased] compare link"

[ "$fail" -eq 0 ] && echo "docs OK"
exit "$fail"
