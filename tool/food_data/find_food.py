"""Finds SR Legacy foods, to pick an `fdc` id for foods.py.

    python -I tool/food_data/find_food.py <SR Legacy CSV folder> "regex" ["regex" ...]

Prints every food whose description matches all the regexes (any case):
id | description | kcal, protein, fat, carbs per 100 g | portions (grams
of a cup, a slice, one item ...). Prefer plain, raw, unbranded foods
("Beans, black turtle, mature seeds, canned"), not low-sodium, branded
or cooked ones, unless that's what recipes mean (L-081).
"""
import csv
import os
import re
import sys

NUTRIENTS = {"1008": "kcal", "1003": "P", "1004": "F", "1005": "C"}


def main():
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    folder = sys.argv[1]
    pats = [re.compile(p, re.I) for p in sys.argv[2:]]

    def rows(name):
        with open(os.path.join(folder, name), encoding="utf-8") as f:
            yield from csv.DictReader(f)

    found = {r["fdc_id"]: r["description"] for r in rows("food.csv")
             if all(p.search(r["description"]) for p in pats)}
    macros, portions = {}, {}
    for r in rows("food_nutrient.csv"):
        k = NUTRIENTS.get(r["nutrient_id"])
        if k and r["fdc_id"] in found:
            macros.setdefault(r["fdc_id"], {})[k] = float(r["amount"])
    units = {r["id"]: r["name"] for r in rows("measure_unit.csv")}
    for r in rows("food_portion.csv"):
        if r["fdc_id"] in found:
            u = units.get(r["measure_unit_id"], "")
            portions.setdefault(r["fdc_id"], []).append("%s %s %s=%sg" % (
                r["amount"], "" if u == "undetermined" else u, r["modifier"],
                r["gram_weight"]))
    for fid, desc in found.items():
        n = macros.get(fid, {})
        print("%s | %s | %s kcal P%s F%s C%s | %s" % (
            fid, desc, n.get("kcal"), n.get("P"), n.get("F"), n.get("C"),
            "; ".join(portions.get(fid, [])[:6])))


if __name__ == "__main__":
    main()
