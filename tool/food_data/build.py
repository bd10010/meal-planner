"""Writes lib/domain/nutrition/food_table.dart from foods.py and the data.

    python -I tool/food_data/build.py --sr <SR Legacy CSV folder> \
        --bls <BLS API response .json> [more .json ...] \
        --ers <ERS vegetables .csv> <ERS fruit .csv> \
        --out lib/domain/nutrition/food_table.dart

then `dart format lib`. See README.md for where each file comes from.
"""
import argparse
import csv
import importlib.util
import json
import os
import sys

# The years the two kinds of old prices are from: they are brought up to
# today's prices with the Consumer Price Index (CPI-U, U.S. city average).
ERS_YEAR = "2023"  # ERS Fruit and Vegetable Prices, 2023 data
ERS_CPI = "CUUR0000SAF113"  # Fruits and vegetables
EST_YEAR = "2025"  # Claude's estimates of 2025 store-brand prices
EST_CPI = "CUUR0000SAF11"  # Food at home

NUTRIENTS = {"1008": "kcal", "1003": "protein", "1004": "fat",
             "1005": "carbs"}
PINT_ML = 473.176


def load_spec(path):
    spec = importlib.util.spec_from_file_location("foods", path)
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m


def read_sr(folder, wanted):
    desc, macros = {}, {}
    with open(os.path.join(folder, "food.csv"), encoding="utf-8") as f:
        for r in csv.DictReader(f):
            if r["fdc_id"] in wanted:
                desc[r["fdc_id"]] = r["description"]
    with open(os.path.join(folder, "food_nutrient.csv"), encoding="utf-8") as f:
        for r in csv.DictReader(f):
            k = NUTRIENTS.get(r["nutrient_id"])
            if k and r["fdc_id"] in wanted:
                macros.setdefault(r["fdc_id"], {})[k] = float(r["amount"])
    return desc, macros


def read_bls(files):
    """Monthly values per series: {series: {(year, month): value}}."""
    out = {}
    for path in files:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
        for s in d["Results"]["series"]:
            for p in s["data"]:
                if p["period"].startswith("M") and p["period"] != "M13":
                    try:
                        v = float(p["value"])
                    except ValueError:
                        continue  # "-": not collected that month
                    out.setdefault(s["seriesID"], {})[
                        (p["year"], p["period"])] = v
    return out


def last12(months):
    keys = sorted(months, reverse=True)[:12]
    return sum(months[k] for k in keys) / len(keys), keys[0], len(keys)


def year_avg(months, year):
    vals = [v for (y, _), v in months.items() if y == year]
    if len(vals) < 10:
        sys.exit("CPI: only %d months in %s" % (len(vals), year))
    return sum(vals) / len(vals)


def read_ers(files):
    rows = {}
    for path in files:
        with open(path, encoding="utf-8-sig") as f:
            for r in csv.reader(f):
                if r[2] and r[2][0].isdigit():
                    rows[(r[0], r[1])] = (float(r[2]), r[3])
    return rows


def num(x):
    if x is None:
        return "null"
    x = round(float(x), 2)
    return str(int(x)) if x == int(x) else repr(x)


def dart_str(s):
    return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"


def dart_map(m):
    return "{" + ", ".join("%s: %s" % (dart_str(k), num(v))
                           for k, v in m.items()) + "}"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--spec", default=os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "foods.py"))
    ap.add_argument("--sr", required=True)
    ap.add_argument("--bls", nargs="+", required=True)
    ap.add_argument("--ers", nargs="+", required=True)
    ap.add_argument("--out", required=True)
    a = ap.parse_args()

    m = load_spec(a.spec)
    # G("Poultry") starts a group (D-250); its foods follow it.
    foods, groups = [], []
    for f in m.FOODS:
        if "group" in f:
            groups.append((f["group"], len(foods)))
        else:
            foods.append(f)
    ids = [f["id"] for f in foods]
    problems = [i for i in ids if ids.count(i) > 1]
    for f in foods:
        for alt in (f["cooked"], f["canned"]):
            if alt and alt not in ids:
                problems.append("%s: no food %r" % (f["id"], alt))
    desc, macros = read_sr(a.sr, {str(f["fdc"]) for f in foods if f["fdc"]})
    bls = read_bls(a.bls)
    ers = read_ers(a.ers)
    ers_factor = last12(bls[ERS_CPI])[0] / year_avg(bls[ERS_CPI], ERS_YEAR)
    est_factor = last12(bls[EST_CPI])[0] / year_avg(bls[EST_CPI], EST_YEAR)
    newest = max(last12(bls[ERS_CPI])[1], last12(bls[EST_CPI])[1])

    entries = []
    for f in foods:
        if f["macros"] is not None:
            kcal, protein, fat, carbs = f["macros"]
            source = "set by hand"
        else:
            n = macros.get(str(f["fdc"]))
            if not n or len(n) < 4:
                problems.append("%s: FDC %s has no macros" % (f["id"], f["fdc"]))
                continue
            kcal, protein, fat, carbs = (n["kcal"], n["protein"], n["fat"],
                                         n["carbs"])
            source = "FDC %s %s" % (f["fdc"], desc[str(f["fdc"])])
        kind, *rest = f["price"]
        if kind == "bls":
            series, grams = rest
            if series not in bls:
                problems.append("%s: no BLS data for %s" % (f["id"], series))
                continue
            dollars, (y, mo), n12 = last12(bls[series])
            per_gram = dollars / grams
            price_note = "BLS %s, %d months to %s-%s: $%.3f for %g g" % (
                series, n12, y, mo[1:], dollars, grams)
            price_kind = "survey"
        elif kind == "ers":
            item, form, makes = rest
            if (item, form) not in ers:
                problems.append("%s: no ERS row %s/%s" % (f["id"], item, form))
                continue
            dollars, unit = ers[(item, form)]
            if unit == "per pound":
                grams = 453.592
            elif unit.startswith("per pint"):
                grams = PINT_ML * (f["cup"] / 236.588)
            else:
                problems.append("%s: ERS unit %r" % (f["id"], unit))
                continue
            per_gram = dollars * ers_factor / grams / makes
            price_note = "ERS %s %s: $%.2f %s x CPI %.4f" % (
                ERS_YEAR, item + "/" + form, dollars, unit, ers_factor)
            if makes != 1:
                price_note += ", makes %g x its weight" % makes
            price_kind = "survey"
        else:
            dollars, grams = rest
            per_gram = dollars * est_factor / grams if grams else 0
            price_note = "estimate: $%.2f for %g g in %s x CPI %.4f" % (
                dollars, grams, EST_YEAR, est_factor)
            price_kind = "estimate"
        if f["buy"] == m.EACH and not f["each"]:
            problems.append("%s: bought each but no grams each" % f["id"])
        entries.append((f, (kcal, protein, fat, carbs), per_gram * 100000,
                        price_kind, source, price_note))

    if problems:
        sys.exit("\n".join(["Problems:"] + problems))

    out = []
    w = out.append
    w("// GENERATED by tool/food_data/build.py from tool/food_data/foods.py:")
    w("// edit those and run it again (see tool/food_data/README.md).")
    w("//")
    w("// Macros: USDA FoodData Central, SR Legacy (April 2018), per 100 g.")
    w("// Prices: BLS average prices (12 months to %s-%s); USDA ERS Fruit" % (
        newest[0], newest[1][1:]))
    w("// and Vegetable Prices (%s) x CPI %.4f; estimates of %s prices" % (
        ERS_YEAR, ers_factor, EST_YEAR))
    w("// x CPI %.4f.\n" % est_factor)
    w("import 'food.dart';\n")
    w("/// Every food the app can estimate, %d of them." % len(entries))
    w("const foodTable = <Food>[")
    for f, (kcal, protein, fat, carbs), cents_per_kg, price_kind, source, \
            price_note in entries:
        w("  // %s" % source[:74])
        w("  // %s" % price_note[:74])
        args = [dart_str(f["id"]),
                "match: [%s]" % ", ".join(dart_str(p) for p in f["match"]),
                "kcal: %s" % num(kcal), "protein: %s" % num(protein),
                "fat: %s" % num(fat), "carbs: %s" % num(carbs)]
        if f["cup"]:
            args.append("gramsPerCup: %s" % num(f["cup"]))
        if f["each"]:
            args.append("gramsEach: %s" % num(f["each"]))
        if f["sizes"]:
            args.append("sizes: %s" % dart_map(f["sizes"]))
        if f["units"]:
            args.append("units: %s" % dart_map(f["units"]))
        if f["trim"] != 1:
            args.append("trim: %s" % num(f["trim"]))
        args.append("centsPerKg: %s" % num(cents_per_kg))
        if price_kind == "estimate":
            args.append("priceIsEstimate: true")
        if f["buy"] == m.EACH:
            args.append("buyEach: true")
        elif f["buy"]:
            args.append("packageGrams: %s" % num(f["buy"]))
        if f["cooked"]:
            args.append("cooked: %s" % dart_str(f["cooked"]))
        if f["canned"]:
            args.append("canned: %s" % dart_str(f["canned"]))
        w("  Food(%s)," % ", ".join(args))
    w("];\n")
    w("/// The groups of [foodTable], as My foods lists them (D-250): each")
    w("/// group's heading and the index of its first food; it runs to the")
    w("/// next one's.")
    w("const foodTableGroups = <(String, int)>[")
    for name, start in groups:
        w("  (%s, %d)," % (dart_str(name), start))
    w("];")
    with open(a.out, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("\n".join(out) + "\n")
    print("%d foods; CPI: ERS x%.4f, estimates x%.4f; prices to %s-%s" % (
        len(entries), ers_factor, est_factor, newest[0], newest[1][1:]))


if __name__ == "__main__":
    main()
