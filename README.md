# Kde Plasma rice

This is step by step guide to my kde plasma rice / customization. This guide is modular and does not require every step to be exactly same, feel free to experiment and mish mash your preferred options, this is possible thanks to KDE's modular and flexible structure.

## Animated wallpaper

The desktop now uses [ASCII Wallpaper](https://github.com/7acini/ascii-wallpaper):
a real-time Black Hole in amber and white, started automatically with KDE by a
user service. The app owns the wallpaper lifecycle and restores the previous
background when stopped.

[![Black Hole in amber and white](https://raw.githubusercontent.com/7acini/ascii-wallpaper/main/docs/media/black-hole.gif)](https://github.com/7acini/ascii-wallpaper/blob/main/docs/media/black-hole.mp4)

Panel/theme reference with the original wallpaper:

![](/assets/rice1.png "Original panel and theme reference")

## Compatibility (latest Arch + Plasma 6)

The original guide below was written for **Plasma 5 on X11**. This fork has been
updated and verified on a current setup:

- Distribution: Arch Linux (rolling)
- Desktop Environment: **KDE Plasma 6** (Wayland tested for the animated wallpaper; Plasma/X11 wallpaper integration is unverified)
- Window Manager: KWin

The vendored custom themes still load on Plasma 6. The only changes needed are
the CLI tool names (Plasma 6 ships `kwriteconfig6`, `kreadconfig6`, `qdbus6`,
`plasma-apply-desktoptheme`) and the panel-scripting API (`new Panel()`), all of
which are handled by the scripts under [`scripts/`](scripts/).

### Quick apply (automated)

On a running Plasma 6 session, from the repo root:

```sh
./scripts/apply-rice.sh
```

This installs the custom Plasma style and Aurorae decoration into
`~/.local/share`, fetches the `Flatery-Black` icons, sets the cursor, icons,
application style and global theme, builds both panels, and installs ASCII
Wallpaper with its user service. It only edits your user config and never
needs root.

Wallpaper build dependencies on Arch: `base-devel`, `cmake`, `git`, `qt6-base`,
`qt6-declarative` and `kpackage`. Run inside a KDE Plasma session managed by
`systemd --user`. The first setup downloads a pinned application revision
(`0b7bf0e`) into `${XDG_CACHE_HOME:-~/.cache}/kde-plasma-rice/ascii-wallpaper`.
It builds C++20 locally and installs the native Plasma package and controller.

To replace only the wallpaper, keeping your themes and panels:

```sh
./scripts/apply-rice.sh --wallpaper-only
```

To use an existing application checkout (no source download):

```sh
ASCII_WALLPAPER_SOURCE_DIR="$HOME/Projects/ascii-wallpapers" \
  ./scripts/apply-rice.sh --wallpaper-only
# Or invoke the standalone helper:
./scripts/setup-wallpaper.sh --source "$HOME/Projects/ascii-wallpapers"
```

Pass `--no-panels` to preserve the panel layout while applying the rest,
including ASCII Wallpaper. Pass `--no-wallpaper` to preserve the background
while applying themes and panels. Close any standalone ASCII Wallpaper window
before setup; a running user service is stopped and started automatically.
Build errors occur before stopping the running service. Preferences and the
pre-install desktop/service state are backed up under
`${XDG_STATE_HOME:-~/.local/state}/kde-plasma-rice/backups/ascii-wallpaper.*`.
The script verifies the active plugin on every desktop before reporting success.

### Login screen (SDDM)

The desktop and lock screen are per-user, but the **login greeter** (where you
pick the session, language and user at boot) is SDDM, a system service. With no
config it shows a plain built-in theme that clashes with the rice. To theme it
to match — Breeze theme, a static amber/white Black Hole frame, Adwaita cursor
— run (it needs root, and copies the image to a path the `sddm` user can read):

```sh
sudo ./scripts/setup-sddm.sh                      # uses assets/black-hole-login.png
sudo ./scripts/setup-sddm.sh /path/to/background.png # optional custom image
```

The greeter uses a still frame because the animated app is a per-user service
that starts after login. Its default image is [`assets/black-hole-login.png`](assets/black-hole-login.png).
Reboot to see the login theme. Restarting SDDM closes the current session.

> Note: without `--no-panels` or `--wallpaper-only`, the script **rebuilds the panels from scratch**,
> removing any existing panels and their pinned apps. The manual, step-by-step
> route below is still fully valid if you prefer to build things by hand.

## My Setup

- Kernel: 6.6.4
- Distribution: Arch Linux
- Resolution: 1920x1080
- Desktop Environment: KDE Plasma (X11) — *see the compatibility note above for Plasma 6 / Wayland*
- Window Manager: KWin
- GPU: Nvidia GeForce GTX 1660 Ti Mobile

## Wallpaper

[ASCII Wallpaper](https://github.com/7acini/ascii-wallpaper) replaces the desktop
slideshow. On first install the rice selects **Arte do anexo**, with amber and
white characters, 9 px cells, 1.3× brightness, 0.8× animation speed and a 30 FPS
limit. Existing app preferences are preserved. Preview and desktop use the
same scene and renderer, through a native Plasma wallpaper plugin.

The application is installed in `~/.local/lib/ascii-wallpapers/` and runs as
`ascii-wallpapers.service`, without a window. It starts at KDE login, restarts
on failure and restores the previous background when stopped:

```sh
systemctl --user status ascii-wallpapers.service
systemctl --user restart ascii-wallpapers.service
systemctl --user stop ascii-wallpapers.service
# Stop now and disable automatic startup:
systemctl --user disable --now ascii-wallpapers.service
```

To adjust the scene, stop the service and open
`~/.local/lib/ascii-wallpapers/ascii-wallpapers`. Change the controls, close
the window, then start the service with
`systemctl --user start ascii-wallpapers.service`. Logs are available through
`journalctl --user -u ascii-wallpapers.service`.

The lock screen can use `assets/black-hole-login.png`, selected manually under
**System Settings → Screen Locking → Appearance**. SDDM uses the same still
frame by default through `setup-sddm.sh`. The user service animates the desktop
after login; animation on the greeter or lock screen is not implemented.

The original image collection remains in `wallpapers/`, credited to
[Abyss](https://alphacoders.com/users/profile/283455/Abyss), as an optional
legacy collection. The setup scripts now select ASCII Wallpaper for the desktop
and the Black Hole frame for SDDM.

### Validation

```sh
bash -n scripts/apply-rice.sh scripts/setup-wallpaper.sh scripts/setup-sddm.sh
python3 -m unittest discover -s tests -v
```

The isolated tests cover first install, upgrades, preference preservation,
build/plugin failures, service-state recovery and the wallpaper-only entry point.
The wallpaper integration is separate from `setup-panels.js`, so rebuilding
panels does not replace the active background.

Validated on Arch Linux with KDE Plasma 6/Wayland: local-source setup and a
fresh download/build of the pinned revision both activated the wallpaper on
all desktops, preserving panel IDs/positions/heights, app preferences and the
original desktop restoration record. The application CTest suite also passed.
The panel JavaScript was evaluated with a stub Plasma API. The SDDM script was
syntax-checked; the system greeter was not restarted or reconfigured during
these tests.

## Panels

In my workflow I use two panels, one on top which contains application starter and application menu bar on left, watch and date in the middle, and virtual desktop preview and status bar on right, the second panel is in the bottom and can be called dock which contains pinned apps and active apps.

For panel at the top right click on desktop and select "add panel" and then "application menu bar". After that right click on dektop or panel itself and enter edit mode, in this mode you can add all necessary widgets inside your bar, to achieve same panel as mine, add application menu to the left side, right to it should be application menu which should already be in panel. Then add panel spacer rigth to them, then add time widget, then another panel spacer, then add virtual dektop preview widget and sistem tray widget to the further right. Also make panel floating from "more options" menu. Lastly you can set height of your panel, mine is 30 pixels.

![](/assets/top-panel.png "top panel")

For dock or panel at the bottom add new empty panel and them move it to the bottom in edit mode, make it floating and set allignment to the center, you two arrows at the right or left of your panel to set minimum and maximum size of your panel, my panel can maximize as far as screen goes and can minimize to a zero width but it never does because it always will contain pinned apps. Add icons only task manager widget and set height of your panel, mine is 60 pixels. Lastly select "auto hide" from "more options" selection to make panel automatically hide when not interacted, and pop up when mouse hits bottom of the screen.

![](/assets/dock.png "dock")

Don't worry if your panels are not rounded and not transparent, we will set this parameters in another sections.

On Plasma 6 this whole panel layout is reproduced automatically by
[`scripts/setup-panels.js`](scripts/setup-panels.js) (invoked by `apply-rice.sh`):
a floating 30px top bar with launcher, global menu, clock, pager and system tray,
and a floating 60px auto-hiding bottom dock with an icons-only task manager.

## Themes and adjustments

For this rice I used avaliable themes and adjusted them manually for my needs, but don't worry I will share customized theme files so you don't bother with manual work I have gone through. But ability to understand theme files and editing vectors will grant you freedom with your rice.

All the topics below are options for theming in `Settings/Appearance`

### Global theme

In my rice global theme does not have much effect (at least I hope so) because I use different theme for every aspect of desktop. It is set to Breeze Dark, but I am not sure which parts it affects.

### Application style

For application style I use vanilla Breeze.

### Plasma style

For plasma style I use my custamisation of `ROUNDED COLOR OPAQUE` theme. This theme gives us roundiness and opaqueness for our windows. In my customized file I mainly increased roundness and made window more opaque to achieve look I wanted.

Custom theme file is under `custom themes` directory named `ROUNDED-COLOR-OPAQUE-CUSTOM`, to use it copy file to `.local/share/plasma/desktoptheme` directory and select it from `Settings/Appearance/Plasma Style`.

### Window decorations

For window decorations I also used available theeme and customised it slightly. The theme I customised is `Sweet-Dark-transparent`, in my customisation I only changed colors for maximize and restore buttons from purple to green.

Customised file is in `custom themes` directory and named `Sweet-Dark-transparent-Custom`. Copy it to your `local/share/aurorae/themes` directory and activate in `Settings/Appearance/Window Decorations`.

### Fonts, Icons, Cursors

My fonts are default. Icons are set `Flatery-Black` (you can find it in store,
or the apply script fetches it from [cbrnix/Flatery](https://github.com/cbrnix/Flatery)).
And cursors are set to `Adwaita` (shipped with the `adwaita-cursors`/`gnome-themes-extra` package).

## Colors

As you can see I have not mentioned `Colors` in `Theme` section. It is because I use different approach to set colors, and this approach achieves dinamic color schemes depending on your wallpaper. Getting your color scheme from wallpaper makes your desktop look feel complete.

luisbocanegra's github project named `kde-material-you-colors` helps us achieve this functionality. [here is link to project's github page](https://github.com/luisbocanegra/kde-material-you-colors.git). I will not mention how to install this widget as it is explained clearly in project's github page.

On a current Arch system the easiest install is the AUR package (Plasma 6 build):

```sh
yay -S kde-material-you-colors
```

Then add the **Material You Colors** widget to a panel (it manages the daemon),
or run `kde-material-you-colors` once to start it. Automatic color extraction
from the custom ASCII wallpaper plugin has not been validated.





