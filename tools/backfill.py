"""One-time: fills in past prices from TCGCSV's daily archive.
   python tools/backfill.py WORK_FOLDER     (needs py7zr; safe to stop and restart)
Writes history_start.bin.gz, which bin/build.dart continues from."""
import collections, datetime, gzip, json, os, struct, subprocess, sys, time
import py7zr

work = sys.argv[1]
here = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
source = json.load(open(f'{here}/out/price_source.json', encoding='utf-8'))
want = collections.defaultdict(list)
for key, (product, kind) in source.items():
    want[(product, kind)].append(key)
last = datetime.date.fromisoformat(open(f'{here}/cache/updated.txt').read()[:10])
first = datetime.date(2024, 3, 1)
epoch = datetime.date(1970, 1, 1)
days, seen, d = [], set(), first
while d <= last:   # the same rule as daysToKeep in lib/history.dart
    age = (last - d).days
    bucket = d.isoformat() if age <= 31 else f'w{(d - epoch).days // 7}' if age <= 190 else d.isoformat()[:7]
    if bucket not in seen:
        seen.add(bucket); days.append(d.isoformat())
    d += datetime.timedelta(1)
print(len(days), 'days', flush=True)

limited = []

def day_prices(day):
    saved = f'{work}/{day}.json.gz'
    if os.path.exists(saved):
        return json.load(gzip.open(saved))
    url = f'https://tcgcsv.com/archive/tcgplayer/prices-{day}.ppmd.7z'
    part = f'{work}/day.7z'
    if '--saved-only' in sys.argv or limited:
        raise RuntimeError('not downloaded')
    done = subprocess.run(['curl', '-4', '-sSf', '-m', '90', '-A', 'SleeveKitCollector/1.0', '-o', part, '-w', '%{http_code}', url], capture_output=True, text=True)
    if done.stdout == '429':   # Too many requests: stop asking until another day.
        limited.append(day)
    done.check_returncode()
    found = {}
    out = f'{work}/open'
    with py7zr.SevenZipFile(part) as z:
        names = [n for n in z.getnames() if n.split('/')[1:2] in (['3'], ['85']) and n.endswith('/prices')]
        z.extract(path=out, targets=names)
    for n in names:
        for p in json.load(open(f'{out}/{n}', encoding='utf-8'))['results']:
            m = p['marketPrice']
            if m:
                for key in want.get((p['productId'], p['subTypeName']), ()):
                    found[key] = round(m * 100)
        os.remove(f'{out}/{n}')
    json.dump(found, gzip.open(saved, 'wt'))
    time.sleep(20)
    return found

table, kept = {}, []
for i, day in enumerate(days):
    try:
        prices = day_prices(day)
    except Exception as e:
        print('SKIPPED', day, repr(e)[:120], flush=True); continue
    print(i + 1, day, len(prices), flush=True)
    if len(prices) < 5000: continue
    for key, v in prices.items():
        table.setdefault(key, {})[len(kept)] = v
    kept.append(day)

def number(n):
    n = n << 1 if n >= 0 else (-n << 1) - 1
    b = bytearray()
    while n > 127: b.append(n & 127 | 128); n >>= 7
    b.append(n)
    return b

head = json.dumps({'dates': kept}).encode()
out = bytearray(b'SKH1' + struct.pack('<I', len(head)) + head)
for key in sorted(table):
    name = key.encode(); out += struct.pack('<H', len(name)) + name; before = 0
    for i in range(len(kept)):
        v = table[key].get(i, 0); out += number(v - before); before = v
packed = gzip.compress(bytes(out), 9)
open(f'{here}/history_start.bin.gz', 'wb').write(packed)
print('DONE', len(kept), 'days', len(table), 'prices', len(packed), 'bytes', flush=True)
