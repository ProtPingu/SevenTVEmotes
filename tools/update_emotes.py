"""Download 7TV emotes and convert them to WoW textures for the SevenTVEmotes addon.

Edit emotes.txt to choose emotes, then run "Update Emotes.bat".
Needs Python 3.9+ and Pillow.
"""
import io
import json
import math
import os
import re
import sys
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

from PIL import Image

HERE = Path(__file__).resolve().parent
ADDON = HERE.parent / "SevenTVEmotes"
OUT = ADDON / "Emotes"
MAX_FRAMES = 64
CELL_H = 64      # sprite height in pixels, including a 1px transparent border
MAX_ASPECT = 4
ID = r"[0-9A-HJKMNP-TV-Z]{26}"

# Ordinary chat words: emotes with these names need colons, e.g. :ok:
COMMON = set("""ok okok hi hii hiii hey heyy nt gg yo yoo yooo yoooo muh classic muted meow what dance
saved listening hmm hmmm mmm mhm huh wicked yes no yep nope lol lmao lmfao cool nice wait waiting why
bye hello sad happy mad angry sleep run stop go come look looking love hate good bad real true false same
this that based dead rip cat dog fish food drink money buy sell help please thanks sorry wow omg bruh me
you we they him her sing cry laugh smile wave point sit stand kiss hug bored tired awkward cinema life
crunch timeout binoculars offline sigma sure tasty ohno oh ono sus thinking concerned ghost drake owo uwu
oopsie om where loading vibe smh frfr fr ta papa pointless sussy flushed erm stare aim scared mods bitrate
damn cooked guh eww wtf um uhm mlem idiot yapping stripp qq woof war learning hehe praying emo sneak there
death alarm milk aww deal poor skip leave enough pog punch bop ads pain voices lurk hai sex wot staring
deadass ong re er ky panic cope shrug noted police troll edm clean hah assemble holy noway nails fire
focus alert finally banned band now like judge slay hold riot frick lockin lo ll ww vs frog roach
begging gaming rave british mybad robert chatting idk joel mitosis pedro happ countdown
flirt considering realization doid dans devious sisyphus hydrate gulp british catting threw""".split())
# Shouting these means the emote, not the word.
SHOUTED_EMOTES = {"HUH", "YEP", "WICKED", "VIBE", "NOWAY", "BASED", "COOKED", "SUSSY", "PANIC", "NOTED", "Pog"}


def needs_colons(name):
    if name in SHOUTED_EMOTES:
        return False
    # Smileys, dots and numbers such as :3 ... 1984
    if name.startswith(":") or not (re.search(r"[A-Za-z]{2}", name) or name in ("D:", "o7")):
        return True
    return name.lower() in COMMON


def fetch(url, body=None):
    data = json.dumps(body).encode() if body else None
    request = urllib.request.Request(url, data, {
        "User-Agent": "emote-pack-builder/1.0", "Content-Type": "application/json"})
    for attempt in range(3):
        try:
            with urllib.request.urlopen(request, timeout=20) as response:
                return response.read()
        except OSError:
            if attempt == 2:
                raise


def top_emotes(count):
    """The most-used emotes with distinct names. 7TV's search stops at 10,000."""
    query = """query($p:Int!){emotes{search(query:null,sort:{sortBy:TOP_ALL_TIME,order:DESCENDING},
      page:$p,perPage:100){items{id defaultName flags{nsfw private}}}}}"""
    found = {}
    for page in range(1, 101):
        reply = json.loads(fetch("https://7tv.io/v4/gql", {"query": query, "variables": {"p": page}}))
        if reply.get("errors"):
            raise RuntimeError(reply["errors"][0].get("message"))
        items = reply["data"]["emotes"]["search"]["items"]
        for item in items:
            flags = item["flags"]
            if not flags["nsfw"] and not flags["private"] and usable(item["defaultName"]):
                found.setdefault(item["defaultName"], item["id"])
        if len(found) >= count or not items:
            break
    return list(found.items())[:count]


def usable(name):
    # "|" is WoW's escape character; whitespace could never match one word.
    return re.fullmatch(r"[^\s|\"\\]{2,60}", name) is not None


def strip_comment(line):
    # Only a "#" at the start or after a space, so names may contain one.
    return re.split(r"(?:^|\s)#", line, maxsplit=1)[0].strip()


def read_config(path):
    """Returns [(name, id)]; earlier lines win when two emotes share a name."""
    emotes = []
    for raw in path.read_text(encoding="utf-8-sig").splitlines():
        line = strip_comment(raw)
        if not line:
            continue
        if match := re.fullmatch(r"top\s+(\d+)", line, re.I):
            emotes += top_emotes(int(match[1]))
        elif match := re.search(rf"emote-sets/({ID}|global)", line):
            data = json.loads(fetch(f"https://7tv.io/v3/emote-sets/{match[1]}"))
            emotes += [(e["name"], e["id"]) for e in data.get("emotes") or []]
        elif match := re.search(rf"emotes/({ID})(?:\s+(\S+))?", line):
            name = match[2] or json.loads(fetch(f"https://7tv.io/v3/emotes/{match[1]}"))["name"]
            emotes.append((name, match[1]))
        else:
            print(f"  ! Didn't understand this line in emotes.txt: {line}")
    unique = {}
    for name, emote_id in emotes:
        if usable(name):
            unique.setdefault(name, emote_id)
    return list(unique.items())


def load_frames(data):
    """Returns (frames, fps), resampled to evenly spaced frames."""
    image = Image.open(io.BytesIO(data))
    frames, ends, clock = [], [], 0
    for index in range(getattr(image, "n_frames", 1)):
        image.seek(index)
        frames.append(image.convert("RGBA"))
        clock += image.info.get("duration") or 100
        ends.append(clock)
    count = min(len(frames), MAX_FRAMES)
    if count == 1:
        return frames[:1], 0
    picked, source = [], 0
    for index in range(count):
        moment = index * clock / count
        while ends[source] <= moment:
            source += 1
        picked.append(frames[source])
    return picked, count * 1000 / clock


def power_of_two(value):
    return 1 << (value - 1).bit_length()


def build_sheet(frames):
    width, height = frames[0].size
    aspect = min(width / height, MAX_ASPECT)
    inner_h = CELL_H - 2
    inner_w = max(8, round(inner_h * aspect))
    cell_w = inner_w + 2
    options = []
    for columns in range(1, len(frames) + 1):
        w = power_of_two(columns * cell_w)
        h = power_of_two(math.ceil(len(frames) / columns) * CELL_H)
        if w <= 2048 and h <= 2048:
            options.append((w * h, max(w, h), columns, w, h))
    _, _, columns, sheet_w, sheet_h = min(options)
    sheet = Image.new("RGBA", (sheet_w, sheet_h))
    for index, frame in enumerate(frames):
        small = frame.resize((inner_w, inner_h), Image.LANCZOS)
        sheet.paste(small, (index % columns * cell_w + 1, index // columns * CELL_H + 1))
    return sheet, cell_w, columns


def existing_layouts():
    """Sheet layouts of emotes converted earlier, so they aren't downloaded again."""
    data = ADDON / "EmoteData.lua"
    layouts = {}
    if data.exists():
        for line in data.read_text(encoding="utf-8").splitlines():
            if line.startswith("{"):
                row = json.loads("[" + line[1:-2] + "]")
                if (OUT / f"{row[1]}.tga").exists():
                    layouts[row[1]] = row[2:9]
    return layouts


def convert(name, emote_id):
    try:
        frames, fps = load_frames(fetch(f"https://cdn.7tv.app/emote/{emote_id}/2x.webp"))
        sheet, cell_w, columns = build_sheet(frames)
        sheet.save(OUT / f"{emote_id}.tga", compression="tga_rle", orientation=1)
    except Exception as error:  # one broken emote must not lose the whole pack
        print(f"  ! Skipped {name}: {error}")
        return None
    return [sheet.width, sheet.height, cell_w, CELL_H, columns, len(frames), round(fps, 2)]


def lua_row(name, emote_id, layout):
    values = [name, emote_id, *layout, needs_colons(name)]
    return "{" + ",".join(json.dumps(v, ensure_ascii=False) for v in values) + "},"


def main():
    emotes = read_config(HERE / "emotes.txt")
    if not emotes:
        sys.exit("No emotes found. Check emotes.txt.")
    OUT.mkdir(parents=True, exist_ok=True)
    layouts = existing_layouts()
    names = {emote_id: name for name, emote_id in emotes}
    missing = [emote_id for emote_id in names if emote_id not in layouts]
    print(f"{len(emotes)} emotes, {len(missing)} to download...", flush=True)
    with ThreadPoolExecutor(min(12, os.cpu_count() or 4)) as pool:
        results = pool.map(lambda emote_id: convert(names[emote_id], emote_id), missing)
        for done, (emote_id, layout) in enumerate(zip(missing, results), 1):
            if layout:
                layouts[emote_id] = layout
            if done % 100 == 0:
                print(f"  {done} of {len(missing)}", flush=True)
    rows = [lua_row(name, emote_id, layouts[emote_id])
            for name, emote_id in emotes if emote_id in layouts]
    if not rows:
        sys.exit("Every download failed; the old emote list was kept.")
    header = ("-- Generated by tools/update_emotes.py\n"
              "-- name, file, sheetW, sheetH, cellW, cellH, columns, frames, fps, needsColons\n"
              "local _, ns = ...\nns.EmoteData = {\n")
    (ADDON / "EmoteData.lua").write_text(header + "\n".join(rows) + "\n}\n", encoding="utf-8")
    # Remove textures from earlier runs that are no longer listed.
    current = {emote_id for _, emote_id in emotes}
    for old in OUT.glob("*.tga"):
        if re.fullmatch(ID, old.stem) and old.stem not in current:
            old.unlink()
    size = sum(f.stat().st_size for f in OUT.glob("*.tga")) / 1e6
    print(f"Done: {len(rows)} emotes, {size:.0f} MB.")


if __name__ == "__main__":
    main()
