"""Uploads a release zip to CurseForge.

Usage: curseforge.py <zip> <version>

Needs "## X-Curse-Project-ID" in the addon's .toc and the CF_API_KEY variable.
Without them it does nothing, so releases work before CurseForge is set up.
"""
import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

SITE = os.environ.get("CF_SITE", "https://wow.curseforge.com")
TOC = Path(__file__).resolve().parent.parent / "SevenTVEmotes" / "SevenTVEmotes.toc"
# CurseForge's ids for each WoW version family, by first interface digits.
FAMILIES = [("16", 5, 88568), ("11", 5, 67408), ("20", 5, 73246), ("50", 5, 79434)]
RETAIL = 517
CHANGELOG = ("See what's new at https://github.com/ProtPingu/SevenTVEmotes/releases\n\n"
             "Suggest an emote: https://github.com/ProtPingu/SevenTVEmotes/issues/new?template=emote.yml")


def game_version(interface):
    """16001 -> (WoW: Forever's id, (1, 60, 1))"""
    number = int(interface)
    version = (number // 10000, number // 100 % 100, number % 100)
    for start, length, family in FAMILIES:
        if interface.startswith(start) and len(interface) == length:
            return family, version
    return RETAIL, version


def match_versions(interfaces, known):
    """CurseForge ids for the interfaces; unreleased ones use the version before."""
    found = {}
    for interface in interfaces:
        family, wanted = game_version(interface)
        options = [(tuple(map(int, v["name"].split("."))), v["id"], v["name"]) for v in known
                   if v["gameVersionTypeID"] == family and re.fullmatch(r"\d+(\.\d+)+", v["name"])]
        options = [option for option in options if option[0] <= wanted]
        if options:
            _, version_id, name = max(options)
            found[version_id] = name
        else:
            print(f"CurseForge doesn't know WoW interface {interface} yet; leaving it out.")
    return found


def main(archive, version):
    key = os.environ.get("CF_API_KEY", "").strip()
    toc = TOC.read_text(encoding="utf-8")
    project = re.search(r"^## X-Curse-Project-ID:\s*(\d+)", toc, re.M)
    if not key or not project:
        print("CurseForge isn't set up yet, so nothing was uploaded there.")
        return
    request = urllib.request.Request(f"{SITE}/api/game/wow/versions", headers={
        "X-Api-Token": key, "User-Agent": "addon-release/1.0"})
    with urllib.request.urlopen(request, timeout=60) as response:
        known = json.load(response)
    interfaces = re.search(r"^## Interface:\s*(.+)", toc, re.M)[1].replace(" ", "").split(",")
    versions = match_versions(interfaces, known)
    if not versions:
        sys.exit("No matching WoW versions on CurseForge.")
    print("WoW versions:", ", ".join(versions.values()))
    metadata = Path(archive).with_suffix(".json")
    metadata.write_text(json.dumps({
        "displayName": version, "gameVersions": list(versions), "releaseType": "release",
        "changelog": CHANGELOG, "changelogType": "text"}), encoding="utf-8")
    # curl streams the large file. The key goes in through stdin, so it never
    # shows up in the process list. No retries: one could publish the file twice.
    result = subprocess.run(
        ["curl", "--silent", "--show-error", "--max-time", "1500", "--write-out", "\n%{http_code}",
         "--config", "-", "--form", f"metadata=<{metadata}", "--form", f"file=@{archive}",
         f"{SITE}/api/projects/{project[1]}/upload-file"],
        input=f'header = "X-Api-Token: {key}"\n', capture_output=True, text=True)
    reply, _, status = result.stdout.rpartition("\n")
    if result.returncode or status != "200":
        sys.exit(f"CurseForge refused the upload ({status}): {reply[:500]} {result.stderr[:300]}")
    print("Uploaded to CurseForge:", reply)


if __name__ == "__main__":
    main(*sys.argv[1:])
