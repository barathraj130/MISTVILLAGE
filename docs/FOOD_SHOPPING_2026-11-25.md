# Food shopping and street food — 25 November 2026

The food shopping brief: buying food and drink in Coimbatore's shops and stalls, carrying it, and sitting somewhere to
eat it, each thing its own way.

## 1. What was already there (reused, not duplicated)

| Brief's system | In the game | What changed |
|---|---|---|
| Wallet | `fines.sim.money` (sim.gd, the one save file) | nothing: every price is paid from it |
| Inventory | `goods.gd` bag, saved in the save file's `"goods"` | food and drinks from `story/food.json` can be in it now (`Goods.item`) |
| Shop counter UI | `store.gd` (a plain list) | rebuilt as a shop's menu (below); the old `open(title, ids, wallet)` still works (medical, hardware, the hill towns) |
| Bag UI | `bag.gd` (a plain list; eating was an instant energy bump) | rebuilt (below); eating goes to a table |
| Eating | `eater.gd` + `eat_profiles.gd` + `food_kit.gd` (the universal eating system: home, eateries) | new foods, a packet's opening, a bottle's cap, drinking from a bottle |
| Restaurants | `order_screen.gd` (story eateries) | untouched (the story's eateries, Amma's table, breakfast scenes: unchanged) |
| Sellers | `city_activity.gd` (stall sellers, tea benches), `city_doors.gd` (shopkeepers, rooms) | a stall's seller is its vendor; the seller keeps the stall's own hours |
| Sitting | `player.gd sit_down_at / stand_up_from_seat` | used for every seat |

## 2. Built

| File | What |
|---|---|
| `story/shops.json` | every business kind: names, boards, menu (category, item, price ₹, a day's stock), hours, items served only at some hours (tiffin, meals, evening), the vendor's greetings and thanks. Prices and stock are data, not code. |
| `story/food.json` | 23 new dishes: puff, egg puff, samosa, bajji, bonda, chips, biscuits, chocolate, mixture, bun, cake, laddu, mysore pak, bananas, veg and chicken biryani, water bottle, soft drink, goli soda, mosambi and watermelon juice, rose milk, rose milkshake |
| `scripts/city/goods.gd` | `item(id)` (a goods thing or a dish), the businesses: `menu_of`, `price_in`, `open_at`, `served_at`, `board`, `line`, each shop's stock today (`stock`, `left_in`, `sell`: restocked each game day, in the save file's `"shops"`) |
| `scripts/city/food_shops.gd` | the food businesses in the street, their tables, and eating out (below) |
| `scripts/city/store.gd` | the shop's menu: pictures of the food (rendered from food_kit.gd), names, ₹ prices, "only n left", "sold out today", "served 12 PM – 3:30 PM", category tabs, − n +, the basket and its total, the wallet after, Pay → a confirmation → handed over; "₹n short" when the money isn't there |
| `scripts/city/bag.gd` | pictures, how many, food / drink / first aid / safety; Enter eat or drink (at a table), Space to eat two things together (a puff and a tea), D twice to throw one away |
| `scripts/story/food_kit.gd` | the new foods as things on the table: snacks on a square of paper; packets standing (chips, mixture) with a crimped top; a chocolate in its wrapper; biscuits out of their packet; bottles (water with a screw cap; a soda opened at the counter); juices, rose milk and a milkshake in tall glasses; biryani with raita |
| `scripts/story/eat_profiles.gd` | `packet` (the left hand steadying the packet's side, the right taking a few from the opening) and `sip_bottle` (held round its body, tipped further than a glass) |
| `scripts/story/eater.gd` | the open step: a packet's top torn off by both hands, a chocolate's wrapper end torn off, a bottle's cap twisted twice and lifted off; the seal held in the fingers and put down on the table beside it (never vanishing, never jumping) |

### Where the businesses are

- **Stalls**: the city's own stalls and carts (city_streamer.gd's props: where the map has them, along bazaars, main
  roads, bus stops and junctions). A wooden stall with a bench is a tea stall, the others bajji stalls; a push cart a
  juice cart or a fast-food cart; a snack cart a snack cart. The same one each visit. Nothing new is scattered: the
  stalls were there; they now sell.
- **Shops** in buildings (city_doors.gd's shops): kirana (grocery and convenience), bakery, tea shop, sweet shop,
  juice shop, fast-food outlet, restaurant. The bakery and juice shop use the tea shop's room (jars, tables), the sweet
  shop the kirana's, the fast-food outlet the restaurant's.
- **Tables**: a stall with seats gets a steel table and two plastic chairs beside it, set down only on footpath or
  open ground that's level and clear (not asphalt, not a pole, a tree, a parked bike, a wall, the stall or its bench:
  checked by ray and by shape); none if there's no such ground. Inside, the room's own chairs that face a table and
  that nobody's in.

### Hours (shops.json)

Tea stall 5:30 AM – 10 PM · bajji stall 3:30 – 9:30 PM · juice 10 AM – 10:30 PM · fast-food cart 5 – 11:30 PM ·
snack cart 4 – 10 PM · kirana 7 AM – 10 PM · bakery 7 AM – 10:30 PM · sweets 9 AM – 9:30 PM · fast food 11 AM – 11 PM ·
tea shop 5:30 AM – 10 PM · restaurant 6:30 AM – 10:30 PM (tiffin to 11:30, meals 12 – 3:30, parotta and fried rice from 6).

## 3. Tested

In the city (`--foodtest=172,193`: the Town Bus Stand bazaar at 5 PM, a self-test: the player's save untouched, the
save check written to its own file and deleted): **all 21 checks pass.**

| Check | Result |
|---|---|
| a stall with a table near | 7 stalls with seats within 90 m; Kovai Tea Point (a tea stall), its table and two chairs set down beside it |
| its seller | there (city_activity.gd), turns and greets: "Come, come. Strong tea, fresh vada." |
| one snack | a vada: wallet ₹500 → ₹490, bag {vada: 1} |
| several | 2 tea and a bun: paid ₹45, as expected |
| not enough money | ₹3 in the wallet: "Not enough money: ₹7 short", nothing taken, the wallet and bag as they were |
| sold out | water bottles at 0: "Sold out today", it can't be added |
| closed | at 3 AM: the counter doesn't open; "Kovai Tea Point · closed · opens at 5:30 AM" |
| eating | the bun and a tea at the stall's table: sat, 8 of 8 bites (the bun bitten smaller, the tea sipped down), up again; energy 40 → 58; the bag one bun and one tea less |
| drinking | a water bottle: the cap twisted off and put on the table, a drink, stopped: the bottle back in the bag |
| the bakery | Royal Bakes (a shop room): "E: the counter: Royal Bakes"; a puff and a tea for ₹35; a free table (7 of 8: a small steel table before a bench seat, the tea shop room has benches only); the puff eaten and the tea drunk, 8 of 8 bites, energy +27 |
| saved and loaded | the bag, the wallet (₹390) and both shops' stock written and read back the same |

At the table (`tests/eat_test.gd`): the chips packet opened (both hands, the top strip held and put down) then chips
taken from it, the hands kept out of the table and packet (deepest 1.1 mm); the water bottle's cap twisted off, the
bottle lifted to his lips, the level going down; a puff bitten smaller and a tea sipped; poori (an old dish) unchanged.
`tests/eat_coverage.gd`: every new dish has its own method (puff, samosa: hold_one; chips: packet; water: sip_bottle;
biryani: mix_scoop with raita).

Not run this time: the hill towns' shops (`drive_game.gd` SHOPTEST, which now presses confirm after Pay) and
`--doortest`. The engine sometimes aborts as it quits after a city self-test ("recursive_mutex lock failed"), after
every check has printed; it's at Godot's shutdown, not in this code.

## 4. Limitations (said plainly)

- Eating needs a seat with a table (a stall's, a shop's, a restaurant's). He doesn't eat standing or walking, and a
  bus shelter's bench has no table: the bag says to find a seat.
- The food is made from shapes in code (food_kit.gd's way): it reads as the thing, it isn't final art. A banana is
  eaten without peeling it; a puff shrinks evenly rather than losing a bitten edge.
- A soda bottle comes opened (the shopkeeper opens it with the opener); only a screw cap is opened at the table.
- The vendor turns, greets (a subtitle), and hands over with the crowd's Give clip; the food isn't a thing passing
  between their hands, it goes into the bag at the counter.
- Juice and tea glasses are not returned to the stall; the table is cleared when he gets up.
- An indoor bakery is the tea shop's room (no bakery room model of its own yet); a sweet shop is the kirana's.
- Prices are 2026 Coimbatore street prices as best known; they're all in shops.json to change.
