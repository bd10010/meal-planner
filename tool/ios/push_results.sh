#!/bin/bash
# Puts results/ on the branch `ios-results`, for `git fetch`. Called by
# .github/workflows/ios.yml, whether the walk worked or not.
set -uo pipefail
mkdir -p results
# What the build changed in the project (the first `pod install` does), so it
# can be committed.
git add -N ios
git diff -- ios pubspec.lock > results/project-changes.patch
cp ~/Library/Logs/DiagnosticReports/Runner*.ips results/ 2> /dev/null

work=$(mktemp -d)
if git fetch -q --depth 1 origin ios-results; then
  git worktree add -q "$work/r" FETCH_HEAD
else
  git worktree add -q --detach "$work/r"
  git -C "$work/r" checkout -q --orphan ios-results
fi
git -C "$work/r" rm -rqf . > /dev/null 2>&1
cp -R results/. "$work/r/"
cd "$work/r" || exit 1
git add -A
git -c user.name="iPhone build" -c user.email="ios-build@users.noreply.github.com" \
  commit -q --allow-empty -m "Results of ${GITHUB_SHA:-?}"
git push -q origin HEAD:refs/heads/ios-results
