"""Run with the module's venv for YAML tests. No live services are modified."""

import importlib.util
import os
import socket
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import probe


class ServiceTests(unittest.TestCase):
    @patch.object(probe.subprocess, "run")
    def test_user_manager(self, run):
        run.return_value = subprocess.CompletedProcess(
            [], 0, stdout="MainPID=42\nActiveState=active\n"
        )
        self.assertEqual(probe.service_pid(), 42)
        self.assertIn("--user", run.call_args.args[0])
        self.assertIn("mihomo.service", run.call_args.args[0])
        run.return_value.stdout = "MainPID=0\nActiveState=inactive\n"
        self.assertEqual(probe.probe(), "inactive")
        run.return_value.returncode = 1
        self.assertEqual(probe.probe(), "manager-unavailable")
        run.side_effect = subprocess.TimeoutExpired("systemctl", 0.6)
        self.assertEqual(probe.probe(), "timeout")


class ProbeTests(unittest.TestCase):
    def setUp(self):
        sandbox = tempfile.TemporaryDirectory()
        self.addCleanup(sandbox.cleanup)
        self.proc = Path(sandbox.name)
        self.process = self.proc / "42"
        (self.process / "fd").mkdir(parents=True)
        (self.process / "ns").mkdir()
        (self.proc / "net").mkdir()
        (self.proc / "self").symlink_to(self.process)
        (self.process / "ns/net").touch()
        (self.process / "exe").symlink_to(self.proc / "bin/mihomo")
        self.runtime = self.proc / "runtime.yaml"
        self.runtime.write_text(
            "mixed-port: 17891\nexternal-controller: 127.0.0.1:19092\n"
        )
        (self.process / "cmdline").write_bytes(
            b"mihomo\0-f\0" + bytes(self.runtime) + b"\0"
        )
        for inode in (100, 101):
            (self.process / "fd" / str(inode)).symlink_to(f"socket:[{inode}]")
        self.table = self.proc / "net/tcp"
        self.table.write_text("header\n" + self.row(17891, 100) + self.row(19092, 101))
        manager = patch.object(probe, "service_pid", return_value=42)
        self.pid = manager.start()
        self.addCleanup(manager.stop)

    @staticmethod
    def row(port, inode, uid=None):
        uid = os.geteuid() if uid is None else uid
        addr = int.from_bytes(socket.inet_aton("127.0.0.1"), sys.byteorder)
        return f"0: {addr:08X}:{port:04X} 00000000:0000 0A 0:0 0:0 0 {uid} 0 {inode}\n"

    def test_wrong_process_or_namespace(self):
        (self.process / "exe").unlink()
        (self.process / "exe").symlink_to(self.proc / "other")
        self.assertEqual(probe.probe(self.proc), "unexpected-executable")
        (self.proc / "self").unlink()
        (self.proc / "self/ns").mkdir(parents=True)
        (self.proc / "self/ns/net").touch()
        self.assertEqual(probe.probe(self.proc), "different-network")

    @patch.object(probe, "configured_ports", return_value=[17891, 19092])
    def test_ownership_and_restart(self, _ports):
        self.assertEqual(probe.probe(self.proc), "ready:17891")
        for contents, reason in [
            (self.row(17891, 100), "not-listening"),
            (self.row(17891, 100) + self.row(19092, 99), "port-conflict"),
            (self.row(17891, 99) + self.row(19092, 101), "port-conflict"),
            (
                self.row(17891, 100, os.geteuid() + 1) + self.row(19092, 101),
                "port-conflict",
            ),
        ]:
            self.table.write_text("header\n" + contents)
            self.assertEqual(probe.probe(self.proc), reason)
        self.table.write_text("header\n" + self.row(17891, 100) + self.row(19092, 101))
        self.pid.side_effect = [42, 43]
        self.assertEqual(probe.probe(self.proc), "service-changed")

    @unittest.skipUnless(
        importlib.util.find_spec("yaml"), "use proxy venv for YAML tests"
    )
    def test_real_yaml(self):
        self.assertEqual(probe.probe(self.proc), "ready:17891")
        for contents, reason in [
            ("mixed-port: 17891\nproxies: [{port: 9090}]", "ready:17891"),
            ("mixed-port: 17891\nmixed-port: 9090", "ambiguous-config"),
            ("mixed-port: 65536", "invalid-port"),
            ("mixed-port: invalid-value", "invalid-port"),
            ("mixed-port: [", "invalid-config"),
            ("mixed-port: 17891\nexternal-controller: :17891", "port-conflict"),
        ]:
            self.runtime.write_text(contents)
            self.assertEqual(probe.probe(self.proc), reason)

    @unittest.skipUnless(sys.platform.startswith("linux"), "Linux procfs only")
    def test_real_listener(self):
        with socket.socket() as listener:
            listener.bind(("127.0.0.1", 0))
            listener.listen()
            port = listener.getsockname()[1]
            with (
                patch.object(probe, "runtime_file", return_value=self.runtime),
                patch.object(probe, "configured_ports", return_value=[port]),
            ):
                self.assertEqual(
                    probe.verify(Path("/proc/self"), Path("/proc/net")), port
                )


if __name__ == "__main__":
    unittest.main()
