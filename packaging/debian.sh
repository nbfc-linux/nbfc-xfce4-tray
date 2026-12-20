#!/bin/bash

set -e
export DEBIAN_FRONTEND=noninteractive

cd "$(dirname "$0")"

osr=/etc/os-release; [ -r "$osr" ] || osr=/usr/lib/os-release
[ -r "$osr" ] || { echo "Unsupported OS"; exit 1; }
. "$osr"
case " ${ID:-} ${ID_LIKE:-} " in
  *debian*|*ubuntu*) ;;  # Mint 21: ID_LIKE=ubuntu without debian
  *) echo "Not on debian"; exit 1 ;;
esac

apt update

apt install -y --no-install-recommends \
  ca-certificates \
  dpkg-dev \
  git \
  gcc \
  meson \
  libgtk-3-dev \
  libxfce4ui-2-dev \
  libxfce4panel-2.0-dev

# With an argument, build that source tree instead of cloning from GitHub.
if [ $# -ge 1 ]; then
  [ -d "$1" ] || { echo "Not a directory: $1"; exit 1; }
  SRC="$1"
else
  rm -rf nbfc-xfce4-tray
  git clone https://github.com/nbfc-linux/nbfc-xfce4-tray
  SRC=nbfc-xfce4-tray
fi

cd "$SRC"

VERSION=$(./get_version.sh)

DEST_DIR=/tmp/nbfc-xfce4-tray.deb
rm -rf "$DEST_DIR"
mkdir -p "$DEST_DIR/DEBIAN"

meson setup build --prefix=/usr
meson compile -C build
DESTDIR="$DEST_DIR" meson install -C build

# fix: lintian E: unstripped-binary-or-object -- strip ELF binaries; strip refuses non-ELF files on its own.
find "$DEST_DIR" -type f -exec strip --strip-unneeded {} + 2>/dev/null || true

ARCH=$(dpkg --print-architecture)

# fix: lintian E: extended-description-is-empty -- Debian Policy 3.4 requires
# an extended description (a blank-ish continuation after the synopsis line),
# not just a one-line Description field.
cat > "$DEST_DIR/DEBIAN/control" <<'EOF'
Package: nbfc-xfce4-tray
Version: @VERSION@
Architecture: @ARCH@
Maintainer: Benjamin Abendroth <braph93@gmx.de>
Installed-Size: @INSTALLED_SIZE@
Depends: libc6, libxfce4panel-2.0-4, xfce4-panel
Section: xfce
Priority: optional
Homepage: https://github.com/nbfc-linux/nbfc-xfce4-tray
Description: XFCE4 Panel Plugin for NBFC-Linux
 This package provides an XFCE4 panel plugin that monitors and controls
 notebook fan speeds through the nbfc-linux daemon.
EOF

INSTALLED_SIZE=$(find "$DEST_DIR" -type f -not -path "$DEST_DIR/DEBIAN/*" -printf '%s\n' | awk '{s+=$1} END {printf "%d\n", s/1024}')

sed -i \
  -e "s|@VERSION@|$VERSION|g" \
  -e "s|@ARCH@|$ARCH|g" \
  -e "s|@INSTALLED_SIZE@|$INSTALLED_SIZE|g" \
  "$DEST_DIR/DEBIAN/control"

mkdir -p "$DEST_DIR/usr/share/doc/nbfc-xfce4-tray"
cat > "$DEST_DIR/usr/share/doc/nbfc-xfce4-tray/copyright" <<'EOF'
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: nbfc-xfce4-tray
Source: https://github.com/nbfc-linux/nbfc-xfce4-tray

Files: *
Copyright: 2026 Benjamin Abendroth
License: GPL-3+
EOF

BUILD_DATE=$(date +%F)
cat > "$DEST_DIR/usr/share/doc/nbfc-xfce4-tray/changelog" <<EOF
nbfc-xfce4-tray ($VERSION) stable; urgency=medium

  * Package built on $BUILD_DATE.

 -- Benjamin Abendroth <braph93@gmx.de>  $(date -R)
EOF
gzip -9 -n -f "$DEST_DIR/usr/share/doc/nbfc-xfce4-tray/changelog"

# md5sums sorted bytewise (LC_ALL=C) like fpm/Ruby.
(cd "$DEST_DIR" && find . -type f -not -path './DEBIAN/*' -printf '%P\n' | LC_ALL=C sort | while IFS= read -r f; do md5sum "$f"; done) > "$DEST_DIR/DEBIAN/md5sums"

OUT_DIR="/root/$(basename "$0" .sh)/packages"
mkdir -p "$OUT_DIR"

PKG="$OUT_DIR/nbfc-xfce4-tray_${VERSION}_${ARCH}.deb"

dpkg-deb --build --root-owner-group -Zgzip "$DEST_DIR" "$PKG"

apt install -y "$PKG"

test -f /usr/share/xfce4/panel/plugins/nbfc-xfce4-tray.desktop
