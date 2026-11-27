"""Supervise publications, competition and optional product work in one container."""

from __future__ import annotations

import argparse
import logging
import os
import signal
import subprocess
import sys
import time

log = logging.getLogger("bmt.service_worker")


def _product_priority():
    # This supervisor is single-threaded; the pre-exec hook makes only this
    # syscall, before product code imports or starts database/CPU work.
    os.setpriority(os.PRIO_PROCESS, 0, 19)


def _spawn(role, command):
    if role == "verifier":
        environment = {"HOME": "/tmp/bmt", "LANG": "C.UTF-8"}
    else:
        environment = {k: v for k, v in os.environ.items() if not (
            k.startswith(("BMT_ADMIN_", "BMT_STUDIO_STAFF_", "BMT_STUDIO_MONITOR_")) or
            k in ("BMT_STUDIO_MONITOR_SOURCE_TOKENS", "BMT_STUDIO_MONITOR_WEBHOOK_KEY",
                  "BMT_API_DB_PASSWORD", "BMT_ADMIN_DB_PASSWORD", "BMT_MIGRATOR_DB_PASSWORD"))}
        environment["BMT_WORKLOAD_ROLE"] = "worker"
    options = {"start_new_session": os.name == "posix", "env": environment}
    if role in ("product", "ranking", "packing") and sys.platform.startswith("linux"):
        options["preexec_fn"] = _product_priority
    return subprocess.Popen(command, **options)


def _adopt_descendants():
    if not sys.platform.startswith("linux") or os.getpid() == 1:
        return
    # PID 1 already adopts descendants. A standalone Linux supervisor must do
    # the same so a misbehaving child cannot leave an unreaped verifier behind.
    import ctypes

    library = ctypes.CDLL(None, use_errno=True)
    if library.prctl(36, 1, 0, 0, 0) != 0:  # Linux PR_SET_CHILD_SUBREAPER
        raise OSError(ctypes.get_errno(), "Cannot supervise descendant cleanup")


def _reap_adopted():
    if os.name != "posix":
        return False
    while True:
        try:
            pid, _status = os.waitpid(-1, os.WNOHANG)
        except ChildProcessError:
            return False
        if pid == 0:
            return True


def _signal_child(child, signum):
    if child.poll() is None:
        try:
            child.send_signal(signum)
        except ProcessLookupError:
            pass


def _kill_group(child):
    if os.name == "posix":
        try:
            os.killpg(child.pid, signal.SIGKILL)
            return True
        except ProcessLookupError:
            return False
    if child.poll() is None:
        child.kill()
        return True
    return False


def supervise(*, telemetry_enabled=False, ranking_enabled=False, packing_enabled=False, with_verifier=False, shutdown_seconds=7.0, commands=None, child_factory=_spawn):
    """Fixed shipping roles; commands/factory injection is for process tests only.

    Normal exit requires a stop request, clean child exits and no forced cleanup.
    A daemon exiting by itself, including exit zero, stops its peer and fails the
    service so an unhealthy product process cannot hide behind worker readiness.
    """
    if not 0.1 <= shutdown_seconds <= 300:
        raise ValueError("Invalid bounded service shutdown budget")
    shipping = {
        "verifier": (sys.executable, "-m", "bmt_backend.verifier_channel"),
        "worker": (sys.executable, "-m", "bmt_backend.worker"),
        "publication": (sys.executable, "-m", "bmt_backend.publication_worker"),
        "discovery": (sys.executable, "-m", "bmt_backend.discovery_worker"),
        "product": (sys.executable, "-m", "bmt_backend.product_worker"),
        "ranking": (sys.executable, "-m", "bmt_backend.world_ranking_worker"),
        "packing": (sys.executable, "-m", "bmt_backend.packed_storage"),
    }
    selected = commands if commands is not None else shipping
    roles = ("worker", "publication", "discovery", "product") if telemetry_enabled else ("worker", "publication", "discovery")
    if ranking_enabled:
        roles += ("ranking",)
    if packing_enabled:
        roles += ("packing",)
    if with_verifier:
        roles = ("verifier", *roles)
    children, previous = {}, {}
    requested_at, requested_signal, failed = None, None, False

    def stop(signum, _frame):
        nonlocal requested_at, requested_signal
        if requested_at is None:
            requested_at, requested_signal = time.monotonic(), signum

    _adopt_descendants()
    try:
        for signum in (signal.SIGTERM, signal.SIGINT):
            previous[signum] = signal.getsignal(signum)
            signal.signal(signum, stop)
        for role in roles:
            if requested_at is not None:
                break
            children[role] = child_factory(role, selected[role])
            log.info("service_child_started role=%s pid=%s", role, children[role].pid)
        while requested_at is None:
            for role, child in children.items():
                code = child.poll()
                if code is not None:
                    log.error("service_child_exited role=%s code=%s", role, code)
                    failed = True
                    requested_at, requested_signal = time.monotonic(), signal.SIGTERM
                    break
            if requested_at is None:
                time.sleep(0.05)
    except (OSError, KeyError, subprocess.SubprocessError):
        log.exception("service_child_launch_failed")
        failed = True
        requested_at, requested_signal = time.monotonic(), signal.SIGTERM
    finally:
        if requested_at is None:
            requested_at, requested_signal = time.monotonic(), signal.SIGTERM
        # Signal the child PID, not its whole group: the competitive worker owns
        # its verifier cancellation and retains its existing finish grace.
        for role, child in children.items():
            if role != "verifier":
                _signal_child(child, requested_signal)
        deadline = requested_at + shutdown_seconds
        while any(child.poll() is None for role, child in children.items() if role != "verifier") and time.monotonic() < deadline:
            time.sleep(min(0.05, max(0, deadline - time.monotonic())))
        if "verifier" in children:
            _signal_child(children["verifier"], requested_signal)
        while any(child.poll() is None for child in children.values()) and time.monotonic() < deadline:
            time.sleep(min(0.05, max(0, deadline - time.monotonic())))
        for child in children.values():
            if child.poll() is None:
                failed = _kill_group(child) or failed
        # Reap tracked children first; generic waitpid must not steal their exit
        # status and accidentally report a failed worker as a clean shutdown.
        for role, child in children.items():
            try:
                code = child.wait(timeout=1)
            except subprocess.TimeoutExpired:
                log.error("service_child_did_not_stop role=%s", role)
                failed = True
                continue
            if code != 0 and not (role == "verifier" and code == -requested_signal):
                failed = True
        _reap_adopted()
        for child in children.values():
            # A direct child can exit without cleaning up its own descendants.
            failed = _kill_group(child) or failed
        reaping_until = time.monotonic() + 0.5
        while _reap_adopted() and time.monotonic() < reaping_until:
            time.sleep(0.01)
        for signum, handler in previous.items():
            signal.signal(signum, handler)
    return 1 if failed else 0


def main(argv=None):
    from .config import Settings

    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--with-verifier", action="store_true")
    args = parser.parse_args(argv)
    settings = Settings.from_env()
    logging.basicConfig(level=logging.INFO)
    return supervise(telemetry_enabled=settings.telemetry_enabled,
        ranking_enabled=bool(settings.world_ranking_launch_week),
        packing_enabled=settings.object_packing_enabled,
        with_verifier=args.with_verifier,
        shutdown_seconds=settings.worker_shutdown_grace_seconds + 2)


if __name__ == "__main__":
    raise SystemExit(main())
