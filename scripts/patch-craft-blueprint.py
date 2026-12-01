#!/usr/bin/env python3
"""Rebrands Nextcloud's KDE Craft recipe (craft-blueprints-nextcloud/nextcloud-client/), which builds the Windows
installer: its name, icon, shortcuts, uninstall entry, and the blacklist that decides which .exe files it ships.
Idempotent; fails when the recipe changed shape.
Usage: patch-craft-blueprint.py <path to nextcloud-client.py> <installer .ico>"""
import pathlib
import re
import sys

path = pathlib.Path(sys.argv[1])
icon = pathlib.Path(sys.argv[2]).resolve()
if not icon.is_file():
    sys.exit(f"installer icon not found: {icon}")
src = path.read_text(encoding="utf-8")

# Upstream bug (stable-35.0): createPackage() uses os without importing it
if not re.search(r"^import os$", src, re.M):
    src = "import os\n" + src

REPLACEMENTS = [
    ('self.description = "Nextcloud Desktop Client"', 'self.description = "Orneos"'),
    ('self.displayName = "Nextcloud"', 'self.displayName = "Orneos"'),
    ('self.webpage = "https://nextcloud.com"', 'self.webpage = "https://orneos.eu"'),
    ('self.defines["appname"] = "nextcloud"', 'self.defines["appname"] = "orneos"'),
    ('self.defines["company"] = "Nextcloud GmbH"', 'self.defines["company"] = "Orneos"'),
    ('self.applicationExecutable = "nextcloud"', 'self.applicationExecutable = "orneos"'),  # APPLICATION_EXECUTABLE
]
for old, new in REPLACEMENTS:
    if new in src:
        continue
    if old not in src:
        sys.exit(f"upstream recipe changed: {old!r} not found in {path}")
    src = src.replace(old, new)

# Craft NSIS only creates a Start Menu shortcut when defines["executable"] is set.
# Upstream sets applicationExecutable, which Craft ignores — so the stock installer ships
# files but no .lnk (and no post-install launch). Point at our renamed binary.
EXE_LINE = 'self.defines["executable"] = "bin/orneos.exe"'
if EXE_LINE not in src:
    anchor = 'self.applicationExecutable = "orneos"'
    if anchor not in src:
        sys.exit(f"upstream recipe changed: cannot attach {EXE_LINE}")
    src = src.replace(anchor, anchor + "\n        " + EXE_LINE)

# Launching Orneos after install, injected via nsis_include (top level of Craft's .nsi, before the MUI pages):
# - the finish-page "Launch Orneos" checkbox (Craft's stock .nsi never sets MUI_FINISHPAGE_RUN);
# - after an update: the client's updater runs the installer with `/S /launch` and quits (ocupdater.cpp), but
#   Craft's .nsi ignores /launch (upstream relies on its MSI for that), so the app stayed closed and nothing
#   synced until the next login. .onInstSuccess starts it again, only when /launch is given (a silent
#   deployment by an admin, plain /S, stays silent).
# Both go through explorer.exe: the installer runs elevated, and the client must run as the user.
NSIS_INCLUDE = "\n".join([
    '!include "FileFunc.nsh"',
    '!include "LogicLib.nsh"',
    '!define MUI_FINISHPAGE_RUN ""',
    '!define MUI_FINISHPAGE_RUN_FUNCTION OrneosLaunch',
    'Function OrneosLaunch',
    '    Exec \'"$WINDIR\\explorer.exe" "$INSTDIR\\bin\\orneos.exe"\'',
    'FunctionEnd',
    'Function .onInstSuccess',
    '    ${GetParameters} $R0',
    '    ClearErrors',
    '    ${GetOptions} $R0 "/launch" $R1',
    '    ${IfNot} ${Errors}',
    '        Call OrneosLaunch',
    '    ${EndIf}',
    'FunctionEnd',
])
RUN_LINE = f'self.defines["nsis_include"] = {NSIS_INCLUDE!r}'
if RUN_LINE not in src:
    if EXE_LINE not in src:
        sys.exit("upstream recipe changed: cannot attach nsis_include")
    src = re.sub(r'\n[ \t]*self\.defines\["nsis_include"\] = .*', "", src)  # an earlier version of this patch
    src = src.replace(EXE_LINE, EXE_LINE + "\n        " + RUN_LINE)

# Installer icon (Craft's own by default)
ICON_ANCHOR = 'self.applicationExecutable = "orneos"'
icon_line = f'self.defines["icon"] = r"{icon}"'
if icon_line not in src:
    src = re.sub(r'\n\s*self\.defines\["icon"\] = r".*"', "", src)
    src = src.replace(ICON_ANCHOR, ICON_ANCHOR + "\n        " + icon_line)

path.write_text(src, encoding="utf-8")

# The blacklist strips every .exe but the client's: keep orneos.exe and orneoscmd.exe
blacklist = path.parent / "blacklist.txt"
bl = blacklist.read_text(encoding="utf-8")
OLD, NEW = "bin/(?!(nextcloud|nextcloudcmd|QtWebEngineProcess))", "bin/(?!(orneos|orneoscmd|QtWebEngineProcess))"
if NEW not in bl:
    if OLD not in bl:
        sys.exit(f"upstream recipe changed: executable rule not found in {blacklist}")
    blacklist.write_text(bl.replace(OLD, NEW), encoding="utf-8")
print(f"craft recipe rebranded: {path}")
