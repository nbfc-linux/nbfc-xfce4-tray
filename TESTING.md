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

## Fake daemon

The fake daemon `fake_nbfc_server.py` lives in the
[nbfc-lib](https://github.com/nbfc-linux/nbfc-lib) repository:

    python3 fake_nbfc_server.py --fan=cpu --fan=gpu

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