# Logistic Ledger

A Factorio 2.1 mod that shows exactly where your items are in your logistic networks.

Total network counts are not always enough. Logistic Ledger splits every item into storage, passive provider, buffer and active provider chests, so you can see things like "how much concrete is in storage before robots start pulling from my passive providers".

## Features

- **Per surface, per network.** Pick a surface (or all of them) and a single network or every network on it.
- **Item grid** with search (in your own language or by internal name) and sorting by stock or by item order.
- **Breakdown by chest type** for the selected item, plus items carried by robots and the largest stacks with a show on map button.
- **Requests vs supply.** How much requester, buffer and personal logistic slots ask for, how much is already there, on the way, and still missing.
- **Compare networks** side by side, per chest type, when looking at a whole surface or every surface.
- **Highlight on map.** Outline every chest holding an item, coloured by chest type, in the world and on the map.
- **Network health.** Warnings for missing or full storage, missing or fully busy robots, and robots queueing to charge.
- **Watchlist.** Pin any item to a live on screen list with counts, trend per minute and time until empty. Watch the network total or a single chest type (for example storage only) and get an alert when it drops below a threshold.
- **Cybersyn support (optional).** Stock at provider stations, outstanding requests and items in dispatched trains, with show on map for stations.
- **Quality aware.** Qualities are grouped by default. Toggle one slot per quality, or filter the breakdown to a single quality. The quality controls only appear when more than one quality exists.
- **Shift + Z** over any item, building, tile or recipe (inventories, GUIs, the world, the map) opens a compact inspector for that item, scoped to the network under your cursor, with surface and network filters and a button to open the full ledger.
- **Rename networks** right from the ledger.
- Top button compatible with GUI Unifyer, plus a shortcut bar button.

## Requirements

- Factorio 2.1 (base game only). Space Age, Quality and Cybersyn are optional.

## Settings (per player)

| Setting | Default | Description |
|---|---|---|
| Show top button | On | Adds the button to the shared mod button bar. |
| Show watchlist | On | Shows pinned items at the left of the screen. |
| Auto refresh interval | 2 s | How often an open ledger updates. 0 disables auto refresh. |
| Include personal roboport networks | Off | Lists networks from personal roboports on characters and spidertrons. |

## License

The source is open to read, learn from and contribute to, but not to redistribute, fork or sell. You can reuse short excerpts in your own mods with credit. See [LICENSE](LICENSE) for the full terms.

## AI Disclosure
AI was used to help me write the bulk of this. I am a developer with an understanding of how it all works, but AI allows me to write things faster than ever before.
Mod is tested, and code reviewed by me.
