"""Checks a "Suggest an emote" issue and, once approved, adds it to emotes.txt.

Usage: suggestion.py check|add   (the issue text comes from the ISSUE_BODY variable)

The issue text is written by strangers. Only a 7TV id and a strictly limited
name are ever taken from it.
"""
import json
import os
import re
import sys
from pathlib import Path

import update_emotes as pack

LIST = Path(__file__).resolve().parent / "emotes.txt"
NAME = re.compile(r"[A-Za-z0-9_:()'!?.-]{2,30}")


class Problem(Exception):
    """Something the person suggesting the emote can fix."""


def field(body, heading):
    match = re.search(rf"^### {re.escape(heading)}\s*\n+(.*?)(?=\n### |\Z)", body, re.S | re.M)
    value = match[1].strip() if match else ""
    return "" if value == "_No response_" else value


def listed(path):
    """Names and ids already in emotes.txt."""
    names, ids = set(), set()
    for raw in path.read_text(encoding="utf-8-sig").splitlines():
        if match := re.search(rf"emotes/({pack.ID})(?:\s+(\S+))?", pack.strip_comment(raw)):
            ids.add(match[1])
            names.add(match[2])
    return names, ids


def lookup(emote_id):
    query = "query($id:Id!){emotes{emote(id:$id){id defaultName deleted flags{nsfw private}}}}"
    reply = json.loads(pack.fetch("https://7tv.io/v4/gql", {"query": query, "variables": {"id": emote_id}}))
    if reply.get("errors"):
        raise RuntimeError(reply["errors"][0].get("message"))
    return reply["data"]["emotes"]["emote"]


def parse(body, path=LIST):
    """Returns (name, id) or raises Problem."""
    body = body.replace("\r\n", "\n")
    link = re.fullmatch(rf"(?:https?://)?(?:old\.)?7tv\.app/emotes/({pack.ID})/?(?:\?\S*)?",
                        field(body, "7TV emote link"))
    if not link:
        raise Problem("That isn't a link to one 7TV emote. It should look like "
                      "`https://7tv.app/emotes/01F6NACCD80006SZ7ZW5FMWKWK`.")
    emote = lookup(link[1])
    if not emote or emote["deleted"]:
        raise Problem("7TV doesn't have an emote at that link.")
    if emote["flags"]["private"]:
        raise Problem("That emote is private on 7TV.")
    if emote["flags"]["nsfw"]:
        raise Problem("7TV marks that emote as 18+, so it can't be added.")
    name = field(body, "Name in WoW") or emote["defaultName"]
    if not NAME.fullmatch(name):
        raise Problem("The name must be 2 to 30 characters with no spaces: letters, numbers "
                      "and `_ : ( ) ' ! ? . -`. Edit the issue to give it another name.")
    names, ids = listed(path)
    if link[1] in ids:
        raise Problem("That emote is already in the addon.")
    if name in names:
        raise Problem(f"The addon already has an emote called `{name}`. Edit the issue to give yours another name.")
    return name, link[1]


def add(name, emote_id, path=LIST):
    text = path.read_text(encoding="utf-8")
    if not text.endswith("\n"):
        text += "\n"
    path.write_text(f"{text}https://7tv.app/emotes/{emote_id} {name}\n", encoding="utf-8", newline="\n")


def main(mode):
    try:
        name, emote_id = parse(os.environ.get("ISSUE_BODY", ""))
    except Problem as problem:
        print(f"⚠️ {problem}")
        return 2
    if mode == "add":
        add(name, emote_id)
        print(f"✅ Added `{name}`. It will be in the next release, usually within 15 minutes.")
        return 0
    typed = f":{name}:" if pack.needs_colons(name) else name
    print(f"![emote](https://cdn.7tv.app/emote/{emote_id}/4x.webp)\n\n"
          f"Ready for review. In game you'd type `{typed}`.\n\n"
          "A maintainer can add the **approved** label to put it in the addon, or close this to decline.")
    return 0


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main(sys.argv[1]))
