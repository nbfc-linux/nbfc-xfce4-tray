#!/bin/sh

set -e

PROJECT=nbfc-xfce4-tray
FAMILY=opensuse
REPO=https://github.com/nbfc-linux/nbfc-xfce4-tray

die() {
  echo "$0: $1" >&2
  exit 1
}

usage() {
  cat <<EOF
Usage: $0 [OPTION]...

Builds the $PROJECT package for the $FAMILY family.

Options:
  --source <DIR>       Build the source tree in <DIR> instead of cloning
                       $REPO. The tree is copied into the build directory;
                       the original is never modified.
  --package-dir <DIR>  Copy the built package to <DIR>
                       (default: current working directory).
  --no-os-check        Build even when the OS is not of the $FAMILY family.
  --install            Install the built package after building.
  --test               Test the installed package (requires --install).
  --help               Show this help and exit.
EOF
}

SOURCE=
PACKAGE_DIR=$(pwd)
OS_CHECK=yes
INSTALL=
TEST=

while [ $# -gt 0 ]; do
  case "$1" in
    --help)
      usage
      exit 0
      ;;
    --source=*)
      SOURCE=${1#--source=}
      ;;
    --source)
      [ $# -ge 2 ] || die "--source needs a value"
      SOURCE=$2
      shift
      ;;
    --package-dir=*)
      PACKAGE_DIR=${1#--package-dir=}
      ;;
    --package-dir)
      [ $# -ge 2 ] || die "--package-dir needs a value"
      PACKAGE_DIR=$2
      shift
      ;;
    --no-os-check)
      OS_CHECK=no
      ;;
    --install)
      INSTALL=yes
      ;;
    --test)
      TEST=yes
      ;;
    *)
      die "unknown option: $1 (see --help)"
      ;;
  esac
  shift
done

if [ -n "$TEST" ] && [ -z "$INSTALL" ]; then
  die "--test requires --install"
fi

# A relative --package-dir must resolve against the caller's cwd; the script
# cd's into the build directory before delivering, so normalize here.
case "$PACKAGE_DIR" in
  /*) ;;
  *) PACKAGE_DIR="$(pwd)/$PACKAGE_DIR" ;;
esac

if [ "$(id -u)" -ne 0 ]; then
  die "must run as root"
fi

if [ "$OS_CHECK" = yes ]; then
  osr=/etc/os-release
  [ -r "$osr" ] || osr=/usr/lib/os-release
  [ -r "$osr" ] || die "cannot read os-release; use --no-os-check"
  . "$osr"
  case " ${ID:-} ${ID_LIKE:-} " in
    *opensuse*) ;;
    *) die "not an opensuse-family system; use --no-os-check" ;;
  esac
fi

BUILD_DIR="${TMPDIR:-/tmp}/${PROJECT}.${FAMILY}.build"
rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR"

SRC="$BUILD_DIR/src"



zypper -n refresh

zypper -n dup

zypper -n --gpg-auto-import-keys install --no-recommends \
  git \
  gcc \
  meson \
  gtk3-devel \
  xfce4-panel-devel \
  rpm-build

# Source tree: --source copies it into the build directory (the original is
# never modified); without --source the project is cloned from GitHub.
if [ -n "$SOURCE" ]; then
  [ -d "$SOURCE" ] || die "not a directory: $SOURCE"
  cp -a "$SOURCE" "$SRC"
else
  git clone "$REPO" "$SRC"
fi

cd "$SRC"

VERSION=$(./get_version.sh)

meson setup build --prefix=/usr
meson compile -C build

RPM_TOPDIR="$BUILD_DIR/nbfc-xfce4-tray.rpm"
rm -rf "$RPM_TOPDIR"
mkdir -p "$RPM_TOPDIR"/BUILD "$RPM_TOPDIR"/RPMS "$RPM_TOPDIR"/SOURCES "$RPM_TOPDIR"/SPECS "$RPM_TOPDIR"/SRPMS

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

mkdir -p "$PACKAGE_DIR"
rm -f "$PACKAGE_DIR"/nbfc-xfce4-tray-*.rpm

rpmbuild --define "_topdir $RPM_TOPDIR" -bb "$RPM_TOPDIR/SPECS/nbfc-xfce4-tray.spec"

cp "$RPM_TOPDIR"/RPMS/*/nbfc-xfce4-tray-$VERSION-1.*.rpm "$PACKAGE_DIR"/

if [ -n "$INSTALL" ]; then
  zypper -n install --allow-unsigned-rpm "$PACKAGE_DIR"/nbfc-xfce4-tray-*.rpm
fi
if [ -n "$TEST" ]; then
  test -f /usr/share/xfce4/panel/plugins/nbfc-xfce4-tray.desktop
fi
