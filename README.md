# SleeveKit card data

Collects Pokémon TCG card names, prices, price history and exchange rates once a day, and
publishes them as small files for the SleeveKit app.

- Card lists: [TCGdex](https://tcgdex.dev)
- Prices: TCGplayer, by way of [TCGCSV](https://tcgcsv.com) (thank you!)
- Exchange rates: [Frankfurter](https://frankfurter.dev)

If a source breaks or the data shrinks suddenly, the run stops and the last good
files stay online. To run it by hand: `dart pub get`, `dart run bin/collect.dart`,
`dart run bin/build.dart`.

Unofficial. Not affiliated with, or endorsed by, Pokémon, Nintendo or TCGplayer.
