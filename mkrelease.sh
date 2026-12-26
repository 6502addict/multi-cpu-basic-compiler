#!/bin/sh
# Build the binary packages of basc, the BASIC compiler from the committed files only,
# so that nothing which is not published can get into them.
#
# usage, at the root of the repository :   ./mkrelease.sh 1.0
#
# The Linux package holds bin/, lib/ and share/doc/.  To install it in ~/bin
# and ~/lib :
#
#       tar -xzf basc-1.0-linux-x86_64.tar.gz -C ~ --strip-components=1
#
# The Windows package holds the folder win32-retro-tools : retro-tools, basc and
# plm8 can all be unzipped at the same place.
#
# The Windows package is built only when the cross compiler and zip are there
# (sudo apt install mingw-w64 zip).

set -e

VERSION=${1:?usage: ./mkrelease.sh version}
NAME=basc-$VERSION-$(uname -s | tr A-Z a-z)-$(uname -m)
WINNAME=basc-$VERSION-windows-x86_64
WINCC=${WINCC:-x86_64-w64-mingw32-gcc}
WINSTRIP=${WINSTRIP:-x86_64-w64-mingw32-strip}
HERE=$(pwd)
WORK=$(mktemp -d)

git clone --quiet "$HERE" "$WORK/src"

# Linux
make -C "$WORK/src" PREFIX=/usr/local DESTDIR="$WORK/dest" install
mv "$WORK/dest/usr/local" "$WORK/$NAME"
mkdir -p "$WORK/$NAME/share/doc/basc"
(cd "$WORK/src" && cp README.md basc.md LICENSE UNLICENSE "$WORK/$NAME/share/doc/basc/")
tar -C "$WORK" --owner=0 --group=0 -czf "$HERE/$NAME.tar.gz" "$NAME"
echo "built $NAME.tar.gz"

# Windows
if command -v "$WINCC" > /dev/null && command -v zip > /dev/null; then
  make -C "$WORK/src" -f Makefile.mingw CC="$WINCC" DESTDIR="$WORK/win/win32-retro-tools"
  mkdir -p "$WORK/win/win32-retro-tools/doc/basc"
  (cd "$WORK/src" && cp README.md basc.md LICENSE UNLICENSE "$WORK/win/win32-retro-tools/doc/basc/")
  find "$WORK/win" -name '*.exe' -exec "$WINSTRIP" {} +
  rm -f "$HERE/$WINNAME.zip"
  (cd "$WORK/win" && zip -qr "$HERE/$WINNAME.zip" win32-retro-tools)
  echo "built $WINNAME.zip"
else
  echo "no $WINCC or no zip : the Windows package is not built"
fi

rm -rf "$WORK"
