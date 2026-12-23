#!/bin/sh
# Rebuilds the two signed shortcuts that turn Do Not Disturb on and off.
# Needs a Mac signed in to iCloud: Apple signs the files.
set -eu
cd "$(dirname "$0")/.."
out="Packages/ToggleryKit/Sources/Switches/Resources/Shortcuts"
work=$(mktemp -d)
trap 'rm -r "$work"' EXIT
python3 - "$work" <<'PY'
import os, plistlib, sys

for name, on in (("Togglery DND On", True), ("Togglery DND Off", False)):
    parameters = {
        "Enabled": 1 if on else 0,
        "FocusModes": {"Identifier": "com.apple.donotdisturb.mode.default", "DisplayString": "Do Not Disturb"},
    }
    if on:
        parameters["AssertionType"] = "Turned Off"  # until turned off
    workflow = {
        "WFWorkflowMinimumClientVersion": 900,
        "WFWorkflowMinimumClientVersionString": "900",
        "WFWorkflowClientVersion": "2302.0.4",
        "WFWorkflowIcon": {"WFWorkflowIconStartColor": 1440408063, "WFWorkflowIconGlyphNumber": 59511},
        "WFWorkflowImportQuestions": [],
        "WFWorkflowTypes": [],
        "WFWorkflowInputContentItemClasses": [],
        "WFWorkflowHasOutputFallback": False,
        "WFWorkflowActions": [
            {"WFWorkflowActionIdentifier": "is.workflow.actions.dnd.set", "WFWorkflowActionParameters": parameters}
        ],
    }
    with open(os.path.join(sys.argv[1], name + ".shortcut"), "wb") as file:
        plistlib.dump(workflow, file, fmt=plistlib.FMT_BINARY)
PY
mkdir -p "$out"
for name in "Togglery DND On" "Togglery DND Off"; do
    shortcuts sign --mode anyone --input "$work/$name.shortcut" --output "$out/$name.shortcut"
    chmod 644 "$out/$name.shortcut"
done
