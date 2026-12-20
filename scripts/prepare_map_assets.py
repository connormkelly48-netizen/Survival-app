#!/usr/bin/env python3
"""Prepare public-domain Natural Earth vectors and open-font map assets for the APK."""
import json
import pathlib
import shutil
import subprocess
import tempfile
import urllib.request

root = pathlib.Path('assets/maps')
root.mkdir(parents=True, exist_ok=True)
base = 'https://raw.githubusercontent.com/nvkelso/natural-earth-vector/v5.1.2/geojson/'

def get_geo(source, output, properties):
    with urllib.request.urlopen(base + source + '.geojson', timeout=150) as response:
        data = json.load(response)
    if data['type'] != 'FeatureCollection' or len(data['features']) < 100:
        raise ValueError(f'Unexpected Natural Earth dataset: {source}')
    for feature in data['features']:
        old = feature.get('properties') or {}
        props = {k: old.get(v, old.get(v.lower())) for k, v in properties.items()}
        if 'name' in props:
            props['name'] = props['name'] or old.get('NAME') or old.get('name') or ''
        if 'rank' in props:
            props['rank'] = props['rank'] if isinstance(props['rank'], (int, float)) else 8
        feature['properties'] = props
    (root / output).write_text(json.dumps(data, separators=(',', ':'), ensure_ascii=False))
    print(output, len(data['features']), (root / output).stat().st_size)

get_geo('ne_10m_admin_0_countries', 'countries.geojson', {'name': 'ADMIN', 'rank': 'LABELRANK'})
get_geo('ne_10m_populated_places_simple', 'cities.geojson', {'name': 'NAME', 'rank': 'SCALERANK'})
get_geo('ne_10m_lakes', 'lakes.geojson', {})
with tempfile.TemporaryDirectory() as tmp:
    repo = pathlib.Path(tmp) / 'fonts-src'
    subprocess.run(['git', 'clone', '--depth', '1', '--filter=blob:none', '--sparse', 'https://github.com/protomaps/basemaps-assets.git', str(repo)], check=True)
    subprocess.run(['git', '-C', str(repo), 'sparse-checkout', 'set', 'fonts/Noto Sans Regular'], check=True)
    font = root / 'fonts' / 'Noto Sans Regular'
    font.mkdir(parents=True, exist_ok=True)
    for path in (repo / 'fonts' / 'Noto Sans Regular').glob('*.pbf'):
        shutil.copyfile(path, font / path.name)
    shutil.copyfile(repo / 'fonts' / 'OFL.txt', root / 'fonts' / 'OFL.txt')
    assert (font / '0-255.pbf').is_file(), 'No map glyphs found'
    (root / 'font-source.txt').write_text(subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True))
(root / 'NOTICE.txt').write_text('Natural Earth v5.1.2, public domain: https://www.naturalearthdata.com/about/terms-of-use/\nNoto Sans glyphs: Protomaps basemaps-assets, SIL OFL 1.1. See fonts/OFL.txt.\nOptional map archives: OpenStreetMap contributors, ODbL: https://www.openstreetmap.org/copyright\n')
