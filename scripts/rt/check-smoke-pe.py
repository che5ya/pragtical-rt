"""Check the architecture, subsystem, and DLL policy of the M1 smoke binaries."""

import pathlib
import re
import sys

root = pathlib.Path(sys.argv[1])
allowed_dlls = {"kernel32.dll", "msvcrt.dll", "user32.dll", "ws2_32.dll"}

for name, subsystem in (("console", "WINDOWS_CUI"), ("gui", "WINDOWS_GUI")):
    report = (root / f"{name}.pe.txt").read_text(encoding="utf-8")
    expected = (
        r"Machine: IMAGE_FILE_MACHINE_ARMNT \(0x1C4\)",
        r"Magic: 0x10B",
        r"MajorOperatingSystemVersion: 6\s+MinorOperatingSystemVersion: 3",
        r"MajorSubsystemVersion: 6\s+MinorSubsystemVersion: 3",
        rf"Subsystem: IMAGE_SUBSYSTEM_{subsystem}\b",
    )
    for field in expected:
        if re.search(field, report) is None:
            raise SystemExit(f"{name}: expected PE field {field}")
    imported = {
        dll.lower() for dll in re.findall(r"^\s*Name: (\S+\.dll)\s*$", report, re.I | re.M)
    }
    required = {"kernel32.dll", "msvcrt.dll", "ws2_32.dll"}
    if name == "gui":
        required.add("user32.dll")
    if not required <= imported or imported - allowed_dlls:
        raise SystemExit(f"{name}: unexpected DLL set: {sorted(imported)}")
    print(f"{name}: PE32 ARMNT, {subsystem}, NT 6.3, {', '.join(sorted(imported))}")
