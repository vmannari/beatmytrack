"""Linux launcher for one pinned Godot job. Run in a fresh interpreter before exec."""
import ctypes as C
import errno
import os
import resource
import sys
from pathlib import Path

GODOT = Path("/usr/local/bin/godot")
PROJECT = Path("/opt/bmt/game")
MIB = 1024 * 1024


def checked(result):
    if result < 0:
        code = C.get_errno() or errno.EPERM
        raise OSError(code, os.strerror(code))
    return result


def filesystem(libc, readable, writable):
    # Linux landlock UAPI. ABI 3 adds TRUNCATE to the original path rights.
    create, add, restrict = 444, 445, 446
    if libc.syscall(create, 0, 0, 1) < 3:
        namespace_filesystem(libc, readable, writable)
        return
    handled = C.c_uint64((1 << 15) - 1)
    rules = checked(libc.syscall(create, C.byref(handled), C.sizeof(handled), 0))

    class PathRule(C.Structure):
        _pack_ = 1
        _fields_ = [("access", C.c_uint64), ("fd", C.c_int32)]

    read, list_dir, execute, write, truncate = 4, 8, 1, 2, 1 << 14
    def allow(path, access):
        fd = os.open(path, os.O_PATH | os.O_CLOEXEC)
        try:
            checked(libc.syscall(add, rules, 1, C.byref(PathRule(access, fd)), 0))
        finally:
            os.close(fd)

    try:
        allow(GODOT, read | execute)
        allow("/lib64/ld-linux-x86-64.so.2", read | execute)
        for directory in ("/usr/lib", "/etc/fonts", "/usr/share/fonts", "/usr/share/fontconfig", "/var/cache/fontconfig"):
            if os.path.isdir(directory):
                allow(directory, read | list_dir)
        allow(PROJECT, read | list_dir)
        for path in (*readable, "/dev/urandom", "/etc/ld.so.cache", "/etc/localtime", "/etc/ssl/certs/ca-certificates.crt"):
            if os.path.isfile(path) or path == "/dev/urandom":
                allow(path, read)
        for path in writable:
            allow(path, read | write | truncate)
        allow("/dev/null", read | write)
        checked(libc.syscall(restrict, rules, 0))
    finally:
        os.close(rules)


def namespace_filesystem(libc, readable, writable):
    """Build the same file allowlist in an unprivileged private mount namespace."""
    uid, gid = os.getuid(), os.getgid()
    checked(libc.unshare(0x10000000 | 0x20000))  # CLONE_NEWUSER | CLONE_NEWNS
    Path("/proc/self/setgroups").write_text("deny")
    Path("/proc/self/uid_map").write_text(f"0 {uid} 1")
    Path("/proc/self/gid_map").write_text(f"0 {gid} 1")

    def mount(source, target, kind=None, flags=0, options=None):
        checked(libc.mount(os.fsencode(source) if source is not None else None,
                           os.fsencode(target), os.fsencode(kind) if kind else None,
                           C.c_ulong(flags), options))

    mount(None, "/", flags=0x4000 | 0x40000)  # MS_REC | MS_PRIVATE
    folder = Path.cwd()
    root = folder / ".sandbox-root"
    root.mkdir(mode=0o700)
    mount("tmpfs", root, "tmpfs", 2, b"size=1m,mode=0755")
    # Debian's loader uses both merged-/usr aliases.
    (root / "lib").symlink_to("usr/lib")
    (root / "lib64").symlink_to("usr/lib64")

    def bind(source, *, readonly=True):
        source = Path(source)
        target = root / source.relative_to("/")
        target.parent.mkdir(parents=True, exist_ok=True)
        if source.is_dir():
            target.mkdir(exist_ok=True)
        else:
            target.touch()
        mount(source, target, flags=4096)  # MS_BIND, without importing submounts
        # Preserve flags locked by an enclosing container mount namespace.
        original = os.statvfs(source).f_flag
        flags = original & (1 | 2 | 4 | 8 | 1024 | 2048)
        if original & getattr(os, "ST_RELATIME", 4096):
            flags |= 1 << 21
        mount(None, target, flags=4096 | 32 | 2 | flags | int(readonly))

    for path in (GODOT, PROJECT, Path("/usr/lib"), Path("/usr/lib64"),
                 Path("/etc/fonts"), Path("/usr/share/fonts"), Path("/usr/share/fontconfig"),
                 Path("/var/cache/fontconfig"), Path("/etc/ld.so.cache"), Path("/etc/localtime"),
                 Path("/etc/ssl/certs/ca-certificates.crt"), Path("/dev/urandom"), *readable):
        if path.exists():
            bind(path)
    bind("/dev/null", readonly=False)
    for path in writable:
        bind(path, readonly=False)
    for directory in HOME_DIRECTORIES:
        (root / folder.relative_to("/") / directory).mkdir(parents=True, exist_ok=True)
    mount(None, root, flags=32 | 1 | 2)  # MS_REMOUNT | MS_RDONLY | MS_NOSUID
    os.chroot(root)
    os.chdir(folder)
    os.closerange(3, 128)

    # Namespace UID 0 maps only to the original unprivileged container UID.
    # Lock out root's exec-time capability gains, then clear every capability.
    checked(libc.prctl(28, 15, 0, 0, 0))  # PR_SET_SECUREBITS, NOROOT + NO_SETUID_FIXUP, locked
    for capability in range(64):
        if libc.prctl(24, capability, 0, 0, 0) < 0:  # PR_CAPBSET_DROP
            if C.get_errno() == errno.EINVAL:
                break
            checked(-1)

    class Header(C.Structure):
        _fields_ = [("version", C.c_uint32), ("pid", C.c_int)]

    class Data(C.Structure):
        _fields_ = [("effective", C.c_uint32), ("permitted", C.c_uint32), ("inheritable", C.c_uint32)]

    header, data = Header(0x20080522, 0), (Data * 2)()
    checked(libc.capset(C.byref(header), C.byref(data)))
    checked(libc.capget(C.byref(header), C.byref(data)))
    if any(value for item in data for value in (item.effective, item.permitted, item.inheritable)):
        raise RuntimeError("Verifier namespace capabilities were not cleared")


def syscalls():
    # Default deny includes sockets of every family, io_uring, process inspection,
    # signals to other processes, namespace changes and creating child processes.
    scm = C.CDLL("libseccomp.so.2")
    scm.seccomp_init.argtypes = [C.c_uint32]
    scm.seccomp_init.restype = C.c_void_p
    scm.seccomp_syscall_resolve_name.argtypes = [C.c_char_p]

    class Compare(C.Structure):
        _fields_ = [("arg", C.c_uint), ("op", C.c_uint), ("a", C.c_uint64), ("b", C.c_uint64)]

    scm.seccomp_rule_add_array.argtypes = [C.c_void_p, C.c_uint32, C.c_int, C.c_uint, C.POINTER(Compare)]
    scm.seccomp_load.argtypes = scm.seccomp_release.argtypes = [C.c_void_p]
    allow, deny = 0x7fff0000, 0x00050000
    context = scm.seccomp_init(deny | errno.EPERM)
    if not context:
        raise RuntimeError("Cannot allocate verifier syscall filter")

    def rule(name, action=allow, condition=None):
        nr = scm.seccomp_syscall_resolve_name(name.encode())
        if nr >= 0:
            result = scm.seccomp_rule_add_array(context, action, nr, int(condition is not None),
                                                C.byref(condition) if condition is not None else None)
            if result < 0:
                raise OSError(-result, name)
    try:
        for name in """
            read write readv writev pread64 pwrite64 close close_range fstat newfstatat stat lstat
            statx statfs fstatfs access faccessat faccessat2 getdents64 readlink readlinkat
            open openat lseek getcwd chdir fchdir dup dup2 dup3 ftruncate fsync fdatasync
            mmap mprotect mremap munmap brk madvise arch_prctl set_tid_address set_robust_list rseq
            futex futex_waitv clock_gettime clock_getres clock_nanosleep nanosleep gettimeofday
            time getpid getppid gettid getuid geteuid getgid getegid getgroups getresuid getresgid
            uname sysinfo getrusage getrlimit sched_getaffinity sched_yield sched_getparam
            sched_getscheduler getpriority getcpu getrandom times umask
            rt_sigaction rt_sigprocmask rt_sigreturn sigaltstack restart_syscall
            poll ppoll select pselect6 epoll_create1 epoll_ctl epoll_wait epoll_pwait
            eventfd2 pipe2 execve exit exit_group
        """.split():
            rule(name)
        # Duplicate descriptors and manage ordinary descriptor/status flags only.
        for cmd in (0, 1, 2, 3, 4, 1030):  # F_DUPFD, {GET,SET}{FD,FL}, F_DUPFD_CLOEXEC
            rule("fcntl", condition=Compare(1, 4, cmd, 0))
        rule("clone3", deny | errno.ENOSYS)  # glibc falls back to inspectable clone flags.
        rule("clone", condition=Compare(0, 7, 0x10000, 0x10000))  # CLONE_THREAD
        rule("prlimit64", condition=Compare(2, 4, 0, 0))  # read limits only
        rule("tgkill", condition=Compare(0, 4, os.getpid(), 0))
        rule("prctl", condition=Compare(0, 4, 15, 0))  # PR_SET_NAME
        rule("prctl", condition=Compare(0, 4, 16, 0))  # PR_GET_NAME
        result = scm.seccomp_load(context)
        if result < 0:
            raise OSError(-result, "Cannot install verifier syscall filter")
    finally:
        scm.seccomp_release(context)


HOME_DIRECTORIES = (
    ".cache/godot", ".config/godot", ".local/share/godot/app_userdata/Beat my track verifier",
    ".local/share/godot/export_templates", ".local/share/godot/text_editor_themes",
    ".local/share/godot/script_templates", ".local/share/godot/feature_profiles",
)


def confine(mode, folder, cpu_seconds, *, filesystem_backend="auto"):
    if mode not in ("verify", "driver", "version") or not 1 <= cpu_seconds <= 600:
        raise ValueError("Invalid verifier launch")
    os.chdir(folder)
    libc = C.CDLL(None, use_errno=True)
    checked(libc.prctl(38, 1, 0, 0, 0))  # PR_SET_NO_NEW_PRIVS
    output = [folder / "output.json"] if mode != "version" else []
    if mode == "driver":
        output.append(folder / "trajectory.json")
    if mode != "version":
        output.append(folder / "native.log")
    for path in output:
        path.touch(exist_ok=False)
    env = {"HOME": str(folder), "LANG": "C.UTF-8", "MALLOC_ARENA_MAX": "2"}
    # Only trusted startup creates directories. The filter grants no create,
    # unlink, rename or link rights, even within this job's directory.
    for path in HOME_DIRECTORIES:
        (folder / path).mkdir(parents=True, exist_ok=True)
    for kind, limit in ((resource.RLIMIT_AS, 512 * MIB), (resource.RLIMIT_CPU, cpu_seconds),
                        (resource.RLIMIT_FSIZE, 8 * MIB), (resource.RLIMIT_CORE, 0),
                        (resource.RLIMIT_NPROC, 96), (resource.RLIMIT_NOFILE, 128)):
        resource.setrlimit(kind, (limit, limit))
    os.sched_setaffinity(0, sorted(os.sched_getaffinity(0))[:2])
    args = [str(GODOT), "--version"] if mode == "version" else [
        str(GODOT), "--headless", "--disable-crash-handler", "--log-file", str(folder / "native.log"),
        "--path", str(PROJECT), "--script", "res://backend/" + ("runner.gd" if mode == "verify" else "generate_test_driver.gd"),
        "--", "--input=" + str(folder / "input.json"), "--output=" + str(output[0])]
    if filesystem_backend not in ("auto", "namespaces"):
        raise ValueError("Invalid verifier filesystem backend")
    isolate = namespace_filesystem if filesystem_backend == "namespaces" else filesystem
    isolate(libc, [folder / "input.json"] if mode != "version" else [], output)
    syscalls()
    return args, env


if __name__ == "__main__":
    args, env = confine(sys.argv[1], Path(sys.argv[2]).resolve(strict=True), int(sys.argv[3]),
                        filesystem_backend=sys.argv[4] if len(sys.argv) == 5 else "auto")
    os.execve(GODOT, args, env)
