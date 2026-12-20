#!/bin/bash

set -e

cd "$(dirname "$0")"

osr=/etc/os-release; [ -r "$osr" ] || osr=/usr/lib/os-release
[ -r "$osr" ] || { echo "Unsupported OS"; exit 1; }
. "$osr"
case " ${ID:-} ${ID_LIKE:-} " in
  *opensuse*) ;;
  *) echo "Not on opensuse"; exit 1 ;;
esac

zypper -n refresh

zypper -n dup

zypper -n --gpg-auto-import-keys install --no-recommends \
  git \
  gcc \
  meson \
  gtk3-devel \
  xfce4-panel-devel \
  rpm-build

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

meson setup build --prefix=/usr
meson compile -C build

RPM_TOPDIR=/tmp/nbfc-xfce4-tray.rpm
rm -rf "$RPM_TOPDIR"
mkdir -p "$RPM_TOPDIR"/{BUILD,RPMS,SOURCES,SPECS,SRPMS}

BUILDDIR="$PWD/build"

cat > "$RPM_TOPDIR/SPECS/nbfc-xfce4-tray.spec" <<'EOF'
Name:           nbfc-xfce4-tray
Version:        @VERSION@
Release:        1
Summary:        XFCE4 Panel Plugin for NBFC-Linux
AutoReqProv:    yes
License:        GPL-3.0-or-later
URL:            https://github.com/nbfc-linux/nbfc-xfce4-tray
Packager:       Benjamin Abendroth <braph93@gmx.de>
Requires:       xfce4-panel


%description
XFCE4 Panel Plugin for NBFC-Linux

%prep

%build

%install
DESTDIR=%{buildroot} meson install -C @BUILDDIR@
# fix: rpmlint W: no-documentation -- ship the upstream LICENSE as package
# documentation so the RPM carries a documentation file (parity with the .deb).
install -Dm644 @SRCDIR@/LICENSE %{buildroot}%{_defaultdocdir}/%{name}/LICENSE
# fix: rpmlint W: unstripped-binary-or-object -- strip ELF binaries; strip refuses non-ELF files on its own.
find %{buildroot} -type f -exec strip --strip-unneeded {} + 2>/dev/null || true


%files
%{_libdir}/xfce4/panel/plugins/libnbfc.so
/usr/share/nbfc-xfce4-tray/tray.ico
/usr/share/xfce4/panel/plugins/nbfc-xfce4-tray.desktop
%{_defaultdocdir}/%{name}/LICENSE

%clean
EOF

sed -i \
  -e "s|@VERSION@|$VERSION|g" \
  -e "s|@BUILDDIR@|$BUILDDIR|g" \
  -e "s|@SRCDIR@|$PWD|g" \
  "$RPM_TOPDIR/SPECS/nbfc-xfce4-tray.spec"

cat >> "$RPM_TOPDIR/SPECS/nbfc-xfce4-tray.spec" <<EOF
%changelog
* $(LC_ALL=C date '+%a %b %d %Y') Benjamin Abendroth <braph93@gmx.de> - $VERSION-1
- Update to $VERSION
EOF

OUT_DIR="/root/$(basename "$0" .sh)/packages"
mkdir -p "$OUT_DIR"

rpmbuild --define "_topdir $RPM_TOPDIR" -bb "$RPM_TOPDIR/SPECS/nbfc-xfce4-tray.spec"

cp "$RPM_TOPDIR"/RPMS/*/*.rpm "$OUT_DIR"/

zypper -n install --allow-unsigned-rpm "$OUT_DIR"/nbfc-xfce4-tray-*.rpm

test -f /usr/share/xfce4/panel/plugins/nbfc-xfce4-tray.desktop
