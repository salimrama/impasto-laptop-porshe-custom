#!/usr/bin/env python3

# ╭──────────────────────────────────────────────────────────────────────────╮
# │                                                                          │
# │   S E R V E R S                                                          │
# │   development servers · the ports listening, and what opened them        │
# │                                                                          │
# │   github.com/andreumassanet/impasto                                      │
# │                                                                          │
# ╰──────────────────────────────────────────────────────────────────────────╯

"""The development servers and containers this user has listening, as JSON.

  list                every TCP port in LISTEN held by a process of this user
                      started inside a project under $HOME, plus every
                      container this user can see
  stop PID PORT       end the server that holds PORT, as Ctrl+C would
  stop-container NAME stop a Docker container by name
  start-container NAME
                      start a container, or the Compose project it belongs to
  images              every repository:tag this user can see
  volumes             every named volume
  image-info NAME     the image's exposed TCP ports, for the run form
  run-image JSON      run a container from `{image, name, ports, env, command}`

A project is a directory with a marker in it (package.json, Cargo.toml, a git
checkout…), found by walking up from the process's working directory; a
listener outside one is somebody's daemon and is left out. The sockets come
from `ss`, which shows the owning process only for this user's own.

Containers publish their ports differently: Docker Desktop forwards them from
its own VM, so `ss` names no host process for them. The Docker CLI knows the
owner, the Compose project, the state and the ports, so that is the second
source. One row per container, stopped ones included.
"""

import json
import os
import re
import shlex
import signal
import subprocess
import sys
import time

HOME = os.path.realpath(os.path.expanduser("~"))

MARKERS = (
    "package.json", "deno.json", "deno.jsonc", "Cargo.toml", "go.mod",
    "pyproject.toml", "requirements.txt", "manage.py", "Gemfile",
    "composer.json", "mix.exs", "pom.xml", "build.gradle", "build.gradle.kts",
    ".git",
)

# Docker Desktop answers in a second or two on a cold call; give it room.
DOCKER_TIMEOUT = 8
# `docker compose up` may create a missing stack before it starts.
DOCKER_START_TIMEOUT = 120
# `docker run` on a local image is quick; a cold pull is not.
DOCKER_RUN_TIMEOUT = 180

# Compose services that name the application itself, tried in this order.
MAIN_SERVICES = ("app", "web", "server", "frontend", "api", "backend")

# Executables whose first argument is the program actually running.
INTERPRETERS = ("node", "nodejs", "bun", "deno", "python", "ruby", "php")

KINDS = {
    "node": "node", "nodejs": "node", "bun": "node", "deno": "deno",
    "python": "python", "ruby": "ruby", "php": "php", "java": "java",
}

MARKER_KINDS = {
    "Cargo.toml": "rust", "go.mod": "go", "package.json": "node",
    "pyproject.toml": "python", "manage.py": "python",
    "requirements.txt": "python", "Gemfile": "ruby", "composer.json": "php",
    "pom.xml": "java", "build.gradle": "java", "build.gradle.kts": "java",
}


def sockets():
    """(pid, port, host) for every listening TCP socket ss can name."""
    try:
        result = subprocess.run(
            ["ss", "-Hltnp"], capture_output=True, text=True, timeout=5, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    found = []
    for line in result.stdout.splitlines():
        fields = line.split()
        if len(fields) < 6 or "pid=" not in line:
            continue
        host, _, port = fields[3].rpartition(":")
        if not port.isdigit():
            continue
        host = host.strip("[]").split("%")[0]
        pids = sorted({int(part.split(",")[0]) for part in line.split("pid=")[1:]})
        found.append((pids[0], int(port), host))
    return found


def loopback(host):
    return host.startswith(("127.", "::ffff:127.")) or host in ("::1", "localhost")


def published(ports):
    """(host port, host) for each published TCP mapping in `docker ps`."""
    for part in ports.split(","):
        part = part.strip()
        if "->" not in part:
            continue
        left, right = part.split("->", 1)
        _, _, proto = right.rpartition("/")
        if proto != "tcp":
            continue
        host, _, port = left.rpartition(":")
        host = host.strip("[]").split("%")[0]
        if port.isdigit():
            yield int(port), host


def project(cwd):
    """The nearest directory at or above cwd, inside $HOME, with a marker."""
    path = cwd
    while path.startswith(HOME + os.sep):
        for marker in MARKERS:
            if os.path.exists(os.path.join(path, marker)):
                return path, marker
        path = os.path.dirname(path)
    return None, None


def plain(word):
    """A subcommand rather than a flag, a path or a value."""
    return word.isalpha() and word.islower()


def tool(script):
    """What a script path names: the package under node_modules, or the file."""
    parts = os.path.normpath(script).split("/")
    if "node_modules" in parts:
        index = len(parts) - 1 - parts[::-1].index("node_modules")
        rest = parts[index + 1:]
        if rest and rest[0] == ".bin" and len(rest) > 1:
            return rest[1]
        if rest and rest[0].startswith("@") and len(rest) > 1:
            return f"{rest[0]}/{rest[1]}"
        if rest:
            return rest[0]
    return os.path.basename(script)


def runner(name, args):
    """How the server reads to a person: `vite`, `astro dev`, `http.server`."""
    if name.startswith(INTERPRETERS):
        for index, arg in enumerate(args):
            if arg == "-m" and index + 1 < len(args):
                rest = args[index + 2:]
                return args[index + 1] + (f" {rest[0]}" if rest and plain(rest[0]) else "")
            if arg in ("run", "serve", "task") and name.startswith("deno"):
                continue
            if not arg.startswith("-"):
                rest = args[index + 1:]
                return tool(arg) + (f" {rest[0]}" if rest and plain(rest[0]) else "")
        return name
    return name + (f" {args[0]}" if args and plain(args[0]) else "")


def boot_time():
    try:
        with open("/proc/stat", encoding="ascii") as handle:
            for line in handle:
                if line.startswith("btime "):
                    return int(line.split()[1])
    except OSError:
        pass
    return 0


def started(pid, btime):
    """When the process started, in seconds since the epoch."""
    try:
        with open(f"/proc/{pid}/stat", encoding="ascii", errors="replace") as handle:
            fields = handle.read().rpartition(")")[2].split()
        return btime + int(fields[19]) // os.sysconf("SC_CLK_TCK")
    except (OSError, ValueError, IndexError):
        return 0


def describe(pid, btime):
    """The server behind a pid, or None when it is not a project's."""
    try:
        if os.stat(f"/proc/{pid}").st_uid != os.getuid():
            return None
        cwd = os.path.realpath(os.readlink(f"/proc/{pid}/cwd"))
        with open(f"/proc/{pid}/cmdline", "rb") as handle:
            argv = [part.decode(errors="replace") for part in handle.read().split(b"\0") if part]
        exe = os.readlink(f"/proc/{pid}/exe")
    except OSError:
        return None
    root, marker = project(cwd)
    if root is None or not argv:
        return None
    name = os.path.basename(exe).removesuffix(" (deleted)")
    family = next((kind for prefix, kind in KINDS.items() if name.startswith(prefix)), None)
    return {
        "pid": pid,
        "project": os.path.basename(root),
        "path": "~" + root[len(HOME):],
        "runner": runner(name, argv[1:]),
        "kind": family or MARKER_KINDS.get(marker or "", "other"),
        "started": started(pid, btime),
    }


def stopped_mappings(names):
    """Published (port, host) of stopped containers, read from their config.

    `docker ps -a` drops the port column once a container stops, so the
    mappings come back from HostConfig instead, one inspect for the batch.
    """
    if not names:
        return {}
    try:
        result = subprocess.run(
            ["docker", "inspect", "--format",
             "{{.Name}}|{{json .HostConfig.PortBindings}}"] + names,
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return {}
    if result.returncode != 0:
        return {}
    found = {}
    for line in result.stdout.splitlines():
        name, _, raw = line.partition("|")
        try:
            bindings = json.loads(raw) if raw else None
        except ValueError:
            continue
        if not isinstance(bindings, dict):
            continue
        mappings = []
        for key, items in bindings.items():
            if not key.endswith("/tcp"):
                continue
            for item in items or []:
                port = item.get("HostPort", "")
                if port.isdigit():
                    mappings.append((int(port), item.get("HostIp", "")))
        found[name.lstrip("/")] = mappings
    return found


def choose_main(rows):
    """The service that names the application, else the first with a port."""
    services = {row["service"] for row in rows}
    for name in MAIN_SERVICES:
        if name in services:
            return name
    published = [row for row in rows if row["ports"]]
    if published:
        return min(published, key=lambda row: row["port"])["service"]
    running = [row for row in rows if row["running"]]
    return (running or rows)[0]["service"]


def docker_containers():
    """A row per container this user can see, stopped ones included.

    Docker Desktop forwards ports from its own VM, so the sockets never name
    a host process (`ss` shows no pid for them). The CLI knows the owner,
    the Compose project, the state and the published ports, so it is the
    source here. One row per container: a service may publish two ports or
    none at all. A project's containers are grouped, the application's
    service first and the ones inside it after.
    """
    try:
        result = subprocess.run(
            ["docker", "ps", "-a", "--format", "{{json .}}"],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return []
    if result.returncode != 0:
        return []

    entries = []
    for line in result.stdout.splitlines():
        line = line.strip()
        if line == "":
            continue
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        labels = {}
        for part in (entry.get("Labels") or "").split(","):
            key, _, value = part.partition("=")
            if key:
                labels[key] = value
        working = labels.get("com.docker.compose.project.working_dir", "")
        project = labels.get("com.docker.compose.project", "")
        if working:
            project = os.path.basename(working)
        name = entry.get("Names") or project or entry.get("ID", "")[:12]
        mappings = list(published(entry.get("Ports", "")))
        entries.append((entry, labels, name, project, working, mappings))

    # A stopped container keeps no port column; ask its config for them.
    missing = [name for entry, _, name, _, _, mappings in entries
               if not mappings and entry.get("State") != "running"]
    extra = stopped_mappings(missing)

    rows = []
    for entry, labels, name, project, working, mappings in entries:
        if not mappings:
            mappings = extra.get(name, [])
        ports = sorted({port for port, _ in mappings})
        rows.append({
            "key": name,
            "pid": 0,
            "project": project or name,
            "path": ("~" + working[len(HOME):])
                if working.startswith(HOME) else working,
            "runner": entry.get("Image", ""),
            "kind": "docker",
            "started": 0,
            "since": entry.get("Status", ""),
            "state": entry.get("State", ""),
            "running": entry.get("State") == "running",
            "container": name,
            "service": labels.get("com.docker.compose.service", ""),
            "compose": labels.get("com.docker.compose.project", "") != "",
            "parent": labels.get("com.docker.compose.project", ""),
            "main": False,
            "depth": 0,
            "children": 0,
            "ports": ports,
            "port": ports[0] if ports else 0,
            "network": any(not loopback(host) for _, host in mappings),
        })

    # Group a Compose project's services: the application first, the ones
    # inside it after, running before stopped.
    groups = {}
    for row in rows:
        if row["compose"]:
            groups.setdefault(row["parent"], []).append(row)
    for members in groups.values():
        main = choose_main(members)
        for row in members:
            row["main"] = row["service"] == main
            row["depth"] = 0 if row["main"] else 1
            row["children"] = len(members) - 1 if row["main"] else 0

    ordered = []
    for project in sorted(groups):
        members = groups[project]
        members.sort(key=lambda row: (not row["main"], not row["running"],
                                      row["service"]))
        ordered.extend(members)
    loose = [row for row in rows if not row["compose"]]
    loose.sort(key=lambda row: (not row["running"], row["key"]))
    ordered.extend(loose)
    return ordered


def servers():
    """Every port this user's work is listening on, containers included."""
    native = {}
    listening = sockets()
    if listening is not None:
        btime = boot_time()
        known = {}
        for pid, port, host in listening:
            if pid not in known:
                known[pid] = describe(pid, btime)
            if known[pid] is None:
                continue
            row = native.setdefault(
                (pid, port), dict(known[pid], key=f"{pid}:{port}",
                                  container="", running=True, ports=[port],
                                  port=port, network=False))
            row["network"] = row["network"] or not loopback(host)
    containers = docker_containers()
    return sorted(native.values(), key=lambda row: (row["port"], row["project"])) \
        + containers


def alive(pid):
    try:
        os.kill(pid, 0)
        return True
    except ProcessLookupError:
        return False
    except PermissionError:
        return True


def wait(pid, seconds):
    deadline = time.monotonic() + seconds
    while time.monotonic() < deadline:
        if not alive(pid):
            return True
        time.sleep(0.1)
    return not alive(pid)


def stop(pid, port):
    """Interrupt the server's job as a terminal would, then terminate it."""
    listed = servers() or []
    if not any(row["pid"] == pid and row["port"] == port for row in listed):
        return {"error": f"nothing of yours is listening on {port} any more"}
    try:
        group = os.getpgid(pid)
        # Its own job in a terminal: the whole job, npm and all, as Ctrl+C.
        # Otherwise only the process, never a session leader's group or ours.
        if group != os.getsid(pid) and group != os.getpgid(0):
            os.killpg(group, signal.SIGINT)
        else:
            os.kill(pid, signal.SIGINT)
        if not wait(pid, 3):
            os.kill(pid, signal.SIGTERM)
    except ProcessLookupError:
        return {"stopped": True}
    except PermissionError as error:
        return {"error": str(error)}
    return {"stopped": wait(pid, 2)}


def stop_container(name):
    """Stop a container by name, the way the panel's round does."""
    if name == "":
        return {"error": "no container named"}
    try:
        listed = subprocess.run(
            ["docker", "ps", "--format", "{{.Names}}"],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"error": f"docker is not reachable: {error}"}
    if name not in listed.stdout.split():
        return {"error": f"no container named {name}"}
    try:
        done = subprocess.run(
            ["docker", "stop", name],
            capture_output=True, text=True, timeout=30, check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"error": f"docker could not stop {name}: {error}"}
    if done.returncode != 0:
        return {"error": done.stderr.strip() or f"docker could not stop {name}"}
    return {"stopped": True}


def start_container(name):
    """Start a container, or the whole Compose project it belongs to."""
    if name == "":
        return {"error": "no container named"}
    try:
        listed = subprocess.run(
            ["docker", "ps", "-a", "--format", "{{json .}}"],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"error": f"docker is not reachable: {error}"}

    entry = None
    for line in listed.stdout.splitlines():
        try:
            found = json.loads(line)
        except ValueError:
            continue
        if found.get("Names") == name:
            entry = found
            break
    if entry is None:
        return {"error": f"no container named {name}"}

    labels = {}
    for part in (entry.get("Labels") or "").split(","):
        key, _, value = part.partition("=")
        if key:
            labels[key] = value
    project = labels.get("com.docker.compose.project", "")
    working = labels.get("com.docker.compose.project.working_dir", "")
    configs = [path for path in
               labels.get("com.docker.compose.project.config_files", "").split(",")
               if path]

    # A Compose container is started with its project, so the dependencies
    # come up in order and a stack stopped with `compose stop` resumes whole.
    if project and working and configs:
        command = ["docker", "compose", "-p", project,
                   "--project-directory", working]
        for path in configs:
            command += ["-f", path]
        command += ["up", "-d", "--no-recreate"]
        try:
            done = subprocess.run(
                command, capture_output=True, text=True,
                timeout=DOCKER_START_TIMEOUT, check=False)
        except (OSError, subprocess.SubprocessError):
            done = None
        if done is not None and done.returncode == 0:
            return {"started": True, "project": project}

    # No Compose labels, or Compose could not do it: start the one container.
    try:
        done = subprocess.run(
            ["docker", "start", name],
            capture_output=True, text=True, timeout=30, check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"error": f"docker could not start {name}: {error}"}
    if done.returncode != 0:
        return {"error": done.stderr.strip() or f"docker could not start {name}"}
    return {"started": True}


def images():
    """Every image this user can see, one row per repository:tag."""
    try:
        result = subprocess.run(
            ["docker", "images", "--format", "{{json .}}"],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return []
    if result.returncode != 0:
        return []

    rows = []
    for line in result.stdout.splitlines():
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        repository = entry.get("Repository", "")
        tag = entry.get("Tag", "")
        ident = entry.get("ID", "")
        reference = (f"{repository}:{tag}"
                     if repository and repository != "<none>" else ident)
        used = entry.get("Containers", "0")
        rows.append({
            "key": f"image:{ident}:{reference}",
            "id": ident,
            "repository": repository,
            "tag": tag,
            "reference": reference,
            "size": entry.get("Size", ""),
            "created": entry.get("CreatedSince", ""),
            "containers": int(used) if str(used).isdigit() else 0,
        })
    rows.sort(key=lambda row: (row["reference"].startswith("<none>"),
                               row["reference"]))
    return rows


def volumes():
    """Every named volume, with the Compose project that owns it."""
    try:
        result = subprocess.run(
            ["docker", "volume", "ls", "--format", "{{json .}}"],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return []
    if result.returncode != 0:
        return []

    rows = []
    for line in result.stdout.splitlines():
        try:
            entry = json.loads(line)
        except ValueError:
            continue
        labels = {}
        for part in (entry.get("Labels") or "").split(","):
            key, _, value = part.partition("=")
            if key:
                labels[key] = value
        name = entry.get("Name", "")
        rows.append({
            "key": f"volume:{name}",
            "name": name,
            "driver": entry.get("Driver", ""),
            "scope": entry.get("Scope", ""),
            "mountpoint": entry.get("Mountpoint", ""),
            "project": labels.get("com.docker.compose.project", ""),
        })
    rows.sort(key=lambda row: row["name"])
    return rows


def image_info(name):
    """The exposed TCP ports of an image, for the run form's suggestion."""
    if name == "":
        return {"image": name, "ports": []}
    try:
        result = subprocess.run(
            ["docker", "image", "inspect", "--format",
             "{{json .Config.ExposedPorts}}", name],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"image": name, "ports": [], "error": str(error)}
    if result.returncode != 0:
        return {"image": name, "ports": [],
                "error": result.stderr.strip() or f"no image named {name}"}
    try:
        exposed = json.loads(result.stdout) if result.stdout.strip() else None
    except ValueError:
        exposed = None
    ports = []
    if isinstance(exposed, dict):
        for key in exposed:
            number, _, protocol = key.partition("/")
            if protocol in ("", "tcp") and number.isdigit():
                ports.append(int(number))
    return {"image": name, "ports": sorted(set(ports))}


def published_args(text):
    """`-p host:container` for `3000` or `8080:3000, 3001`, or an error."""
    args = []
    for token in re.split(r"[,\s]+", text.strip()):
        if token == "":
            continue
        host, _, container = token.partition(":")
        container = container or host
        if not host.isdigit() or not container.isdigit():
            return None, f"not a port: {token}"
        host, container = int(host), int(container)
        if not (1 <= host <= 65535 and 1 <= container <= 65535):
            return None, f"out of range: {token}"
        args += ["-p", f"{host}:{container}"]
    return args, None


def env_args(text):
    """`-e KEY=value` for every line, or an error."""
    args = []
    for line in text.replace(";", "\n").splitlines():
        line = line.strip()
        if line == "":
            continue
        if "=" not in line:
            return None, f"not KEY=value: {line}"
        key = line.split("=", 1)[0].strip()
        if not re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", key):
            return None, f"not a variable name: {key}"
        args += ["-e", line]
    return args, None


def container_name(image, requested):
    """The requested name, or the image with the time, made unique."""
    if requested != "":
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9_.-]*", requested):
            return None, f"not a container name: {requested}"
        return requested, None
    base = os.path.basename(image.split("@")[0]).split(":")[0]
    base = re.sub(r"[^a-z0-9_.-]+", "-", base.lower()).strip("-") or "container"
    name = f"{base}-{time.strftime('%H%M%S')}"
    try:
        done = subprocess.run(
            ["docker", "ps", "-a", "--format", "{{.Names}}"],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
        held = set(done.stdout.split())
    except (OSError, subprocess.SubprocessError):
        held = set()
    if name in held:
        for index in range(2, 100):
            candidate = f"{name}-{index}"
            if candidate not in held:
                return candidate, None
        return None, f"no free name near {name}"
    return name, None


def run_image(payload):
    """Run an image detached, with the form's ports, environment and command."""
    image = str(payload.get("image", "")).strip()
    if image == "":
        return {"error": "no image given"}
    try:
        exists = subprocess.run(
            ["docker", "image", "inspect", image],
            capture_output=True, text=True, timeout=DOCKER_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"error": f"docker is not reachable: {error}"}
    if exists.returncode != 0:
        return {"error": exists.stderr.strip() or f"no image named {image}"}

    name, error = container_name(image, str(payload.get("name", "")).strip())
    if error:
        return {"error": error}
    ports, error = published_args(str(payload.get("ports", "")))
    if error:
        return {"error": error}
    environment, error = env_args(str(payload.get("env", "")))
    if error:
        return {"error": error}
    try:
        command = shlex.split(str(payload.get("command", "")))
    except ValueError as problem:
        return {"error": f"cannot read the command: {problem}"}

    argv = ["docker", "run", "-d", "--name", name] + ports + environment
    argv += [image] + command
    try:
        done = subprocess.run(
            argv, capture_output=True, text=True,
            timeout=DOCKER_RUN_TIMEOUT, check=False,
        )
    except (OSError, subprocess.SubprocessError) as error:
        return {"error": f"docker could not run {image}: {error}"}
    if done.returncode != 0:
        return {"error": done.stderr.strip() or f"docker could not run {image}"}
    return {"started": True, "name": name}


def main():
    verb = sys.argv[1] if len(sys.argv) > 1 else "list"
    if verb == "list":
        print(json.dumps({"servers": servers()}))
    elif verb == "stop" and len(sys.argv) == 4 and sys.argv[2].isdigit() and sys.argv[3].isdigit():
        print(json.dumps(stop(int(sys.argv[2]), int(sys.argv[3]))))
    elif verb == "stop-container" and len(sys.argv) == 3:
        print(json.dumps(stop_container(sys.argv[2])))
    elif verb == "start-container" and len(sys.argv) == 3:
        print(json.dumps(start_container(sys.argv[2])))
    elif verb == "images":
        print(json.dumps({"images": images()}))
    elif verb == "volumes":
        print(json.dumps({"volumes": volumes()}))
    elif verb == "image-info" and len(sys.argv) == 3:
        print(json.dumps(image_info(sys.argv[2])))
    elif verb == "run-image" and len(sys.argv) == 3:
        try:
            payload = json.loads(sys.argv[2])
        except ValueError:
            payload = None
        if not isinstance(payload, dict):
            print(json.dumps({"error": "bad payload"}))
        else:
            print(json.dumps(run_image(payload)))
    else:
        print(__doc__, file=sys.stderr)
        sys.exit(2)


if __name__ == "__main__":
    main()
