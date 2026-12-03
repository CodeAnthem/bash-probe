#!/usr/bin/env python3
"""Check BashProbe documentation against structured source contracts.

Static checks compare the Call tables, links, and runnable fences with the
source. They do not judge whether the prose is right. That review is described
in docs/checks.md.
"""

import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IDENT = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


def defined_in(path):
    names = set()
    if not path.is_file():
        return names
    for line in path.read_text().splitlines():
        if line.lstrip().startswith("#"):
            continue
        match = re.match(r"\s*([A-Za-z][A-Za-z0-9_]*)\(\)", line)
        if match and not match.group(1).startswith("_"):
            names.add(match.group(1))
    return names


def markdown_tables(text):
    lines = text.splitlines()
    index = 0
    while index < len(lines):
        if not lines[index].startswith("|"):
            index += 1
            continue
        block = []
        while index < len(lines) and lines[index].startswith("|"):
            block.append(lines[index])
            index += 1
        if len(block) < 2:
            continue
        def cells(row):
            return [cell.strip().strip("`") for cell in row.strip().strip("|").split("|")]
        header = cells(block[0])
        rows = []
        for row in block[2:]:
            parsed = cells(row)
            if parsed and not set("".join(parsed)) <= set("-: "):
                rows.append(parsed)
        yield header, rows


def call_names(text):
    names = set()
    for header, rows in markdown_tables(text):
        if not header or header[0] != "Call":
            continue
        for row in rows:
            for token in re.findall(r"[A-Za-z_][A-Za-z0-9_]*", row[0]):
                if IDENT.match(token) and not token.startswith("_"):
                    names.add(token)
    return names


def relative_links(path):
    missing = []
    for target in re.findall(r"\[[^\]]*\]\(([^)]+)\)", path.read_text()):
        if target.startswith(("http://", "https://", "mailto:")):
            continue
        clean = target.split("#", 1)[0]
        if clean and not (path.parent / clean).resolve().exists():
            missing.append(f"{path}: missing link {target}")
    return missing


def runnable_fences(root):
    failures = []
    pages = [root / "README.md"]
    pages.extend((root / "docs").glob("*.md") if (root / "docs").is_dir() else [])
    for page in pages:
        if not page.is_file() or page.name in ("checks.md", "next.md"):
            continue
        for fence in re.findall(r"```bash\n(.*?)```", page.read_text(), re.S):
            if not re.search(r"(?m)^suite_[A-Za-z0-9_]+\(\)", fence):
                continue
            with tempfile.TemporaryDirectory() as temp:
                script = Path(temp) / "case_TEST.sh"
                script.write_text(fence if fence.endswith("\n") else fence + "\n")
                env = os.environ.copy()
                env["TMPDIR"] = temp
                env["HOME"] = temp
                result = subprocess.run(
                    ["bash", str(root / "src" / "main.sh"), str(script)],
                    cwd=temp,
                    env=env,
                    stdin=subprocess.DEVNULL,
                    capture_output=True,
                    text=True,
                    timeout=30,
                )
                if result.returncode != 0:
                    failures.append(
                        f"{page.name}: fenced test exited {result.returncode}\n{result.stderr}"
                    )
    return failures


def check(root):
    failures = []
    src = root / "src"
    logger = defined_in(src / "report" / "logger.sh")
    other = set()
    if src.is_dir():
        for path in src.rglob("*.sh"):
            if path.resolve() == (src / "report" / "logger.sh").resolve():
                continue
            other |= defined_in(path)
    reference = root / "docs" / "reference.md"
    contributing = root / "CONTRIBUTING.md"
    reference_names = call_names(reference.read_text()) if reference.is_file() else set()
    log_names = call_names(contributing.read_text()) if contributing.is_file() else set()
    for name in sorted(other - reference_names):
        failures.append(f"undocumented {name}")
    for name in sorted(reference_names - other):
        failures.append(f"obsolete {name}")
    for name in sorted(logger - log_names):
        failures.append(f"undocumented runner log {name}")
    for name in sorted(log_names - logger):
        failures.append(f"obsolete runner log {name}")
    for path in [root / "README.md", reference, contributing]:
        if path.is_file():
            failures.extend(relative_links(path))
    failures.extend(runnable_fences(root))
    return failures


def main():
    failures = check(ROOT)
    if failures:
        print("\n".join(failures), file=sys.stderr)
        return 1
    print("OK", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())
