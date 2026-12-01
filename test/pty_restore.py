#!/usr/bin/env python3
"""Run one fixture on a controlling terminal and require stty to match afterwards."""

import fcntl
import os
import sys
import termios

WRAPPER = r"""
set -u
before="$(stty -g </dev/tty)"
"$1" "$2" >/dev/null
rc=$?
after="$(stty -g </dev/tty)"
if [[ "$before" != "$after" ]]; then
    printf 'MISMATCH\n' >/dev/tty
    exit 1
fi
exit "$rc"
"""


def main() -> int:
    if len(sys.argv) != 3:
        print("usage: pty_restore.py MAIN.sh FIXTURE", file=sys.stderr)
        return 2
    main_sh, fixture = sys.argv[1], sys.argv[2]
    bash = os.environ.get("BASH") or "bash"
    master, slave = os.openpty()
    pid = os.fork()
    if pid == 0:
        os.close(master)
        os.setsid()
        os.dup2(slave, 0)
        os.dup2(slave, 1)
        os.dup2(slave, 2)
        if slave > 2:
            os.close(slave)
        fcntl.ioctl(0, termios.TIOCSCTTY, 0)
        os.execvp(bash, [bash, "-c", WRAPPER, "pty", main_sh, fixture])
        os._exit(127)

    os.close(slave)
    chunks = []
    while True:
        try:
            block = os.read(master, 4096)
        except OSError:
            break
        if not block:
            break
        chunks.append(block)
    _, status = os.waitpid(pid, 0)
    os.close(master)
    text = b"".join(chunks).decode("utf-8", "replace")
    if os.WIFEXITED(status) and os.WEXITSTATUS(status) == 0 and "MISMATCH" not in text:
        return 0
    sys.stderr.write(text)
    if os.WIFEXITED(status):
        return os.WEXITSTATUS(status) or 1
    return 1


if __name__ == "__main__":
    raise SystemExit(main())
