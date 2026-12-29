#!/bin/sh
# Plays R20's orders on the app's own store, built for the Mac: a person's two phones and a pretend server (app/Sources/MarkCases).
set -eu
here=$(cd "$(dirname "$0")" && pwd)/app
work=$(mktemp -d "${TMPDIR:-/tmp}/r20.XXXXXX")
trap 'rm -rf "$work"' EXIT

mkdir "$work/bin"
program=$(sh "$here/build.sh" MarkCases "$work/bin")
# The app's code reads its settings and folders from the home folder, so the run gets an empty one.
mkdir "$work/home"
CFFIXED_USER_HOME="$work/home" TMPDIR="$work/home/" "$program"
