#!/bin/bash
# Keeps what a run has so far where anybody can read it, and not as a branch: keep.sh FOLDER NAME. Read it with:
# git fetch origin refs/logs/NAME && git show FETCH_HEAD:result.txt
set -euo pipefail
[ -n "${LOGS:-}" ] || exit 0
at=$(mktemp -d); sudo cp -r "$1/." "$at"; sudo chown -R "$(id -u)" "$at"; rm -rf "$at/.git"; cd "$at"
grep -rlIE 'vxk_[0-9a-z]+' . | xargs -r sed -i -E 's/vxk_[0-9a-z]+/(the key of a computer that is gone)/g' || true
git init -q -b log; git config user.name runner; git config user.email runner@localhost; git add .; git commit -qm "Run ${GITHUB_RUN_NUMBER:-0} of ${GITHUB_SHA:-nothing}"
git push -qf "$LOGS" "HEAD:refs/logs/$2" 2>/dev/null || { echo "the log was not kept"; exit 1; }
cd /; rm -rf "$at"
