# Personal setup notes

Record of the personal changes applied to this machine on **2026-12-10**, on
top of [impasto](https://github.com/andreumassanet/impasto). The original
licence and credits stay in place; this file only documents what was added or
changed here.

It is split in two: what lives **in this repository**, and what lives in
**machine state** (`~/.themes`, `~/.config`, gsettings, `/etc`, `/usr/share`).
Only the first travels with a clone; the second is recreated with the commands
below.

## Summary

| Area | Change | Versioned here |
|---|---|---|
| Workspace strip | sixteen workspaces per screen instead of ten | yes (code) |
| File manager (Nautilus) | WhiteSur-Dark windows and WhiteSur-dark icons | no (user-level) |
| Login screen (SDDM) | the `impasto` theme, over the personal Porsche wallpaper | yes (theme + config) |
| Servers panel | Docker containers and their published ports, opened or stopped | yes (code) |

The rest of the personal changes (gestures, scroll speed, gaps) are listed in
the README's [Personal changes](../README.md#personal-changes).

---

## 1. Workspace strip: sixteen per screen

The strip supports sixteen workspaces in a screen's own block instead of ten.
The IDs stay contiguous per screen: the main screen owns 1–16, the next 17–32.

Files changed (all under `home/.config/`):

- `quickshell/services/HyprlandService.qml` — `perScreenBlock: 16`
- `quickshell/services/SettingsService.qml` — comments and labels
- `quickshell/settings/BarSection.qml` — Slider ceilings and copy
- `quickshell/bar/island/OverviewPanel.qml` — overview block maths
- `quickshell/bar/widgets/WorkspacesWidget.qml` — wheel stepping
- `quickshell/theme/Tr.qml` — the Spanish strings
- `hypr/modules/keybinds.lua` — `per_screen = 16`, so
  <kbd>SUPER</kbd> <kbd>SHIFT</kbd> <kbd>1</kbd>…<kbd>6</kbd> reach 11–16

The **count** itself is a setting, not a file in the repository. It lives in
the shell's state file:

```json
// ~/.local/state/quickshell/settings.json
"workspaceCount": 16,
"workspaceMax": 16,
"workspaceMode": "screen"
```

A fresh checkout therefore starts at the upstream defaults (five shown, ten
available). Set both sliders in Settings → Bar, or seed the file above before
first start.

Check it with `hyprctl workspaces -j`, or by the strip itself: the `greek`
style draws α through π.

---

## 2. File manager (Nautilus): WhiteSur-Dark

Nautilus 51 is a GTK4/libadwaita application, so a GTK3 theme name changes
little. The look is made of two parts: the **icon theme**, and the **libadwaita
colour file**. WhiteSur's installer can write the second one.

Nothing here is versioned in the repository: the themes live in `~/.themes`
and `~/.config`, and are disposable.

What was installed:

- `~/.local/bin/sassc` — WhiteSur compiles SCSS at install time and the
  package was not installed; `sassc` and `libsass` were built from source into
  the home directory (no root).
- `~/.themes/WhiteSur-Dark-blue` (plus `-solid`, `-hdpi`, `-xhdpi`), installed
  from [WhiteSur-gtk-theme](https://github.com/vinceliuice/WhiteSur-gtk-theme)
  with:

  ```sh
  ./install.sh -d ~/.themes -c dark -t blue -l
  ```

- `~/.config/gtk-4.0/` — WhiteSur's libadwaita files (`gtk.css` symlinked to
  `gtk-Dark.css`, `assets/`, `windows-assets/`), written by the `-l` flag.
- gsettings:

  ```sh
  gsettings set org.gnome.desktop.interface gtk-theme 'WhiteSur-Dark-blue'
  gsettings set org.gnome.desktop.interface icon-theme 'WhiteSur-dark'
  gsettings set org.gnome.desktop.interface accent-color 'blue'
  ```

The icons (`WhiteSur`, `WhiteSur-dark`, `WhiteSur-light`) come from the
`whitesur-icon-theme` package and were already installed.

The stale impasto `~/.config/gtk-3.0/gtk.css` was moved aside: it is generated
from an old palette and would otherwise override WhiteSur's colours in GTK3
applications. Both generated files are kept as `gtk.css.impasto-backup` in
their directories.

Rollback:

```sh
gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3-dark
gsettings set org.gnome.desktop.interface icon-theme breeze-plus-dark
rm -rf ~/.config/gtk-4.0/{assets,windows-assets,gtk.css,gtk-dark.css,gtk-Dark.css,gtk-Light.css}
mv ~/.config/gtk-4.0/gtk.css.impasto-backup ~/.config/gtk-4.0/gtk.css
mv ~/.config/gtk-3.0/gtk.css.impasto-backup ~/.config/gtk-3.0/gtk.css
rm -rf ~/.themes/WhiteSur-*
nautilus -q
```

The installer also drops `~/.local/bin/gnome-theme-switcher` and its desktop
entry; both are optional.

---

## 3. Login screen (SDDM): same design as the lock screen

The repository already carries the greeter in
`system/usr/share/sddm/themes/impasto/` and its configuration in
`system/etc/sddm.conf.d/10-impasto.conf`. On this machine the theme was not
installed, so SDDM was still using its stock theme.

What was done:

- The theme was copied to `/usr/share/sddm/themes/impasto/` and
  `/etc/sddm.conf.d/10-impasto.conf` was put in place. `./setup system` is the
  supported route; the manual equivalent is:

  ```sh
  sudo install -d /usr/share/sddm/themes /etc/sddm.conf.d /var/lib/impasto/faces
  sudo cp -a system/usr/share/sddm/themes/impasto /usr/share/sddm/themes/
  sudo cp system/etc/sddm.conf.d/10-impasto.conf /etc/sddm.conf.d/
  ```

  The configuration selects `Current=impasto`, shares
  `FacesDir=/var/lib/impasto/faces` with the lock screen, and sets
  `GreeterEnvironment=QML_XHR_ALLOW_FILE_READ=1` for the battery ring.

- `system/usr/share/sddm/themes/impasto/background.jpg` is now the personal
  Porsche wallpaper (`home/.local/share/wallpapers/white-porsche-front.jpeg`),
  so the greeter blurs the same picture the lock screen does. The painting
  that shipped with the theme is kept next to it as
  `background.painting.jpg`.

- `/var/lib/impasto/faces/` was created (empty here): the greeter and the lock
  screen both read the avatar from it. With no picture, both show the initial.

Applied at the **next logout or reboot** — SDDM reads the theme when the
greeter starts. To preview it without logging out:

```sh
QML_XHR_ALLOW_FILE_READ=1 sddm-greeter-qt6 --test-mode \
    --theme /usr/share/sddm/themes/impasto
```

Two known differences from the lock screen:

- The greeter's tokens are fixed (`components/Theme.qml`): black capsules and
  the default `#0a84ff` accent. The lock screen follows the adaptive palette,
  so the focus ring can differ while typing.
- The wallpaper is a static copy. Changing the wallpaper does not repaint the
  greeter; copy the new picture over `background.jpg` and reinstall (or keep
  it as is).

Rollback:

```sh
sudo rm /etc/sddm.conf.d/10-impasto.conf
sudo rm -rf /usr/share/sddm/themes/impasto
```

Or restore the painting:

```sh
sudo cp /usr/share/sddm/themes/impasto/background.painting.jpg \
        /usr/share/sddm/themes/impasto/background.jpg
```

---

## 4. Servers panel: Docker containers

The island's Servers panel (<kbd>SUPER</kbd> <kbd>O</kbd>) only knew about user
processes started inside a project. Docker publishes its ports from its own
backend/VM, so `ss` names no host process for them and the panel never saw a
container. The panel now merges a Docker source.

Files changed (all under `home/.config/`):

- `quickshell/scripts/servers.py` — runs
  `docker ps --format '{{json .}}'` beside `ss`. Each published TCP mapping
  (`127.0.0.1:3000->3000/tcp`) becomes a row; the Compose project comes from
  `com.docker.compose.project.working_dir`, else the project label, else the
  container name. The image and Docker's own status fill the row. A new
  `stop-container NAME` verb runs `docker stop`.
- `quickshell/services/ServersService.qml` — `stopContainer(name, port)`.
- `quickshell/bar/island/ServersPanel.qml` — the `docker` glyph, the `since`
  field (Docker's "Up 25 minutes"), the stop round branching to Docker, and
  the empty-state copy.
- `quickshell/theme/Tr.qml` — the Spanish empty-state string.

Behaviour:

- One row per **published** TCP port; containers that publish nothing (a
  worker, for instance) are not listed, and UDP mappings are skipped.
- `this machine` or `the network too` follows the bind address, exactly as for
  native servers.
- Stopping a container stops the whole container, so a container with two
  published ports (Mailpit's 1025 and 8025) loses both rows.
- If Docker is absent, stopped, or refuses the call, `docker ps` fails and
  only the native list is shown — no error, no delay beyond the 8 s timeout.

Checked here with Docker Desktop: the Compose project's `app` (3000), `db`
(5432) and `mailpit` (1025, 8025) appear; the unpublished `worker` does not.
A throwaway container on 8098 appeared and stopped cleanly.

```sh
python3 ~/.config/quickshell/scripts/servers.py list
python3 ~/.config/quickshell/scripts/servers.py stop-container <name>
```

---

## Machine state touched

| Path | What | Managed by |
|---|---|---|
| `~/.local/bin/sassc` | SCSS compiler for WhiteSur | built once |
| `~/.themes/WhiteSur-*` | WhiteSur GTK variants | user |
| `~/.config/gtk-4.0/` | WhiteSur libadwaita files | user |
| `~/.config/gtk-3.0/gtk.css.impasto-backup` | old generated palette | backup |
| `~/.local/state/quickshell/settings.json` | workspace count 16 | shell |
| `/usr/share/sddm/themes/impasto/` | greeter theme | `./setup system` |
| `/etc/sddm.conf.d/10-impasto.conf` | greeter selection | `./setup system` |
| `/var/lib/impasto/faces/` | avatars shared by lock and greeter | `./setup system` |

The bar itself, Hyprland's borders and the terminal keep the impasto palette;
WhiteSur only repaints GTK applications.
