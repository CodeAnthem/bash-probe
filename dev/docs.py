#!/usr/bin/env python3
"""Check BashProbe's public docs against the source."""

import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PUBLIC = (
    "bts",
    "bts_pass",
    "bts_fail",
    "bts_section",
    "assert_eq",
    "assert_ne",
    "assert_rc",
    "assert_contains",
    "assert_not_contains",
    "assert_capture",
    "bts_fixture",
)
INTERNAL = (
    "bts_log",
    "bts_debug",
    "bts_info",
    "bts_warn",
    "bts_error",
    "bts_fatal",
    "bts_status",
)
FAILS = []


def fail(message):
    FAILS.append(message)


def defined_names():
    names = set()
    for path in (ROOT / "src").rglob("*.sh"):
        for line in path.read_text().splitlines():
            match = re.match(r"^([A-Za-z][A-Za-z0-9_]*)\(\)", line.strip())
            if match and not match.group(1).startswith("_"):
                names.add(match.group(1))
    return names


def check_links():
    for path in [ROOT / "README.md", ROOT / "docs" / "reference.md"]:
        for target in re.findall(r"\[[^\]]*\]\(([^)]+)\)", path.read_text()):
            if target.startswith(("http://", "https://", "mailto:")):
                continue
            clean = target.split("#", 1)[0]
            if clean and not (path.parent / clean).resolve().exists():
                fail(f"{path.relative_to(ROOT)}: missing link {target}")


def check_api():
    reference = (ROOT / "docs" / "reference.md").read_text()
    readme = (ROOT / "README.md").read_text()
    contributing = (ROOT / "CONTRIBUTING.md").read_text()
    for name in PUBLIC:
        if name not in reference:
            fail(f"reference is missing {name}")
    for name in defined_names():
        if name in PUBLIC or name in INTERNAL:
            continue
        fail(f"{name} is neither a documented test command nor runner logging")
    for name in INTERNAL:
        if name not in contributing:
            fail(f"CONTRIBUTING.md does not account for {name}")
    if "not a test command" not in contributing:
        fail("CONTRIBUTING.md does not say the runner log is not a test command")
    if "mktemp" in readme:
        fail("README.md still lists mktemp")
    for word in ("Nix", "NDS", "essentials_loadEssentials"):
        if word in readme or word in reference:
            fail(f"user documentation contains {word}")
    if "suite_lookup" not in readme:
        fail("README.md quick start is missing")
        return
    match = re.search(r"```bash\n(feature_get\(\).*?)```", readme, re.S)
    if not match:
        fail("README.md test example is missing")
        return
    with tempfile.TemporaryDirectory() as temp:
        script = Path(temp) / "lookup_TEST.sh"
        script.write_text(match.group(1))
        result = subprocess.run(
            ["bash", str(ROOT / "src" / "main.sh"), str(script)],
            capture_output=True,
            text=True,
            timeout=30,
        )
        if result.returncode != 0 or "OK" not in result.stderr:
            fail(f"quick start failed\n{result.stderr}\n{result.stdout}")


def main():
    check_links()
    check_api()
    if FAILS:
        print("\n".join(FAILS), file=sys.stderr)
        return 1
    print("OK", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
