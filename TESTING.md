# Testing

## Distributions

Test on every distribution nbfc-linux ships packages for:

- Arch Linux
- Debian Bookworm
- Debian Trixie
- Ubuntu Jammy
- Ubuntu Noble
- Ubuntu Resolute
- Linux Mint 21
- Linux Mint 22
- Fedora 43
- Fedora 44
- Fedora 45
- openSUSE Tumbleweed
- Void Linux
- Alpine Linux

## Fake NBFC

If no "real" nbfc is installed (or the machine has no supported hardware),
use the fake client/server stack from the
[nbfc-lib](https://github.com/nbfc-linux/nbfc-lib) repository (`fake/`).
Its Makefile installs it into PATH under the real names:

    git clone https://github.com/nbfc-linux/nbfc-lib.git
    make -C nbfc-lib install-fake   # installs `nbfc` + `nbfc_service`; honors PREFIX/DESTDIR

Afterwards `nbfc start`, `nbfc status` and `nbfc set ...` work without
hardware or root, and this frontend finds them exactly like the real
package. Usage and deliberate deviations: docstring of `fake/nbfc.py`.

## Fan control

Install the package, then add
the plugin to the XFCE4 Panel. Clicking the plugin icon pops up one vertical
slider per fan plus an Auto toggle. Dragging a fan slider makes the daemon
receive `set-fan-speed`; toggling Auto sends "auto". Verify both with the fake
daemon.

## X11 and Wayland

Xfce runs on X11 sessions, so that is the primary target. Under a Wayland
compositor the panel itself runs through XWayland; verify the plugin still
loads and the popup opens there too.