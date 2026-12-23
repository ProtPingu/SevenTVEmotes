"""Adds the emote from a "Suggest an emote" issue to emotes.txt.

Usage: suggestion.py auto   add it only if it passes the automatic checks
       suggestion.py add    add it because a maintainer approved it

The issue text comes from the ISSUE_BODY variable, and the number of suggestions
that person made today from RECENT.
Exit codes: 0 added, 2 the suggestion needs changing, 3 a maintainer should look.

The issue text is written by strangers. Only a 7TV id and a strictly limited
name are ever taken from it.
"""
import json
import os
import re
import sys
import time
from pathlib import Path

import update_emotes as pack

LIST = Path(__file__).resolve().parent / "emotes.txt"

# What an emote needs to be added without a maintainer.
MIN_CHANNELS = 100
MIN_AGE_DAYS = 30
MAX_PER_DAY = 5
MAX_EMOTES = 3000
# Matched anywhere in the name and tags. Harmless words that happen to contain
# one of these just wait for a maintainer.
BLOCKED = re.compile("|".join("""porn hentai nude naked nsfw sex cum cock dick penis pussy vagina boob tits
    titty anal orgasm horny goon jerk fap wank rape rapist pedo loli nazi hitler heil swastika kkk
    holocaust genocide terror isis suicide killyourself kys lynch nigg nigr negro fagg faggot tranny
    retard kike chink gook wetback coon paki slut whore""".split()))
LEET = str.maketrans("013457$@!", "oieastsai")

NAME = re.compile(r"[A-Za-z0-9_:()'!?.-]{2,30}")


class Problem(Exception):
    """Something the person suggesting the emote can fix."""


class NeedsReview(Exception):
    """A valid suggestion that a maintainer should look at first."""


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
    query = """query($id:Id!){emotes{emote(id:$id){id defaultName tags deleted
      flags{nsfw private publicListed} channels(page:1,perPage:1){totalCount}}}}"""
    reply = json.loads(pack.fetch("https://7tv.io/v4/gql", {"query": query, "variables": {"id": emote_id}}))
    if reply.get("errors"):
        raise RuntimeError(reply["errors"][0].get("message"))
    return reply["data"]["emotes"]["emote"]


def parse(body, path=LIST):
    """Returns (name, emote) or raises Problem."""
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
    # "Name in WoW" is what the form called this box at first.
    name = field(body, "Emote name (optional)") or field(body, "Name in WoW") or emote["defaultName"]
    if not NAME.fullmatch(name):
        raise Problem("The name must be 2 to 30 characters with no spaces: letters, numbers "
                      "and `_ : ( ) ' ! ? . -`. This is what people type to show the emote, not your "
                      f"character's name. Edit the issue and use `{emote['defaultName']}`, or another name.")
    names, ids = listed(path)
    if link[1] in ids:
        raise Problem("That emote is already in the addon.")
    if name in names:
        raise Problem(f"The addon already has an emote called `{name}`. Edit the issue to give yours another name.")
    return name, emote


def age_in_days(emote_id):
    """7TV ids start with their creation time, in milliseconds."""
    created = 0
    for letter in emote_id[:10]:
        created = created * 32 + "0123456789ABCDEFGHJKMNPQRSTVWXYZ".index(letter)
    return (time.time() - created / 1000) / 86400


def automatic_checks(name, emote, recent, path=LIST):
    """Raises NeedsReview unless the emote is safe to add unseen."""
    for text in (name, emote["defaultName"], *emote["tags"]):
        lowered = text.lower()
        if any(BLOCKED.search(re.sub(r"[^a-z]", "", version))
               for version in (lowered, lowered.translate(LEET))):
            raise NeedsReview("its name or tags may not be suitable for everyone")
    if not emote["flags"]["publicListed"]:
        raise NeedsReview("7TV hasn't listed it publicly")
    if age_in_days(emote["id"]) < MIN_AGE_DAYS:
        raise NeedsReview(f"it was uploaded less than {MIN_AGE_DAYS} days ago")
    if emote["channels"]["totalCount"] < MIN_CHANNELS:
        raise NeedsReview(f"fewer than {MIN_CHANNELS} channels use it on 7TV")
    if recent > MAX_PER_DAY:
        raise NeedsReview(f"you've made more than {MAX_PER_DAY} suggestions in a day")
    if len(listed(path)[1]) >= MAX_EMOTES:
        raise NeedsReview("the addon is nearly full")


def add(name, emote_id, path=LIST):
    text = path.read_text(encoding="utf-8")
    if not text.endswith("\n"):
        text += "\n"
    path.write_text(f"{text}https://7tv.app/emotes/{emote_id} {name}\n", encoding="utf-8", newline="\n")


def main(mode):
    if mode not in ("auto", "add"):
        raise SystemExit(__doc__)
    try:
        name, emote = parse(os.environ.get("ISSUE_BODY", ""))
        picture = f"![emote](https://cdn.7tv.app/emote/{emote['id']}/4x.webp)\n\n"
        if mode == "auto":
            automatic_checks(name, emote, int(os.environ["RECENT"]))
    except Problem as problem:
        print(f"⚠️ {problem}")
        return 2
    except NeedsReview as reason:
        print(f"{picture}👀 A maintainer needs to look at this one because {reason}.\n\n"
              "Maintainers: add the **approved** label to accept it, or close this to decline.")
        return 3
    add(name, emote["id"])
    typed = f":{name}:" if pack.needs_colons(name) else name
    print(f"{picture}✅ Added! It will be in the next release, usually within 15 minutes. "
          f"In game, type `{typed}`.")
    return 0


if __name__ == "__main__":
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    sys.exit(main(sys.argv[1]))
