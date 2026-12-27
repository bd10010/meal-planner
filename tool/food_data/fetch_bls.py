"""Downloads the BLS series build.py needs: every bls(...) price in
foods.py, plus the two CPI series build.py brings older prices up with.

    python -I tool/food_data/fetch_bls.py <folder> [--dry-run]

Writes <folder>/bls_1.json, bls_2.json, ... (raw API answers, 25 series
each), for build.py --bls. Uses the public BLS API v2 without a key: up
to 25 series and 4 years per request, and about 25 requests a day, so run
it once, not in a loop. The BLS web site itself refuses scripts (403):
use only this API (L-027).
"""
import importlib.util
import json
import os
import sys
import time
import urllib.request

API = "https://api.bls.gov/publicAPI/v2/timeseries/data/"
CPI = ["CUUR0000SAF113", "CUUR0000SAF11"]  # see build.py


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    dry = "--dry-run" in sys.argv
    if len(args) != 1:
        sys.exit(__doc__)
    out = args[0]
    spec = importlib.util.spec_from_file_location("foods", os.path.join(
        os.path.dirname(os.path.abspath(__file__)), "foods.py"))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    series = sorted({f["price"][1] for f in m.FOODS
                     if f["price"][0] == "bls"}) + CPI
    year = time.gmtime().tm_year
    # The estimates are from 2025 and the ERS prices from 2023 (build.py):
    # their CPI years must be in the answer too.
    start = str(min(2023, year - 3))
    chunks = [series[i:i + 25] for i in range(0, len(series), 25)]
    for n, chunk in enumerate(chunks, 1):
        body = json.dumps({"seriesid": chunk, "startyear": start,
                           "endyear": str(year)}).encode()
        print("request %d: %d series, %s-%d" % (n, len(chunk), start, year))
        if dry:
            print("  " + " ".join(chunk))
            continue
        req = urllib.request.Request(API, data=body, headers={
            "Content-Type": "application/json",
            "User-Agent": "MealPlanner/1.0 (personal app; food price table)"})
        with urllib.request.urlopen(req, timeout=60) as r:
            data = r.read()
        d = json.loads(data)
        if d.get("status") != "REQUEST_SUCCEEDED":
            sys.exit("BLS said: %s" % d.get("message"))
        path = os.path.join(out, "bls_%d.json" % n)
        with open(path, "wb") as f:
            f.write(data)
        print("  wrote " + path)


if __name__ == "__main__":
    main()
