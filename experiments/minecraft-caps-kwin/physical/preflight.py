"""Read-only selection policy. No service, session or executable changes."""
from pathlib import Path
from hashlib import sha256
import subprocess
import sys

STOCK = {
    "/usr/bin/kwin_wayland_wrapper": "957655f88fa0dc8b9cc4e0299a93be2f0b224f975374767dc00201c71d2dc05e",
    "/usr/bin/kwin_wayland": "de471a76e1056dfd84d223ce5069eca4269d6483be8b1a06dfc39e36368d85f9",
    "/usr/lib/libkwin.so.6.8.3": "f44dd7433f64b196b8b12c7e595caa1942362c9d7e98a522a2db5e8ca951f89f",
}
# No build enrolled for physical login. Never populate from a test driver.
APPROVED_PHYSICAL_DIGEST = None

def select(version, stock, requested, digest, approved, physical_ok, crash):
    if (version != "kwin 6.8.3-2.1" or stock != STOCK or not requested or
            not approved or approved != digest or not physical_ok or crash):
        return "stock"
    return "candidate"

def inspect():
    try:
        version = subprocess.check_output(["/usr/bin/pacman", "-Q", "kwin"], text=True).strip()
        hashes = {p: sha256(Path(p).read_bytes()).hexdigest() for p in STOCK}
        print("Stock pins match:", hashes == STOCK and version == "kwin 6.8.3-2.1")
        print("Selection:",select(version, hashes, False, None, APPROVED_PHYSICAL_DIGEST, False, False))
    except (OSError, subprocess.CalledProcessError):
        print("Selection: stock (unverified platform)")

if __name__ == "__main__":
    if sys.argv[1:] == ["--test"]:
        good = ["kwin 6.8.3-2.1", STOCK, True, "demo", "demo", True, False]
        assert select(*good) == "candidate"
        for i,v in enumerate(["kwin 6.8.4", {}, False, "wrong", None, False, True]):
            trial = good.copy()
            trial[i] = v
            assert select(*trial) == "stock"
        print("7 refusal paths and 1 hypothetical selection passed")
    else:
        inspect()
