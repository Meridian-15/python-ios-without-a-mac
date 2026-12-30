"""Pure Python helpers shared by the Toga UI and unit tests."""

import platform
import sys


def runtime_summary(
    version_info=None,
    system_name=None,
    machine_name=None,
):
    """Return a short, readable description of the active Python runtime."""
    ver = version_info if version_info is not None else sys.version_info
    sys_name = system_name if system_name is not None else platform.system()
    arch = machine_name if machine_name is not None else platform.machine()
    py_ver = f"{ver[0]}.{ver[1]}.{ver[2]}"
    parts = [f"Python {py_ver}"]
    if sys_name:
        parts.append(sys_name)
    if arch:
        parts.append(arch)
    return " / ".join(parts)


def format_counter(count):
    """Format the interactive tap counter label."""
    if count == 0:
        return "Ready on iPhone simulator (0 taps)"
    noun = "tap" if count == 1 else "taps"
    return f"Button pressed {count} {noun}"
