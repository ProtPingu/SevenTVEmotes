"""Makes a CurseForge version of a release zip and uploads it.

Usage: curseforge.py <zip> <version>   clean and upload
       curseforge.py clean <zip>       only make the clean zip

The clean version leaves out the emotes in curseforge_exclude.txt, and any whose
name contains a word that the suggestion bot blocks.

Needs "## X-Curse-Project-ID" in the addon's .toc and the CF_API_KEY variable.
Without them it does nothing, so releases work before CurseForge is set up.
"""
import json
import os
import re
import subprocess
import sys
import urllib.request
import zipfile
from pathlib import Path

from suggestion import BLOCKED, LEET

SITE = os.environ.get("CF_SITE", "https://wow.curseforge.com")
TOC = Path(__file__).resolve().parent.parent / "SevenTVEmotes" / "SevenTVEmotes.toc"
EXCLUDE = Path(__file__).resolve().parent / "curseforge_exclude.txt"
# Contain a blocked word by accident ("isis").
HARMLESS = {"ThisIsFine"}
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


def unsuitable(name):
    lowered = name.lower()
    return name not in HARMLESS and any(
        BLOCKED.search(re.sub(r"[^a-z]", "", version)) for version in (lowered, lowered.translate(LEET)))


def clean(archive):
    """Writes <zip>-CurseForge.zip and returns its path."""
    archive = Path(archive)
    target = archive.with_name(archive.stem + "-CurseForge.zip")
    excluded = set(re.findall(r"^([0-9A-Z]{26})\b", EXCLUDE.read_text(encoding="utf-8"), re.M))
    data_name = "SevenTVEmotes/EmoteData.lua"
    with zipfile.ZipFile(archive) as source, zipfile.ZipFile(target, "w", zipfile.ZIP_DEFLATED) as output:
        kept, removed, lines = set(), [], []
        for line in source.read(data_name).decode("utf-8").splitlines():
            if line.startswith("{"):
                name, emote_id = json.loads("[" + line[1:-2] + "]")[:2]
                if emote_id in excluded or unsuitable(name):
                    removed.append(name)
                    continue
                kept.add(emote_id)
            lines.append(line)
        for item in source.infolist():
            if item.is_dir():
                continue
            image = re.fullmatch(r"SevenTVEmotes/Emotes/(\w+)\.tga", item.filename)
            if item.filename == data_name:
                output.writestr(item.filename, "\n".join(lines) + "\n")
            elif not image or image[1] in kept:
                output.writestr(item.filename, source.read(item), zipfile.ZIP_DEFLATED)
    print(f"CurseForge version: {len(kept)} emotes, {len(removed)} left out.")
    return target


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
    archive = clean(archive)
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
    if sys.argv[1] == "clean":
        clean(sys.argv[2])
    else:
        main(*sys.argv[1:])
