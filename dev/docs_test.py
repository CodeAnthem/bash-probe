#!/usr/bin/env python3
"""Negative checks for dev/docs.py. A case that should fail must fail."""

import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import docs


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def tree(root, api="widget", link="docs/reference.md", fence=""):
    write(
        root / "src" / "main.sh",
        "#!/usr/bin/env bash\n"
        "set -euo pipefail\n"
        "widget() { :; }\n"
        "if (($# == 0)); then exit 0; fi\n"
        "source \"$1\"\n"
        "while IFS= read -r name; do\n"
        "    case \"$name\" in suite_*) \"$name\" ;; esac\n"
        "done < <(declare -F | awk '{print $3}')\n",
    )
    write(root / "src" / "report" / "logger.sh", "widget_log() { :; }\n")
    write(
        root / "docs" / "reference.md",
        "| Call | Arguments | Effect |\n|------|-----------|--------|\n"
        f"| `{api}` | | run |\n",
    )
    write(
        root / "CONTRIBUTING.md",
        "| Call |\n|------|\n| `widget_log` |\n",
    )
    write(root / "README.md", f"[reference]({link})\n{fence}")


def expect(label, failures, needle):
    if not any(needle in item for item in failures):
        raise SystemExit(f"{label} did not fail with {needle!r}\n" + "\n".join(failures))


def main():
    with tempfile.TemporaryDirectory() as temp:
        root = Path(temp)
        good = root / "good"
        tree(good)
        failures = docs.check(good)
        if failures:
            raise SystemExit("valid tree failed\n" + "\n".join(failures))

        missing = root / "missing"
        tree(missing, api="other")
        expect("missing API", docs.check(missing), "undocumented widget")
        expect("obsolete API", docs.check(missing), "obsolete other")

        broken = root / "broken"
        tree(broken, link="docs/missing.md")
        expect("broken link", docs.check(broken), "missing link")

        failing = root / "failing"
        tree(failing, fence="\n```bash\nsuite_bad() { exit 1; }\n```\n")
        expect("failing example", docs.check(failing), "exited")
    print("OK", file=sys.stderr)


if __name__ == "__main__":
    main()
