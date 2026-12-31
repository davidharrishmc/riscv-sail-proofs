#!/usr/bin/env bash
# identify.sh: print which sources and which tools a proof uses, so that the log of a run says what was compared
# usage: identify.sh source <name> <directory> <url> <branch> <tag or -> <full commit> [path...]
#          prints a SOURCE line, and fails if the directory is not this commit, or if a file in it (or in the paths) was changed
#        identify.sh proof
#          prints the branch, commit and date of this repository, and whether a file was changed
#        identify.sh tools <tool>...
#          prints a TOOL line with the version that each tool reports, and fails if a tool does not answer
# Copyright (C) 2026 David_Harris@hmc.edu
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
set -uo pipefail

commit_date() { TZ=UTC git -C "$1" show -s --format=%cd --date=format-local:%Y-%m-%d HEAD; } # directory; the date of the commit in UTC

version() { # tool
  local program
  command -v "$1" > /dev/null || return 1
  case $1 in
    yosys) yosys -V && yosys -Q -p 'plugin -i slang; slang_version' | grep ' revision ' ;; # yosys-slang calls itself sv-elab
    cake_lpr) # it has no option for its version
      program=$(readlink -f "$(command -v cake_lpr)")
      # only its own checkout: in a directory inside another repository, git would give the commit of that repository
      if [ "$(git -C "$(dirname "$program")" rev-parse --show-toplevel 2> /dev/null)" = "$(dirname "$program")" ]; then
        echo "commit $(git -C "$(dirname "$program")" rev-parse HEAD), $(commit_date "$(dirname "$program")")"
      else
        echo "sha256 $(sha256sum "$program" | cut -d ' ' -f 1)"
      fi ;;
    yosys-smtbmc) echo "part of Yosys" ;;
    *) "$1" --version | grep -m 1 '[0-9]' ;;
  esac
}

case ${1:-} in
  source)
    [ $# -ge 7 ] || { echo "usage: identify.sh source <name> <directory> <url> <branch> <tag or -> <full commit> [path...]" >&2; exit 1; }
    name=$2 dir=$3 url=$4 branch=$5 tag=$6 commit=$7
    shift 7
    found=$(git -C "$dir" rev-parse HEAD 2> /dev/null) || { echo "FAIL $name: $dir is not a git checkout"; exit 1; }
    # a directory inside another repository, such as an unpacked archive, would give the commit of that repository
    [ -z "$(git -C "$dir" rev-parse --show-prefix)" ] || { echo "FAIL $name: $dir is not the top of a git checkout"; exit 1; }
    [ "$found" = "$commit" ] || { echo "FAIL $name: $dir is commit $found, not $commit"; exit 1; }
    changes=$(git -C "$dir" status --porcelain -- "$@") || { echo "FAIL $name: git status fails in $dir"; exit 1; }
    [ -z "$changes" ] || { echo "FAIL $name: files in $dir were changed"; exit 1; }
    [ $# = 0 ] || paths=" in $*"
    [ "$tag" = - ] && tag="no tag" || tag="tag $tag"
    echo "SOURCE $name: $url, branch $branch, $tag, commit $commit, $(commit_date "$dir"), unchanged${paths:-}" ;;
  proof)
    here=$(cd "$(dirname "$0")" && pwd)
    if [ "$(git -C "$here" rev-parse --show-toplevel 2> /dev/null)" = "$(cd "$here" && pwd -P)" ]; then
      changes=$(git -C "$here" status --porcelain | wc -l)
      [ "$changes" = 0 ] && changes=unchanged || changes="CHANGED in $((changes)) places"
      echo "SOURCE proof: $(git -C "$here" remote get-url origin 2> /dev/null | sed 's#//[^/@]*@#//#' | grep . || echo "no remote"), branch $(git -C "$here" rev-parse --abbrev-ref HEAD)," \
        "commit $(git -C "$here" rev-parse HEAD), $(commit_date "$here"), $changes"
    else
      echo "SOURCE proof: not a git checkout, so its version is unknown"
    fi ;;
  tools)
    shift
    failed=0
    echo "RUN $(date -u '+%Y-%m-%d %H:%M UTC'), $(uname -sm)"
    for tool; do
      if text=$(version "$tool" 2>&1) && [ -n "$text" ]; then
        echo "TOOL $tool: $(echo "$text" | paste -s -d ';' - | sed 's/;/; /g')"
      else
        command -v "$tool" > /dev/null && echo "FAIL $tool does not give its version" || echo "FAIL $tool is not installed, or not on PATH"
        failed=1
      fi
    done
    exit $failed ;;
  *) sed -n '2,9s/^# //p' "$0" >&2; exit 1 ;;
esac
