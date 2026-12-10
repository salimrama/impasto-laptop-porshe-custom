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
| Servers panel | Docker containers (running and stopped), opened, started or stopped | yes (code) |
| Docker panel | containers, images and volumes, plus a run form for an image | yes (code) |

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
container. The panel now merges a Docker source, stopped containers included,
and starts them from the same rows.

Files changed (all under `home/.config/`):

- `quickshell/scripts/servers.py` — runs `docker ps -a --format '{{json .}}'`
  beside `ss`; one row per container, with the Compose project
  (`com.docker.compose.project.working_dir`), image, state, Docker's status and
  every published TCP port. A stopped container keeps no port column in
  `docker ps`, so those mappings are read back from
  `docker inspect … .HostConfig.PortBindings` in one batch. Each project's
  containers are grouped: the application's row first (`main`, `children`),
  the services inside it after (`depth: 1`, `parent`).
- `quickshell/services/ServersService.qml` — `startContainer` and
  `stopContainer`, one `busy` key, the counts behind the status line, and
  `visibleServers` / `toggleCollapsed` for the folds.
- `quickshell/services/SettingsService.qml` — `serversCollapsed`, the Compose
  projects whose inside rows are hidden, kept in the shell's settings file.
- `quickshell/bar/island/ServersPanel.qml` — one row per container (`key`
  identity), the `docker` glyph, every port in the port cell (`:1025  :8025`,
  or `—`), a **MAIN** badge and a chevron on the application row, an indented
  `└` row per service inside it, and the state-dependent rounds: open/copy/stop
  while running, **play** while stopped.
- `quickshell/theme/Tr.qml` — the new copy ("Starting", "stopped", "MAIN",
  "inside").

Behaviour:

- One row per container, running and stopped, with or without published ports
  (the worker has none, the init job is stopped). Native servers stay one row
  per port.
- A Compose project is folded under its application row. The application is
  the service named `app`/`web`/`server`/`frontend`/`api`/`backend`, else the
  first with a published port, else the first running one; the service name is
  shown on the inside rows, the project name on the MAIN row.
- The chevron on the MAIN row hides the services inside it and shows
  `N inside`; the project joins `serversCollapsed` in
  `~/.local/state/quickshell/settings.json`, so the fold survives a reload. The
  panel's height follows the visible rows.
- **Play** starts a Compose container through its project:
  `docker compose -p <project> --project-directory <dir> -f <files> up -d
  --no-recreate`, so dependencies come up in order and a stack stopped with
  `compose stop` resumes whole. A container without Compose labels gets
  `docker start <name>`, and a failed Compose call falls back to it.
- Stop remains `docker stop <name>` for one container.
- `this machine` or `the network too` follows the bind address, only while the
  container is running.
- The status line counts listening ports (`4 listening`) and stopped
  containers (`· 1 stopped`).
- If Docker is absent, stopped, or refuses the call, `docker ps` fails and only
  the native list is shown — no error, no delay beyond the 8 s timeout.

Checked here with Docker Desktop: the project's `app` (3000), `db` (5432),
`mailpit` (1025, 8025) and `worker` (no port) appear under one MAIN row, with
`storage-init` as a stopped service inside it. The chevron collapses the four
inside rows to `4 inside` and the choice survives a reload. Stopping the stack
showed every container with a play round, and starting one brought the whole
project back (worker and init included). A throwaway Compose project on 8097
did the same and was removed afterwards.

```sh
python3 ~/.config/quickshell/scripts/servers.py list
python3 ~/.config/quickshell/scripts/servers.py start-container <name>
python3 ~/.config/quickshell/scripts/servers.py stop-container <name>
```

```sh
python3 ~/.config/quickshell/scripts/servers.py list
python3 ~/.config/quickshell/scripts/servers.py start-container <name>
python3 ~/.config/quickshell/scripts/servers.py stop-container <name>
```

---

## 5. Docker panel

The Servers panel mixes native development servers with containers. A second
entry, opened with <kbd>SUPER</kbd> <kbd>SHIFT</kbd> <kbd>O</kbd>, is Docker
only, with three tabs: **Containers**, **Images** and **Volumes**. It always
opens on Containers; the tab is not remembered.

Files changed (all under `home/.config/`):

- `quickshell/bar/widgets/DynamicIsland.qml` — the `docker` panel id, sized
  from `ServersService.dockerPanelHeight`, and a `dockerRun` id for the form;
  opening `docker` resets the tab to containers.
- `quickshell/bar/island/ServersPanel.qml` — `containersOnly` reads
  `ServersService.visibleContainers`; a `SegmentedControl` with the three
  counts; Images and Volumes lists with their own rows and empty states.
- `quickshell/bar/island/DockerRunPanel.qml` — the Images tab's run form.
- `quickshell/services/ServersService.qml` — `dockerTab`, `dockerOpen`,
  `images`, `volumes`, the listers, `dockerPanelHeight` per tab, and the run
  form's `runTarget`, `runPortsHint`, `startImage`.
- `quickshell/scripts/servers.py` — `images`, `volumes`, `image-info` and
  `run-image` verbs (`docker run` is assembled here, never in a shell).
- `quickshell/Commands.qml`, `quickshell/shell.qml`,
  `hypr/modules/keybinds.lua` — the `docker` panel name and the
  <kbd>SUPER</kbd> <kbd>SHIFT</kbd> <kbd>O</kbd> binding.
- `quickshell/theme/Tr.qml` — the tab, empty-state and form copy.

Behaviour:

- **Containers** — as before: MAIN badge, fold, ports, open/copy/start/stop.
- **Images** — one row per `repository:tag`: ID, size, age and how many
  containers use it. The round copies the reference; the play opens the run
  form.
- **Volumes** — name, driver, Compose project and mountpoint; the round copies
  the mountpoint.
- **Run form** — image read from the row; optional name (automatic when
  empty), `host:container` ports (comma separated; the image's exposed ports
  are the placeholder), environment (`KEY=value`, semicolon separated) and
  command. Run builds `docker run -d --name … -p … -e … IMAGE [command]` and
  returns to Containers, where the new container appears. A standalone run of
  a Compose image does not inherit its env, volumes or dependencies.
- The tab labels carry the counts; images and volumes are read once on opening
  and the active tab is refreshed with the panel.
- No remove actions for images or volumes.

Verified here: 9 images and 14 volumes listed; `alpine:3.25.0` was run from the
form with `sleep 90` and no ports, appeared under Containers as a running row,
and was stopped and removed afterwards. The tab counts read `Containers · 6`,
`Images · 9`, `Volumes · 14` during that run.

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
