#!/bin/sh
# Called by the last step of each scheduled workflow, which runs only
# when an earlier step failed. Writes the failure into the open issue
# whose title is exactly the workflow's, or opens that issue. A person
# closing the issue while the workflow still fails makes the next failure
# open another.
#
#   GH_TOKEN=... GH_REPO=OWNER/NAME GITHUB_RUN_ID=... \
#     sh report-failure.sh WORKFLOW RUN_URL
#
# The caller gives the step a time limit, so that no request of gh waits
# forever.
set -eu

workflow=$1
run=$2
title="The $workflow workflow can't finish"

echo "Reading the failed steps of run $GITHUB_RUN_ID" >&2
steps=$(gh run view "$GITHUB_RUN_ID" --json jobs --jq '[.jobs[].steps[] | select(.conclusion == "failure") | .name] | join(", ")') || steps=""
if [ -n "$steps" ]; then
  what="failed at: $steps."
else
  what="failed."
fi

echo "Listing the open issues" >&2
tab=$(printf '\t')
number=$(gh issue list --state open --limit 1000 --json number,title --jq '.[] | [.number, .title] | @tsv' |
  while IFS=$tab read -r each each_title; do
    if [ "$each_title" = "$title" ]; then
      echo "$each"
      break
    fi
  done)

if [ -n "$number" ]; then
  echo "Commenting on issue $number: $title" >&2
  gh issue comment "$number" --body "$run $what"
else
  echo "Opening an issue: $title" >&2
  gh issue create --title "$title" --body "$run $what

Its next run tries again. While this issue is open, each run that fails comments here."
fi
