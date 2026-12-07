"""Download the training files of the 2021 Amazon Last Mile Routing Research Challenge.

Public S3 bucket, no AWS account needed. Licence: CC BY-NC 4.0.
We skip travel_times.json (the largest file) because the SQL analysis does not need it.

Usage:  python -m src.download          (list files and download)
        python -m src.download --list   (list only)
"""
import sys
import urllib.request
import xml.etree.ElementTree as ET
from pathlib import Path

BUCKET = "https://amazon-last-mile-challenges.s3.us-west-2.amazonaws.com"
PREFIX = "almrrc2021/almrrc2021-data-training/model_build_inputs/"
WANTED = ["route_data.json", "package_data.json", "actual_sequences.json"]
RAW = Path(__file__).resolve().parents[1] / "data" / "raw"
NS = {"s3": "http://s3.amazonaws.com/doc/2006-03-01/"}


def list_files():
    url = f"{BUCKET}/?list-type=2&prefix={PREFIX}"
    with urllib.request.urlopen(url, timeout=60) as r:
        root = ET.fromstring(r.read())
    files = {}
    for item in root.findall("s3:Contents", NS):
        key = item.find("s3:Key", NS).text
        size = int(item.find("s3:Size", NS).text)
        files[key] = size
        print(f"{size / 1e6:10.1f} MB  {key}")
    return files


def download(key, size):
    out = RAW / Path(key).name
    if out.exists() and out.stat().st_size == size:
        print(f"Already have {out.name}")
        return
    print(f"Downloading {out.name} ({size / 1e6:.0f} MB) ...")
    with urllib.request.urlopen(f"{BUCKET}/{key}", timeout=120) as r, open(out, "wb") as f:
        done = 0
        while chunk := r.read(1 << 20):
            f.write(chunk)
            done += len(chunk)
            print(f"\r  {done / size:6.1%}", end="")
    print()


if __name__ == "__main__":
    RAW.mkdir(parents=True, exist_ok=True)
    files = list_files()
    if "--list" in sys.argv:
        sys.exit()
    for name in WANTED:
        key = PREFIX + name
        if key not in files:
            sys.exit(f"Not found: {key}. Check the listing above and update PREFIX.")
        download(key, files[key])
    print("Done.")
