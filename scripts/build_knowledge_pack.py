#!/usr/bin/env python3
"""Convert locally extracted English Wikipedia JSONL or licensed text into ARK packs."""
import argparse
import json
from pathlib import Path
import re
import sys
from urllib.parse import urlparse

MAX_BYTES=64*1024*1024
MAX_ARTICLES=20000
MAX_BODY=250000

def encode(record):
    return (json.dumps(record,ensure_ascii=False,separators=(',',':'))+'\n').encode('utf-8')

def validate(path):
    if not 0<path.stat().st_size<=MAX_BYTES:
        raise ValueError(f'{path}: invalid size')
    with path.open(encoding='utf-8') as f:
        h=json.loads(next(f))
        if h.get('format')!='ark-knowledge-v1' or not re.fullmatch(r'[a-z0-9][a-z0-9._-]{0,79}',h.get('id','')):
            raise ValueError('Invalid pack header')
        limits={'title':180,'description':1000,'license':250}
        for key,limit in limits.items():
            if not isinstance(h.get(key),str) or not 0<len(h[key].strip())<=limit:raise ValueError(f'Invalid {key}')
        count=0
        for line in f:
            if not line.strip():continue
            if len(line)>1200000:raise ValueError('Line too long')
            a=json.loads(line)
            for key,limit in {'title':240,'category':80,'body':MAX_BODY,'source':240,'url':1500,'license':250,'author':240,'revision':80}.items():
                if not isinstance(a.get(key),str) or not 0<len(a[key].strip())<=limit:raise ValueError(f'Invalid {key}')
            u=urlparse(a['url'])
            if u.scheme!='https' or not u.hostname:raise ValueError('Invalid source URL')
            count+=1
        if not 0<count<=MAX_ARTICLES:raise ValueError('Invalid article count')
        return count

def split_body(text):
    while text:
        if len(text)<=MAX_BODY:
            yield text;return
        pos=text.rfind('\n',0,MAX_BODY)
        if pos<MAX_BODY//2:pos=MAX_BODY
        yield text[:pos];text=text[pos:].lstrip()

def wiki_articles(source,edition):
    files=sorted(p for p in source.rglob('*') if p.is_file()) if source.is_dir() else [source]
    for path in files:
        with path.open(encoding='utf-8') as stream:
            for line in stream:
                if not line.strip():continue
                doc=json.loads(line)
                title=str(doc['title']).strip()
                body=str(doc['text']).strip()
                ident=str(doc['id'])
                if not title or not body or not ident.isdigit():continue
                chunks=list(split_body(body))
                for i,chunk in enumerate(chunks,1):
                    yield dict(title=title[:205]+(f' (part {i}/{len(chunks)})' if len(chunks)>1 else ''),category='Encyclopedia',body=chunk,source='English Wikipedia — text extract',url='https://en.wikipedia.org/?curid='+ident,license='CC BY-SA 4.0 — https://creativecommons.org/licenses/by-sa/4.0/',author='Wikipedia contributors; see linked article history',revision=edition)
def create(source,out,edition,prefix):
    if not re.fullmatch(r'[a-z0-9][a-z0-9._-]{0,55}',prefix) or prefix.startswith('ark-'):raise ValueError('Choose a non-reserved lowercase pack prefix.')
    if not edition.strip() or len(edition)>80:raise ValueError('Provide the source dump edition date (max 80 chars).')
    out.mkdir(parents=True,exist_ok=True)
    stream=None
    index=count=size=0
    file=None
    def close():
        nonlocal stream
        if stream is not None:
            stream.close();stream=None
            print(f'{file}: {validate(file)} articles')
    try:
        for article in wiki_articles(source,edition):
            payload=encode(article)
            if stream is None or count>=MAX_ARTICLES or size+len(payload)>MAX_BYTES:
                close()
                index+=1;count=0
                packid=f'{prefix}-{index:04d}'
                file=out/(packid+'.arkpack')
                header=encode(dict(format='ark-knowledge-v1',id=packid,title=f'English Wikipedia {edition} — part {index}',description='Text-only extraction. Original article links identify contributing authors; formatting and images omitted.',license='CC BY-SA 4.0'))
                stream=file.open('xb');stream.write(header);size=len(header)
            stream.write(payload);size+=len(payload);count+=1
        close()
    finally:
        if stream is not None:stream.close()
    if not index:raise ValueError('No valid Wikipedia records found.')
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest='command',required=True)
    check=sub.add_parser('validate');check.add_argument('paths',nargs='+',type=Path)
    wiki=sub.add_parser('wikipedia');wiki.add_argument('source',type=Path);wiki.add_argument('output',type=Path);wiki.add_argument('--edition',required=True);wiki.add_argument('--prefix',default='wiki-en')
    a=parser.parse_args()
    if a.command=='validate':
        for p in a.paths:print(f'{p}: {validate(p)} articles')
    else:create(a.source,a.output,a.edition,a.prefix)
if __name__=='__main__':
    try:main()
    except Exception as e:sys.exit(str(e))
