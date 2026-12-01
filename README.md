# Logistic Ledger

A Factorio 2.1 mod that shows exactly where your items are in your logistic networks.

Total network counts are not always enough. Logistic Ledger splits every item into storage, passive provider, buffer and active provider chests, so you can see things like "how much concrete is in storage before robots start pulling from my passive providers".

## Features

- **Per surface, per network.** Pick a surface (or all of them) and a single network or every network on it.
- **Item grid** with search and sorting by stock or by item order.
- **Breakdown by chest type** for the selected item, plus items carried by robots, the largest stacks (with a show on map button) and per network totals.
- **Quality aware.** Qualities are grouped by default. Toggle one slot per quality, or filter the breakdown to a single quality. The quality controls only appear when more than one quality exists.
- **Shift + Z** over any item, building, tile or recipe (inventories, GUIs, the world, the map) opens the ledger on that item, scoped to the network under your cursor.
- **Rename networks** right from the ledger.
- Top button compatible with GUI Unifyer, plus a shortcut bar button.

## Requirements

- Factorio 2.1 (base game only). Space Age and Quality are optional.

## Settings (per player)

| Setting | Default | Description |
|---|---|---|
| Show top button | On | Adds the button to the shared mod button bar. |
| Auto refresh interval | 2 s | How often an open ledger updates. 0 disables auto refresh. |
| Include personal roboport networks | Off | Lists networks from personal roboports on characters and spidertrons. |

## AI Disclosure
AI was used to help me write the bulk of this. I am a developer with an understanding of how it all works, but AI allows me to write things faster than ever before.
Mod is tested, and code reviewed by me.
