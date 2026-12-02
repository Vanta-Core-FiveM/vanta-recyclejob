# vanta-recyclejob

The recycling warehouse job for [Vanta Core](https://github.com/Vanta-Core-FiveM/vanta-core). Forked from qb-recyclejob.

- **The warehouse:** walk in through the door in Paleto Bay (it takes you to the warehouse interior) and clock in
  at the desk.
- **Packages:** the pile you should pick from is outlined. Pick a package up, carry it to the drop-off and unpack
  it for a few random materials (metal scrap, plastic, copper, rubber, iron, aluminium, steel, glass), with a
  chance of a crypto stick.
- **Materials counter:** the dock worker buys materials back. A Vanta UI panel lists what you carry with the
  price; pick how many to sell.
- **Limited stock (optional):** the warehouse only holds so much of each material. Packages take from it and
  selling puts it back.

## Requirements

- [vanta-core](https://github.com/Vanta-Core-FiveM/vanta-core)
- [vanta-inventory](https://github.com/Vanta-Core-FiveM/vanta-inventory)
- [vanta-target](https://github.com/Vanta-Core-FiveM/vanta-target) (optional: without it, or with
  `setr UseTarget false`, you get `[E]` prompts)

No PolyZone, qb-menu, qb-input or progressbar needed.

## Installation

Put this folder in your `resources` directory and add, after `vanta-core` and `vanta-inventory`:

```cfg
ensure vanta-recyclejob
```

It also answers to the `qb-recyclejob` name. Settings are in `config.lua`: places, how close you must be,
times, rewards, prices, stock and `Config.MaxPackagesPerHour`.

### For other resources

Nothing to call: the job is self-contained. The old `qb-recyclejob:server:sellItem` event still works and goes
through the same checks as the counter.

## Security

The server decides everything that gives items or money. A client can only ask:

- **Duty:** only at the duty desk. The server keeps who is on duty.
- **Which pile:** the server picks it (never the same one twice in a row) and only accepts a pickup there.
- **Timing:** picking up and unpacking are started on the server, which picks the time, and finished only after
  that time has passed, while you're still at the right spot. One step at a time.
- **Rewards:** the materials, amounts and the lucky item are rolled on the server from `config.lua`, and capped
  by the warehouse stock. Full pockets don't eat the stock.
- **Hourly limit:** `Config.MaxPackagesPerHour` per character (survives relogging).
- **Selling:** only at the counter, only items on the server's price list, only whole amounts you actually carry,
  at the server's price, rate limited. Items are taken from every slot they're in before you're paid.

### Changes from qb-recyclejob

- **Anyone could get unlimited materials and crypto sticks:** `qb-recyclejob:server:getItem` gave a package's
  rewards to any client standing near the drop-off. Nothing checked that you were on duty, had picked a package
  up or had waited for the unpacking, so a cheater could send it as fast as they liked.
- **Duty, the pile and the timings only existed on the client**, so the server couldn't tell a real package from
  a fake one.
- **Players were banned permanently by a distance check:** three requests from more than 5 m away (lag, or
  walking off mid-unpack) added a permanent ban to the database. The counting code also crashed (`nil + 1`)
  before it could work. The server now just refuses the request.
- **Sell amounts weren't checked:** a missing amount crashed the event, and fractional amounts were accepted.
  Amounts must now be whole, positive numbers.
- **The price list callback never answered** when you were too far away, so the client waited forever.
- The client crashed when you were too far to sell (`Lang:t(...) 'error'` was missing a comma), and cancelling the
  amount input errored (`if not dialog and dialog.amount`).
- The pickup time was rolled once when the resource started, so it was the same all session.
- The Spanish translation never loaded (`Lang = Lang or ...`).
- Replaced: PolyZone (box zones are in `lib/zones.lua`), qb-target (vanta-target, or `[E]` prompts), qb-menu and
  qb-input (a Vanta UI counter page), and the progressbar (built in).

## Testing

```sh
lua tools/test_server.lua
```

Runs the server code against fake natives, a fake Vanta Core and a fake inventory (78 checks: the old free
materials hole, the door, duty, the server's pile, pickup and unpacking timing and distance, rewards and the
lucky item, full pockets, stock limits, the hourly limit, selling with bad amounts, items and distances, selling
across slots, the old sell event, plus every client file compiling and every text key existing). The page's
script is checked with `node --check html/app.js`, and `html/index.html` opens in a normal browser with sample
data.

## Credits

Based on qb-recyclejob by Kakarot and the QBCore Framework team; their history is kept in this repository's git log.

## License

GPL-3.0, like qb-recyclejob (see LICENSE).
