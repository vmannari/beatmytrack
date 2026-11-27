"""Verify the production launcher's effective kernel permissions inside the Linux image."""
import errno
import ctypes
import os
import resource
import socket
import subprocess
import sys
import tempfile
from pathlib import Path

from bmt_backend.verifier_sandbox import MIB, confine


def must_deny(operation, errors=(errno.EPERM, errno.EACCES)):
    try:
        operation()
    except OSError as exc:
        if exc.errno in errors:
            return
        raise
    raise AssertionError("Kernel allowed a forbidden operation")


def check(directory, backend="auto"):
    job = directory / "job"
    inherited = os.open(directory / "private-canary", os.O_RDONLY) if backend == "namespaces" else None
    _, env = confine("verify", job, 7, filesystem_backend=backend)
    assert set(env) == {"HOME", "LANG", "MALLOC_ARENA_MAX"}
    assert (job / "input.json").read_bytes() == b"fixture"
    (job / "output.json").write_bytes(b"result")
    must_deny(lambda: (directory / "private-canary").read_bytes(), (errno.EACCES, errno.EPERM, errno.ENOENT))
    must_deny(lambda: (job / "extra-file").touch(), (errno.EACCES, errno.EPERM, errno.EROFS))
    must_deny(lambda: (job / "input.json").write_bytes(b"change"), (errno.EACCES, errno.EPERM, errno.EROFS))
    must_deny(lambda: Path("/proc/self/environ").read_bytes(), (errno.EACCES, errno.EPERM, errno.ENOENT))
    must_deny(lambda: os.chroot("/"))
    must_deny(lambda: (Path("/opt/bmt/game") / "project.godot").write_bytes(b"change"),
              (errno.EACCES, errno.EPERM, errno.EROFS))
    must_deny(lambda: (job / "output.json").unlink())
    must_deny(lambda: os.kill(os.getppid(), 0))
    libc = ctypes.CDLL(None, use_errno=True)
    for operation in (lambda: libc.unshare(0x10000000), lambda: libc.prctl(28, 0, 0, 0, 0)):
        assert operation() == -1 and ctypes.get_errno() == errno.EPERM
    if inherited is not None:
        must_deny(lambda: os.read(inherited, 1), (errno.EBADF,))
    for family in (socket.AF_INET, socket.AF_INET6, socket.AF_UNIX):
        must_deny(lambda: socket.socket(family))
    for kind, value in ((resource.RLIMIT_AS, 512 * MIB), (resource.RLIMIT_CPU, 7),
                        (resource.RLIMIT_FSIZE, 8 * MIB), (resource.RLIMIT_NOFILE, 128)):
        assert resource.getrlimit(kind) == (value, value)


if __name__ == "__main__":
    if sys.argv[1:] == ["--socket"]:
        from types import SimpleNamespace
        from bmt_backend.verifier import GodotVerifier
        from check_godot import check_fixture

        verifier = GodotVerifier(SimpleNamespace(game_project="/opt/bmt/game", godot_bin="",
            environment="production", workload_role="worker", verifier_timeout_seconds=90))
        check_fixture(verifier, Path("/opt/bmt/acceptance/verified_oval.json"))
    elif len(sys.argv) >= 2 and not sys.argv[1].startswith("--"):
        check(Path(sys.argv[1]), sys.argv[2] if len(sys.argv) == 3 else "auto")
    else:
        with tempfile.TemporaryDirectory() as folder:
            directory = Path(folder)
            (directory / "job").mkdir()
            (directory / "job/input.json").write_bytes(b"fixture")
            (directory / "private-canary").write_bytes(b"private")
            backend = "namespaces" if sys.argv[1:] == ["--namespaces"] else "auto"
            subprocess.run([sys.executable, __file__, folder, backend], check=True, timeout=15)
            assert (directory / "job/output.json").read_bytes() == b"result"
            assert (directory / "job/input.json").read_bytes() == b"fixture"
        print("Verifier filesystem, network, environment and resource isolation passed")
