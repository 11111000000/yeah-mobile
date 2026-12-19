#!/usr/bin/env bash
# Download statistics, house style: every number carries the date and
# the command that measured it.  Run weekly; append the output to the
# evidence journal, or a number becomes a memory.
# Usage: ./scripts/download-stats.sh
set -euo pipefail
REPO_MOBILE=11111000000/yeah-mobile
REPO_CORE=11111000000/yeah

echo "# measured $(date -u +%Y-%m-%dT%H:%M:%SZ)"
echo
echo "## release assets (gh api repos/$REPO_MOBILE/releases --jq ...)"
gh api "repos/$REPO_MOBILE/releases" --jq '.[] | .tag_name as $t | .assets[] | [$t, .name, (.download_count | tostring)] | @tsv' |
  awk -F'\t' '{print; s+=$3} END {print "TOTAL\t\t" s}'
echo
echo "## git clones of the core, 14 days (gh api repos/$REPO_CORE/traffic/clones)"
gh api "repos/$REPO_CORE/traffic/clones" --jq '"count=" + (.count|tostring) + " uniques=" + (.uniques|tostring)'
echo
echo "## views of the mobile repo, 14 days (gh api repos/$REPO_MOBILE/traffic/views)"
gh api "repos/$REPO_MOBILE/traffic/views" --jq '"count=" + (.count|tostring) + " uniques=" + (.uniques|tostring)'
