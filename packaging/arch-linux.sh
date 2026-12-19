#!/bin/bash

set -e

osr=/etc/os-release; [ -r "$osr" ] || osr=/usr/lib/os-release
[ -r "$osr" ] || { echo "Unsupported OS"; exit 1; }
. "$osr"
case " ${ID:-} ${ID_LIKE:-} " in
  *arch*) ;;
  *) echo "Not on arch"; exit 1 ;;
esac

# makepkg and git run as nobody and need an accessible cwd -> work in /tmp

cd /tmp

pacman -Sy

pacman -S --noconfirm --needed \
  git \
  base-devel \
  meson \
  xfce4-panel

rm -rf nbfc-xfce4-tray

runuser -u nobody -- git clone https://github.com/nbfc-linux/nbfc-xfce4-tray

cd nbfc-xfce4-tray/pkgbuilds/nbfc-xfce4-tray-git

runuser -u nobody -- makepkg -d

PKG=$(ls | grep pkg.tar.zst | grep -v debug)

OUT_DIR="/root/$(basename "$0" .sh)/packages"
mkdir -p "$OUT_DIR"

cp "$PKG" "$OUT_DIR"/

pacman -U --noconfirm "$OUT_DIR/$PKG"