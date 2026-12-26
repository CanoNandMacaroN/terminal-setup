"""Verify the running user's mihomo instance. Only return a reason or a port."""

import ipaddress
import os
import re
import signal
import subprocess
import sys
from pathlib import Path


class Unavailable(Exception):
    """Reasons are fixed strings. Never include config contents or command output."""


def service_pid():
    result = subprocess.run(
        [
            "systemctl",
            "--user",
            "show",
            "-p",
            "MainPID",
            "-p",
            "ActiveState",
            "mihomo.service",
        ],
        check=False,
        stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        timeout=0.6,
        text=True,
    )
    if result.returncode:
        raise Unavailable("manager-unavailable")
    state = dict(line.split("=", 1) for line in result.stdout.splitlines())
    if state.get("ActiveState") != "active":
        raise Unavailable("inactive")
    pid = int(state["MainPID"])
    if pid <= 1:
        raise Unavailable("unknown-pid")
    return pid


def runtime_file(process):
    if process.stat().st_uid != os.geteuid():
        raise Unavailable("foreign-process")
    if Path(os.readlink(process / "exe")).name not in ("mihomo", "clash", "clash-meta"):
        raise Unavailable("unexpected-executable")
    args = os.fsdecode((process / "cmdline").read_bytes()).rstrip("\0").split("\0")[1:]
    # Only support the explicit runtime file used by clashctl, never a subscription.
    paths = []
    for index, arg in enumerate(args):
        flag, sep, value = arg.partition("=")
        if flag in ("-f", "--f"):
            paths.append(Path(value if sep else args[index + 1]))
        if flag.lstrip("-") in ("config", "ext-ctl", "ext-ctl-unix"):
            raise Unavailable("config-override")
    if len(paths) != 1 or not paths[0].is_absolute():
        raise Unavailable("unknown-config")
    return paths[0]


def configured_ports(path):
    try:
        import yaml
    except ImportError:
        raise Unavailable("missing-yaml") from None
    if not path.is_file() or path.stat().st_uid != os.geteuid():
        raise Unavailable("unknown-config")
    limit = 8 * 1024 * 1024
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    if len(data) > limit:
        raise Unavailable("config-too-large")
    try:
        root = yaml.compose(data, Loader=getattr(yaml, "CSafeLoader", yaml.SafeLoader))
    except yaml.YAMLError:
        raise Unavailable("invalid-config") from None
    if not isinstance(root, yaml.MappingNode):
        raise Unavailable("invalid-config")
    values = {}
    for key, node in root.value:
        if not isinstance(key, yaml.ScalarNode) or key.value == "<<":
            raise Unavailable("ambiguous-config")
        if key.value in ("mixed-port", "external-controller"):
            if key.value in values or not isinstance(node, yaml.ScalarNode):
                raise Unavailable("ambiguous-config")
            values[key.value] = node.value

    def port(value):
        if not re.fullmatch("[1-9][0-9]{0,4}", value) or int(value) > 65535:
            raise Unavailable("invalid-port")
        return int(value)

    mixed = port(values.get("mixed-port", ""))
    controller = values.get("external-controller")
    ports = [mixed]
    if controller:
        host, sep, number = controller.rpartition(":")
        if not sep or host not in (
            "",
            "localhost",
            "127.0.0.1",
            "0.0.0.0",
            "[::]",
            "[::1]",
        ):
            raise Unavailable("unknown-controller")
        ports.append(port(number))
        if ports[1] == mixed:
            raise Unavailable("port-conflict")
    return ports


def listeners(net, ports):
    """Read the local namespace's TCP tables, considering only the configured ports."""
    result = {port: [] for port in ports}
    for name in ("tcp", "tcp6"):
        table = net / name
        if name == "tcp6" and not table.exists():
            continue
        with table.open() as rows:
            next(rows)
            for row in rows:
                fields = row.split()
                if fields[3] != "0A":  # TCP_LISTEN
                    continue
                addr, number = fields[1].split(":")
                port = int(number, 16)
                if port not in result:
                    continue
                packed = b"".join(
                    int(addr[i : i + 8], 16).to_bytes(4, sys.byteorder)
                    for i in range(0, len(addr), 8)
                )
                ip = ipaddress.ip_address(packed)
                if isinstance(ip, ipaddress.IPv6Address) and ip.ipv4_mapped:
                    ip = ip.ipv4_mapped
                if ip.is_unspecified or str(ip) == "127.0.0.1" or str(ip) == "::1":
                    result[port].append((ip, int(fields[7]), fields[9]))
    return result


def verify(process, net):
    path = runtime_file(process)
    before = path.stat()
    ports = configured_ports(path)
    bound = listeners(net, ports)
    sockets = set()
    for fd in (process / "fd").iterdir():
        try:
            link = os.readlink(fd)
        except FileNotFoundError:  # The service closed an unrelated fd.
            continue
        if link.startswith("socket:["):
            sockets.add(link)
    for port, entries in bound.items():
        if not entries:
            raise Unavailable("not-listening")
        for ip, uid, inode in entries:
            if uid != os.geteuid() or f"socket:[{inode}]" not in sockets:
                raise Unavailable("port-conflict")
        # Require an IPv4 listener that serves the address exported to clients.
        if port == ports[0] and not any(ip.version == 4 for ip, _, _ in entries):
            raise Unavailable("no-ipv4-listener")
    after = path.stat()
    if (before.st_ino, before.st_mtime_ns) != (after.st_ino, after.st_mtime_ns):
        raise Unavailable("config-changed")
    return ports[0]


def probe(proc=Path("/proc")):
    try:
        pid = service_pid()
        process = proc / str(pid)
        if not os.path.samefile(process / "ns/net", proc / "self/ns/net"):
            raise Unavailable("different-network")
        port = verify(process, proc / "net")
        if service_pid() != pid:
            raise Unavailable("service-changed")
        return f"ready:{port}"
    except Unavailable as exc:
        return str(exc)
    except subprocess.TimeoutExpired:
        return "timeout"
    except (OSError, ValueError, IndexError, KeyError, RecursionError, StopIteration):
        return "unverified"


if __name__ == "__main__":
    signal.alarm(2)
    print(probe())
