#!/usr/bin/env python3
"""Build a small offline ARK walking graph from a local OpenStreetMap XML extract."""
import argparse
import json
import xml.etree.ElementTree as ET
from pathlib import Path

ALLOWED = {'footway','path','pedestrian','steps','living_street','residential','service','track','unclassified','tertiary','secondary','primary','cycleway'}
BLOCKED = {'no','private','customers','permit','destination'}
def build(source, destination):
    coords, used, edges, barriers = {}, {}, set(), set()
    points = []
    for _, element in ET.iterparse(source, events=('end',)):
        if element.tag == 'node':
            ident = element.attrib['id']
            coords[ident] = [float(element.attrib['lat']), float(element.attrib['lon'])]
            tags = {t.attrib['k']:t.attrib['v'] for t in element.findall('tag')}
            if tags.get('barrier') and tags.get('barrier') not in {'bollard','cycle_barrier','entrance','stile','kissing_gate'} and tags.get('foot') not in {'yes','designated','permissive'}:
                barriers.add(ident)
            element.clear()
        elif element.tag == 'way':
            tags = {t.attrib['k']:t.attrib['v'] for t in element.findall('tag')}
            foot = tags.get('foot')
            if tags.get('highway') in ALLOWED and foot not in BLOCKED and (tags.get('access') not in BLOCKED or foot in {'yes','designated','permissive'}) and (tags.get('highway')!='cycleway' or foot in {'yes','designated','permissive'}) and not any(k in tags for k in ('access:conditional','foot:conditional')):
                refs = [n.attrib['ref'] for n in element.findall('nd')]
                for a,b in zip(refs,refs[1:]):
                    if a==b or a not in coords or b not in coords or a in barriers or b in barriers: continue
                    for n in (a,b):
                        if n not in used: used[n]=len(points);points.append(coords[n])
                    if tags.get('oneway:foot')!='-1': edges.add((used[a],used[b]))
                    if tags.get('oneway:foot') not in {'yes','1','true'}: edges.add((used[b],used[a]))
            element.clear()
        elif element.tag == 'relation': element.clear()
    if not points or len(points)>300000: raise ValueError('Choose a smaller extract containing 1–300,000 connected nodes.')
    result={'format':'ark-walk-v1','attribution':'© OpenStreetMap contributors (ODbL)','nodes':points,'edges':sorted(edges)}
    Path(destination).write_text(json.dumps(result,separators=(',',':')))
    if Path(destination).stat().st_size>25*1024*1024: raise ValueError('Graph exceeds 25 MB; choose a smaller area.')
    print(f'{len(points)} nodes, {len(edges)} directed edges')
if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source',help='Local .osm XML extract (nodes before ways)')
    parser.add_argument('destination',help='Output .json path')
    args=parser.parse_args()
    build(args.source,args.destination)
