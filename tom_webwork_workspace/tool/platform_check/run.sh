#!/bin/bash
# The Workspace browser on Linux, run from this machine — no other host
# involved (D36 §2.2, §3.4): Flutter in a Linux container runs the package
# suite and the desktop app itself under Xvfb — the GTK folder picker answered
# with xdotool, a delete to the trash, a file written outside the app reaching
# the tree, every preset.
#
#   tool/platform_check/run.sh
#
# The file system underneath — atomic writes, the watch, the trash and the
# Windows Recycle Bin — is checked on Linux and Windows by tom_forge_core's
# own `tool/platform_check/run.sh`.
#
# Started by hand, like every check in this repository. Needs Docker and the
# Flutter this checkout builds with. The image webwork-platform-linux is only
# for this run: it is removed by name when the run ends, passed or failed (the
# build cache keeps its layers, so the next build is quick).
set -eo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
PKG="$(cd "$HERE/../.." && pwd)"
# The workspace container root: the package is tom_ai/modules_forge/<package>.
ROOT="$(cd "$PKG/../../.." && pwd)"
OUT="$PKG/testlog/platform_check"
mkdir -p "$OUT"

FLUTTER_VERSION="$(flutter --version 2>/dev/null | sed -n 's/^Flutter \([^ ]*\).*/\1/p')"
echo "Flutter $FLUTTER_VERSION"
python3 "$HERE/closure.py" "$ROOT" \
  "$PKG" "$ROOT/app_webwork/tom_webwork_app" \
  > "$OUT/closure.txt"
[ -s "$OUT/closure.txt" ] || { echo "closure.py found no packages" >&2; exit 1; }

docker build -q --build-arg FLUTTER_VERSION="$FLUTTER_VERSION" \
  -t webwork-platform-linux "$HERE/linux" >/dev/null
trap 'docker rmi webwork-platform-linux >/dev/null 2>&1' EXIT
echo "== linux"
# The packages travel as one archive copied into the container, the payload
# beside it: reading them through a bind mount costs a round trip per file on
# Docker for Mac (about two files a second, measured 2026-12-30), and a
# `docker cp` needs no file sharing at all. The archive holds each package's
# files git does not ignore, as a clone has them: a pattern such as `build`
# would also drop committed assets (pdf.js's `build/` folder).
(cd "$ROOT" && while read -r entry; do
  if [ -f "$entry" ]; then
    echo "$entry"
  else
    git -C "$entry" ls-files --cached --others --exclude-standard |
      while read -r file; do
        if [ -e "$entry/$file" ] || [ -L "$entry/$file" ]; then
          echo "$entry/$file"
        fi
      done
  fi
done < "$OUT/closure.txt") > "$OUT/files.txt"
(cd "$ROOT" && COPYFILE_DISABLE=1 tar -cf "$OUT/packages.tar" --no-xattrs \
  -T "$OUT/files.txt")
CONTAINER="$(docker create webwork-platform-linux bash /platform/check.sh)"
trap 'docker rm -f "$CONTAINER" >/dev/null 2>&1; docker rmi webwork-platform-linux >/dev/null 2>&1; rm -f "$OUT/packages.tar" "$OUT/files.txt"' EXIT
docker cp "$HERE/linux" "$CONTAINER:/platform"
docker cp "$OUT/packages.tar" "$CONTAINER:/packages.tar"
docker start -a "$CONTAINER" 2>&1 | tee "$OUT/linux.log"
