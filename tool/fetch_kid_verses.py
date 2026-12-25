"""Downloads the verses the children's tales end with, recited by Mishary
Alafasy, into assets/kid_verses so the kids' section plays them offline.

Run by CI before every build. The index lists the absolute verse numbers that
were saved; the app streams any verse missing from it.
"""
import json
import pathlib
import shutil
import subprocess
import sys
import time
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets' / 'kid_verses'
URL = 'https://cdn.islamic.network/quran/audio/64/ar.alafasy/{}.mp3'


def _shrink(path: pathlib.Path) -> None:
    """Re-encodes a verse as mono 48 kbps: a recited voice keeps its clarity
    and the bundle stays small enough for older phones."""
    if shutil.which('ffmpeg') is None:
        return
    smaller = path.with_suffix('.tmp.mp3')
    done = subprocess.run(
        ['ffmpeg', '-y', '-loglevel', 'error', '-i', str(path), '-ac', '1', '-b:a', '48k', str(smaller)],
        check=False,
    )
    if done.returncode == 0 and smaller.exists() and smaller.stat().st_size > 1000:
        smaller.replace(path)
    else:
        smaller.unlink(missing_ok=True)


def main() -> int:
    quran = json.loads((ROOT / 'assets/content/quran.json').read_text(encoding='utf-8'))
    offsets, total = [], 0
    for surah in quran['surahs']:
        offsets.append(total)
        total += len(surah['ayahs'])
    tales = json.loads((ROOT / 'assets/content/kid_tales.json').read_text(encoding='utf-8'))
    tales = tales if isinstance(tales, list) else list(tales.values())
    wanted = set()
    for tale in tales:
        verses = tale.get('verses')
        if verses:
            surah, first, last = verses[:3]
            wanted.update(offsets[surah - 1] + a for a in range(first, last + 1))
    OUT.mkdir(parents=True, exist_ok=True)
    saved = []
    for number in sorted(wanted):
        target = OUT / f'{number}.mp3'
        if not target.exists():
            for attempt in range(3):
                try:
                    with urllib.request.urlopen(URL.format(number), timeout=30) as response:
                        data = response.read()
                    if len(data) < 1000:
                        raise ValueError('too small')
                    target.write_bytes(data)
                    _shrink(target)
                    break
                except Exception as error:  # noqa: BLE001 - a verse left out is streamed instead
                    print(f'verse {number}: {error}', file=sys.stderr)
                    time.sleep(2 * (attempt + 1))
        if target.exists():
            saved.append(number)
    (OUT / 'index.json').write_text(json.dumps(saved), encoding='utf-8')
    print(f'{len(saved)} of {len(wanted)} verses saved')
    return 0


if __name__ == '__main__':
    sys.exit(main())
