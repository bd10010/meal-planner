# Food data (1h: nutrition and cost estimates)

`foods.py` lists every food the app can estimate. `build.py` turns it,
plus public data, into `lib/domain/nutrition/food_table.dart` (generated,
committed). Change `foods.py` and run the build again; never edit the Dart
file by hand. Decisions: D-080, D-081, D-250 in `docs/DECISIONS.md`;
lessons L-080 to L-084, L-260.

625 foods since D-250, in 17 groups: `G("Poultry")` in `foods.py` starts a
group, and `build.py` writes `foodTableGroups` (each group's name and first
index) after `foodTable`; My foods lists the table by them. Put a new food
**at the end of its group** (ties between equal phrases go to the food
listed first, D-082). Seven foods have `fdc=None` and `macros=` set by
hand from typical labels, because SR Legacy has nothing for them: roast
beef (deli), prosciutto, oat milk, mascarpone, ravioli, gnocchi, alfredo
sauce. Brand words in phrases only where people say the brand for the food
("velveeta", "oreo", "gatorade"), never a company name that comes before
many foods ("kraft", "jiffy"): the receipt reader keeps any food word in a
name (D-089).

## Checking a change (L-260)

`B:\Personal\MealPlanner_FoodData\notes\zz_dump_d250_tmp_test.dart.txt`
dumps the food, grams, calories and cost of every line of the 25 samples
and the 27 saved pages, and `matchFood` of every name in `d250_probes.txt`
(beside it): copy it into `test/zz_dump_tmp_test.dart`, run it with
`DUMP_OUT=<file> flutter test test/zz_dump_tmp_test.dart` before and after
the change, `diff` the two, and delete the test. Read every changed line.
D-250's own before and after are `d250_dump_before.txt` and
`d250_dump_after.txt`.

## The data (not committed)

A copy of every download is kept in `B:\Personal\MealPlanner_FoodData\`
(39 MB). Never commit it.

| File | What | Where from |
|---|---|---|
| `sr_legacy/*.csv` | USDA FoodData Central **SR Legacy** (April 2018): kcal (nutrient 1008), protein (1003), fat (1004), carbs (1005) per 100 g, and portion weights | https://fdc.nal.usda.gov/fdc-datasets/FoodData_Central_sr_legacy_food_csv_2018-04.zip (unzip) |
| `bls*.json` | Raw answers of the **BLS API**: average prices (`APU0000…`, U.S. city average) and the CPI series `CUUR0000SAF113` (fruits and vegetables) and `CUUR0000SAF11` (food at home) | `fetch_bls.py`, below |
| `ers_veg.csv`, `ers_fruit.csv` | USDA ERS **Fruit and Vegetable Prices** (2023 data): price per pound and the preparation yield | https://www.ers.usda.gov/media/6240/all-vegetables-average-prices-csv-format.csv and https://www.ers.usda.gov/media/6210/all-fruits-average-prices-csv-format.csv (page: https://www.ers.usda.gov/data-products/fruit-and-vegetable-prices) |
| `pages/` | 27 real recipe pages (Allrecipes, Budget Bytes, Cookie and Kate, Love and Lemons, RecipeTin Eats, Simply Recipes, BBC Good Food), fetched once each with the app's own User-Agent (L-027): 13 in 1h session 2, 14 in session 3 (baking, curries, Asian sauces, a stock-cube soup, metric and UK recipes, breakfast, a salad), for calibrating the estimator against the sites' JSON-LD nutrition (L-084). Never commit them | curl, one request per page |
| `fdc_index.json`, `fred_titles.txt`, `notes/` | Working files: an SR Legacy index (description, macros, portions), the names of the BLS series tried, a dump of the samples' parsed ingredient lines, the scratch scripts (1h session 1); the two calibration dump tests (`zz_dump_*_tmp_test.dart.txt`: copy into `test/`, run, delete) and their output (`*_estimate_session2.txt`) (1h session 2); session 3's output (`web_pages_estimate_session3.txt`) and a one-line-per-recipe summary before and after its fixes (`web_pages_summary_*session3.txt`) | — |

**Sites that refuse scripts:** `www.bls.gov` and `download.bls.gov` answer
403 to anything but a browser. Don't work around it (L-027): the BLS API
has the same numbers. FRED (fred.stlouisfed.org) series pages give a
series' name, one page at a time, by curl; its search and list pages need
JavaScript (L-080).

## Build

From the repo root:

```bash
D=B:/Personal/MealPlanner_FoodData
python -I tool/food_data/build.py --sr "$D/sr_legacy" --bls "$D"/bls*.json \
    --ers "$D/ers_veg.csv" "$D/ers_fruit.csv" \
    --out lib/domain/nutrition/food_table.dart
dart format lib
```

It stops with a list of problems (an FDC id with no data, a BLS series
or ERS row that isn't there, an unknown `cooked`/`canned` food) and
writes nothing until they're fixed. Each food in the Dart file gets two
comments: the FDC food's description and where its price came from. **Read
the descriptions after every change** (L-081): a wrong id still builds.

## How prices are worked out (D-081)

All prices are per gram **as bought**; the app divides by `trim` (the part
eaten) for a recipe's cost.

- `bls(code, grams)`: the average of the last 12 months of the BLS series,
  for `grams` (a pound unless stated: a dozen eggs = 12 × 50 g, a gallon of
  milk, …). Already today's prices.
- `ers(item, form)`: ERS's 2023 price per pound (or per pint for juice) ×
  the CPI for fruits and vegetables, last 12 months ÷ 2023 (×1.0507 in
  Dec 2026). `ers(item, form, makes=2.5)` is for a cooked food priced
  from the dry one: a pound of dried lentils makes 2.5 lb cooked.
- `est(dollars, grams)`: Claude's estimate of a typical 2025 store-brand
  shelf price (Walmart/Kroger-like), × the CPI for food at home, last 12
  months ÷ 2025 (×1.023). Marked `priceIsEstimate` in the table. Used where
  BLS and ERS have nothing (most packaged foods, spices, sauces).

## Refreshing the prices

Once a year or so:

1. `python -I tool/food_data/fetch_bls.py B:/Personal/MealPlanner_FoodData --dry-run`
   shows the requests; without `--dry-run` it downloads them as
   `bls_1.json`, `bls_2.json` (2 of the ~25 requests a day allowed
   without an API key). Move the old `bls*.json` aside first: the build
   reads every file given. Not run yet (1h session 1 fetched by hand with
   curl, same API); check its output the first time.
2. If ERS has published a newer year, download both CSVs again and change
   `ERS_YEAR` in `build.py`.
3. If the estimates are redone for a newer year, change `EST_YEAR`.
4. Build, read the diff of `food_table.dart`, run `flutter test`.

## Finding a food's FDC id

```bash
python -I tool/food_data/find_food.py B:/Personal/MealPlanner_FoodData/sr_legacy "^Leeks" "raw"
```

Every regex must match the description. Prefer the plain raw (or plain
canned) food, not low-sodium, branded, reduced-fat or cooked variants,
unless that's what recipes mean (L-081). The portions it prints give
`cup`, `each`, `units` (`1 cup, chopped=160g`, `1 large=150g`).
