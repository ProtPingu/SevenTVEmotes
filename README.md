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

You'll get a preview in reply. Once a maintainer approves it, a new version is built automatically.

## For maintainers

- **Approve:** add the `approved` label to the suggestion.
- **Decline:** close it.
- **Remove an emote:** delete its line from `tools/emotes.txt`.

To build the emotes on your own PC, run `tools\Update Emotes.bat` (needs Python 3).

Emotes belong to their creators and come from [7TV](https://7tv.app). To have one removed, open an issue.
