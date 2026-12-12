"""Prepare an explicitly requested app-only CI checkout without the Live extension."""
from pathlib import Path
import plistlib

project = Path("StopwatchPlus.xcodeproj/project.pbxproj")
rows = project.read_text().splitlines()
index = next(i for i, r in enumerate(rows) if "name = StopwatchPlus; productName = StopwatchPlus;" in r)
for item in ("0000000000000000000007D9", "0000000000000000000007DF"):
    if rows[index].count(item) != 1:
        raise ValueError("Unexpected Live extension dependency")
    rows[index] = rows[index].replace(", " + item, "").replace(item, "")
project.write_text("\n".join(rows) + "\n")
info = Path("StopwatchPlus/Info.plist")
values = plistlib.loads(info.read_bytes())
values.pop("NSSupportsLiveActivities")
info.write_bytes(plistlib.dumps(values))
