#!/usr/bin/env python3
"""Verify pinned M0 checkouts and Meson inputs after resolving the wraps."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess


def sha256(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def git_head(path):
    return subprocess.check_output(
        ["git", "-C", str(path), "rev-parse", "HEAD"], text=True
    ).strip()


def git_files(path):
    return subprocess.check_output(
        ["git", "-C", str(path), "status", "--porcelain", "--untracked-files=no"],
        text=True,
    ).strip()


def verify(label, actual, expected):
    if actual != expected:
        raise SystemExit(f"{label}: expected {expected}, found {actual}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("pragtical", type=Path)
    parser.add_argument("assistant", type=Path)
    args = parser.parse_args()
    lock_file = Path(__file__).resolve().parents[2] / "docs/rt/sources.lock.json"
    lock = json.loads(lock_file.read_text())

    for name in ("pragtical", "assistant"):
        checkout = getattr(args, name)
        verify(name, git_head(checkout), lock[name]["commit"])
        verify(f"{name} tracked files", git_files(checkout), "")

    subprojects = args.pragtical / "subprojects"
    for name, wrap in lock["wraps"].items():
        verify(name, sha256(args.pragtical / wrap["wrap_path"]), wrap["wrap_sha256"])
        if wrap["type"] == "wrap-git":
            checkout = subprojects / wrap.get("directory", name)
            if name == "libiconv" and not checkout.exists():
                continue  # The pinned GNU port baseline only uses this wrap with MSVC.
            verify(name, git_head(checkout), wrap["resolved_commit"])
        else:
            for kind in ("source", "patch"):
                filename = wrap.get(f"{kind}_filename")
                if filename is not None:
                    archive = subprojects / "packagecache" / filename
                    verify(filename, sha256(archive), wrap[f"{kind}_hash"])
    for path, digest in lock["wrap_overlay_files_sha256"].items():
        verify(path, sha256(args.pragtical / path), digest)
    print("Verified Pragtical, Assistant, wrap commits, archive hashes, and local overlays.")


if __name__ == "__main__":
    main()
