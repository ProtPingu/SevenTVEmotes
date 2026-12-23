# 7TV Emotes for World of Warcraft

Shows 7TV emotes in WoW chat. Unofficial; not affiliated with 7TV or Blizzard.

Emotes are sent as plain text, so only people who also have the addon see the pictures.

## Install

1. Open the [latest release](https://github.com/ProtPingu/SevenTVEmotes/releases/latest) and download the `SevenTVEmotes` zip.
2. Extract it into your game version's `Interface\AddOns` folder.
3. Fully restart WoW, then type `/7tv`.

## Suggest an emote

1. Open the [suggestion form](https://github.com/ProtPingu/SevenTVEmotes/issues/new?template=emote.yml).
2. Paste the emote's 7tv.app link.

A bot checks it and replies. It adds the emote and builds a new version by itself if the emote:

- is at least 30 days old and used by 100 or more channels on 7TV
- isn't marked 18+, and has nothing unsuitable in its name or tags
- isn't in the addon already, under that name or another

Anything else waits for a maintainer, as does more than 5 suggestions a day from one person.

## For maintainers

- **Approve a waiting suggestion:** add the `approved` label.
- **Decline:** close it.
- **Pause the bot:** open Actions, choose Emote suggestions, then Disable workflow.
- **CurseForge:** every release is uploaded there too, without the emotes in `tools/curseforge_exclude.txt`, once `X-Curse-Project-ID` is in the `.toc` and the `CF_API_KEY` secret is set.
- **Remove an emote:** delete its line from `tools/emotes.txt`.

To build the emotes on your own PC, run `tools\Update Emotes.bat` (needs Python 3).

Emotes belong to their creators and come from [7TV](https://7tv.app). To have one removed, open an issue.
