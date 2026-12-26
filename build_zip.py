#!/usr/bin/env python3
# SPDX-License-Identifier: LicenseRef-MITNC-1.0
# Rights-Reserved: TDM reserved under EU 2019/790 Art. 4(3), subject to LICENSE
"""Package ShennongAeroPulse into a KernelSU-flashable zip with pure LF and POSIX 0755/0644 modes."""

import json
import os
import zipfile

ROOT = os.path.dirname(os.path.abspath(__file__))
OUT_ZIP = os.path.join(os.path.dirname(ROOT), "ShennongAeroPulse_v1.1.zip")

INCLUDE_FILES = [
    "LICENSE",
    "module.prop",
    "customize.sh",
    "service.sh",
    "action.sh",
    "uninstall.sh",
    "SCENE_AND_LSPOSED_GUIDE.md",
    "files/powercfg.json",
    "files/powercfg.sh",
    "files/aeropulse_guard.sh",
]


def main() -> None:
    with open(os.path.join(ROOT, "files", "powercfg.json"), "r", encoding="utf-8") as f:
        cfg = json.load(f)
    assert cfg.get("entry") == "/data/powercfg.sh", "Invalid powercfg.json entry"

    with zipfile.ZipFile(OUT_ZIP, "w", compression=zipfile.ZIP_DEFLATED) as zf:
        for rel in INCLUDE_FILES:
            full = os.path.join(ROOT, *rel.split("/"))
            with open(full, "rb") as f:
                data = f.read().replace(b"\r\n", b"\n")
            assert b"\r" not in data, f"CR found in {rel}"
            zi = zipfile.ZipInfo(rel)
            zi.compress_type = zipfile.ZIP_DEFLATED
            zi.create_system = 3  # Unix
            mode = 0o755 if rel.endswith(".sh") else 0o644
            zi.external_attr = (0o100000 | mode) << 16
            zf.writestr(zi, data)
            print(f"PACKED {oct(mode)} {len(data):5d}B  {rel}")

    print(f"Built: {OUT_ZIP} ({os.path.getsize(OUT_ZIP)} bytes)")


if __name__ == "__main__":
    main()
