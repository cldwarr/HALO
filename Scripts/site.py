#!/usr/bin/env python3
"""Собрать локальный сайт из проверенного образа и тега Git."""
import hashlib
import json
from pathlib import Path
import re
import shutil
import subprocess as sp
import tempfile

root = Path(__file__).resolve().parents[1]
def run(*cmd):
    return sp.check_output(cmd,cwd=root,text=True).strip()

project = "HALO.xcodeproj/project.pbxproj"
version = re.search(r'MARKETING_VERSION = ([\d.]+);',(root/project).read_text())[1]
tag = 'v'+version
commit = run('git','rev-parse','--verify',tag+'^{commit}')
if 'MARKETING_VERSION = '+version+';' not in run('git','show',tag+':'+project):
    raise SystemExit('Версия исходников не совпадает с тегом')
build = root/'build'
image = build/('HALO-'+version+'.dmg')
run('hdiutil','verify',str(image))
digest = hashlib.sha256(image.read_bytes()).hexdigest()
origin = run('git','remote','get-url','origin') if 'origin' in run('git','remote').splitlines() else ''
match = re.fullmatch(r'(?:git@github\.com:|https://github\.com/)([\w.-]+/[\w.-]+?)(?:\.git)?/?',origin)
repo = 'https://github.com/'+match[1] if match else ''
with tempfile.TemporaryDirectory(dir=build) as temp:
    site = Path(temp)/'site'
    shutil.copytree(root/'Website',site,ignore=shutil.ignore_patterns('.DS_Store'))
    shutil.copyfile(image,site/image.name)
    source = f'HALO-{version}-source.zip'
    run('git','archive','--format=zip','--prefix=HALO-'+version+'/', '-o',str(site/source),commit,'HALO','HALO.xcodeproj','Package.swift','UpdateInfo.plist','Tests','Scripts','Artwork','README.md','CHANGELOG.md','ARCHITECTURE.md','PERFORMANCE.md','DESIGN.md')
    data = dict(version=version,commit=commit,source=source,repo=repo,sha=digest,bytes=image.stat().st_size)
    html = (site/'index.html').read_text()
    html = html.replace('{{version}}',version).replace('{{size}}',f'{image.stat().st_size/1048576:.1f}'.replace('.',',')).replace('{{release}}',json.dumps(data)).replace('{{source}}',source)
    (site/'index.html').write_text(html)
    target = build/'site'
    if target.exists():
        if not (target/'.halo-site').exists(): raise SystemExit('Каталог build/site занят')
        shutil.rmtree(target)
    (site/'.halo-site').touch()
    site.rename(target)
    print(target/'index.html')
