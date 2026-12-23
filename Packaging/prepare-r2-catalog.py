#!/usr/bin/env python3
"""Prepare small JPEG previews and a checked R2 manifest from local original assets."""
import argparse, hashlib, json, subprocess, uuid
from pathlib import Path
from PIL import Image

p = argparse.ArgumentParser(description=__doc__)
p.add_argument('--assets-folder', type=Path, required=True)
p.add_argument('--output', type=Path, required=True)
p.add_argument('--metadata', type=Path, default=Path(__file__).resolve().parents[1] / 'Sources/Aether/Resources/catalog.json')
a = p.parse_args()
a.output.mkdir(parents=True, exist_ok=True)
manifest = json.loads(a.metadata.read_text())
from urllib.parse import urlparse, unquote
if any('clean' in item.get('remoteAsset', {}) for item in manifest['wallpapers']):
    raise SystemExit('This catalog has watermarked public copies. Publish through the Observatory; this script would describe the originals as public files.')
for item in manifest['wallpapers']:
    tags = item.get('tags', [])
    if (not isinstance(tags, list) or not 1 <= len(tags) <= 5
            or not all(isinstance(t, str) and t.strip() == t and 1 <= len(t) <= 40 for t in tags)
            or len({t.casefold() for t in tags}) != len(tags)):
        raise SystemExit(f"{item.get('title', 'Wallpaper')}: provide 1–5 distinct tags before publishing")
for item in manifest['wallpapers']:
    remote = item['remoteAsset']
    url = remote['url']; name = Path(unquote(urlparse(url).path)).name
    source = a.assets_folder / name
    if item['kind'] == 'Animated':
        probe = json.loads(subprocess.check_output(['ffprobe', '-v', 'error', '-show_streams', '-of', 'json', str(source)]))
        stream = next(s for s in probe['streams'] if s['codec_type'] == 'video')
        width, height = stream['width'], stream['height']
        poster = a.output / (source.stem + '-poster.png')
        subprocess.run(['ffmpeg', '-y', '-v', 'error', '-ss', '0.25', '-i', str(source), '-frames:v', '1', str(poster)], check=True)
        image = Image.open(poster).convert('RGB'); poster.unlink()
    else:
        image = Image.open(source).convert('RGB'); width, height = image.size
    thumbnail = name.split('.')[0] + '-preview.jpg'
    image.thumbnail((1280, 800)); image.save(a.output / thumbnail, quality=86, optimize=True)
    remote.update(thumbnailURL=url.rsplit('/', 1)[0] + '/' + thumbnail, byteCount=source.stat().st_size)
    with source.open('rb') as f: remote['sha256'] = hashlib.file_digest(f, 'sha256').hexdigest()
    item['variants'] = [dict(id=str(uuid.uuid5(uuid.NAMESPACE_URL, url + '-original')).upper(), pixelWidth=width, pixelHeight=height, label=f'{width} × {height}')]
    item.pop('sourceURL', None); item.pop('previewResource', None); item['contentOrigin'] = 'catalog'
manifest['version'] = 3
(a.output / 'catalog.json').write_text(json.dumps(manifest, indent=2) + '\n')
print(f"Prepared {len(manifest['wallpapers'])} catalog entries. Upload previews first, catalog.json last.")

