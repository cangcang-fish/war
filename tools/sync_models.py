"""Copy validated, user-supplied GLBs into Godot; never modify files in 模型交付."""
import argparse
import hashlib
import json
import re
import struct
import math
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
ART = ROOT / '模型交付'
GAME = ROOT / 'game'
MODELS = GAME / 'models'
META = GAME / 'data' / 'models.json'


def read(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def inspect(path, *, rigid=False):
    data = path.read_bytes()
    magic, version, total, size, kind = struct.unpack_from('<4sIII4s', data)
    if (magic, version, total, kind) != (b'glTF', 2, len(data), b'JSON'):
        raise ValueError('GLB incomplete')
    g = json.loads(data[20:20+size])
    clips = {a['name']:a for a in g.get('animations', [])}
    if not g.get('meshes') or set(('Move','Attack','Death')) - clips.keys():
        raise ValueError('requires mesh and Move/Attack/Death')
    if rigid:
        names = {node.get('name') for node in g['nodes']}
        if not {'Rig', 'body', 'head'} <= names or not g.get('images'):
            raise ValueError('missing creature parts or texture')
    elif not g.get('skins'):
        raise ValueError('requires skeleton')
    if any('uri' in obj and not obj['uri'].startswith('data:') for key in ('buffers','images') for obj in g.get(key, [])):
        raise ValueError('requires self-contained GLB')
    durations = {name:round(max(g['accessors'][s['input']]['max'][0] for s in clips[name]['samplers']),6)
                 for name in ('Move','Attack','Death')}
    if min(durations.values()) <= 0:
        raise ValueError('empty animation')
    hit = clips['Attack'].get('extras',{}).get('hitTimeSeconds')
    if not all(math.isfinite(x) for x in durations.values()): raise ValueError('invalid duration')
    if hit is not None and (not isinstance(hit,(float,int)) or not 0<hit<durations['Attack']):
        raise ValueError('invalid attack contact time')
    return data, durations, hit


def revision(rel):
    return max(map(int,re.findall(r'(?i)v(\d+)',rel)),default=1)


WEAPON_WAVES = {
    '武器试样_v8': ('revised.json', ('O84','O15','U84')),
    '武器试样_v9': ('anchors.json', ('O84','O15','U84')),
    '武器试样_v10': ('anchors.json', ('E11','U25','H84')),
    '武器试样_v11': ('anchors.json', ('H11','E12','E13','E14','E15')),
}


def discover():
    options = defaultdict(list)
    index = {}
    for path in sorted(ART.rglob('兵种索引.json')):
        try: entries=read(path)
        except (OSError, ValueError) as err:
            print(f'{path.name}: skipping unfinished index ({err})')
            continue
        if not isinstance(entries,list): continue
        for info in entries:
            if not isinstance(info,dict) or not isinstance(info.get('files'),dict): continue
            model=info['files'].get('model')
            if model and isinstance(model,str):
                index[(path.parent/model).resolve()]=info
    for path in sorted(ART.rglob('*.glb')):
        match = re.match(r'^([HOEU](?:[1-8][1-5]|K))(?:$|[_\s.-])',path.stem,re.I)
        entry=index.get(path.resolve(),{})
        if not match and not entry.get('id'): continue
        code = match[1].upper() if match else entry['id']
        if entry and code!=entry.get('id'): raise ValueError(f'Mismatched id in {path}')
        rel = path.relative_to(ART).as_posix()
        # Unreviewed weapon drafts may already be in 模型交付. Select the
        # approved wave for each rig, including the revised v11 shield.
        wave=path.parent.parent.name
        if wave in WEAPON_WAVES and code not in WEAPON_WAVES[wave][1]:
            continue
        if wave.startswith('武器试样_v') and wave not in WEAPON_WAVES:
            continue
        rev = revision(rel)
        # A published collection has priority over an older stand-alone preview.
        options[code].append(((rev, '全兵种' in rel, path.stat().st_mtime_ns),path))
    return options,index


def sync_air(staged, manifest, old):
    # Air rigs use grid units and a body origin. Ground model defaults (foot
    # origin, metre scale) must never be applied to a refreshed fleet.
    folder=ROOT/'docs/空军建模_v1'
    index=read(folder/'index.json') if (folder/'index.json').exists() else {}
    for unit in read(GAME/'data/profiles/campaign/air_v2.json'):
        code=unit['id']
        source=folder/code/f'{code}.glb'
        target=MODELS/f'{code}.glb'
        current=hashlib.sha256(target.read_bytes()).hexdigest() if target.exists() else ''
        if not source.exists() or code not in index:
            if not current or current!=old.get(code,{}).get('sha256') or 'high' not in old[code]:
                raise ValueError(f'{code}: missing air model or index')
            manifest[code]=old[code]
            continue
        meta=index[code]
        data,_,_=inspect(source)
        digest=hashlib.sha256(data).hexdigest()
        if digest!=meta['sha256'] or meta['id']!=code:
            raise ValueError(f'{code}: air model does not match index')
        gltf=json.loads(data[20:20+struct.unpack_from('<I',data,12)[0]])
        names={a['name'] for a in gltf['animations']}
        bones={gltf['nodes'][i]['name'] for i in gltf['skins'][0]['joints']}
        clips={name:c['seconds'] for name,c in meta['clips'].items()}
        required={'Idle','Move','Attack','Death','IdleLow','MoveLow','AttackLow','Ascend','Descend'}
        if code=='O94': required.update(('AttackHeavy','AttackHeavyLow'))
        if not required<=names or not required<=clips.keys() or not {'Socket_Release','Socket_Hit'}<=bones:
            raise ValueError(f'{code}: incomplete air rig')
        hit=meta['clips']['Attack']['releaseTime']
        if not 0<hit<clips['Attack'] or not 0<meta['low']<meta['high']:
            raise ValueError(f'{code}: invalid release or altitude')
        bounds=gltf['accessors'][gltf['meshes'][0]['primitives'][0]['attributes']['POSITION']]
        manifest[code]={'source':source.relative_to(ROOT).as_posix(),'sha256':digest,'name':meta['name'],
                        'hit':hit,'seconds':clips,'height':round(bounds['max'][1]-bounds['min'][1],6),
                        'scale':1.0,'yaw':90.0,'high':meta['high'],'low':meta['low'],'width':meta['width']}
        if current!=digest: staged.append((target,data))


def sync_neutrals(staged, manifest, old):
    # These rigs animate rigid parts. Their timebase and orientation come
    # from the delivered patch, never the humanoid skeleton defaults.
    folder = ART / '中立凶兽_v1'
    index = folder / 'manifest_patch.json'
    units = {u['id']: u for u in read(GAME / 'data/neutrals.json')['units']}
    patch = read(index) if index.is_file() else {}
    if index.is_file() and patch.keys() != units.keys():
        raise ValueError('Neutral manifest does not match the creature roster')
    for code, unit in units.items():
        target = MODELS / (code + '.glb')
        current = old.get(code, {})
        source = folder / 'models' / target.name
        record = patch.get(code)
        if not record or revision(current.get('source', '')) > revision(record['source']):
            if not current:
                continue  # Unregistered ids still use the procedural fallback.
            source, record = target, current
        data, clips, _ = inspect(source, rigid=True)
        if (hashlib.sha256(data).hexdigest() != record['sha256'] or record['name'] != unit['name']
                or clips != record['seconds'] or not 0 < record['hit'] < clips['Attack']
                or not 0 < record['scale'] <= 1 or not 0 < record['height'] <= 2
                or not math.isfinite(record['yaw'])):
            raise ValueError(f'{code}: neutral model does not match manifest')
        settings = source.with_suffix('.glb.import').read_bytes()
        if (f'source_file="res://models/{code}.glb"'.encode() not in settings
                or b'animation/fps=400' not in settings or b'"optimizer/enabled": false' not in settings):
            raise ValueError(f'{code}: missing neutral animation import settings')
        for out, payload in ((target, data), (target.with_suffix('.glb.import'), settings)):
            if not out.exists() or out.read_bytes() != payload:
                staged.append((out, payload))
        manifest[code] = record


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--check', action='store_true', help='audit without copying')
    args=parser.parse_args()
    choices, index=discover()
    overrides=read(GAME/'data/model_sources.json') if (GAME/'data/model_sources.json').exists() else {}
    old=read(META) if META.exists() else {}
    roster=read(GAME/'data/units.json')+read(GAME/'data/kings.json')
    unknown=set(overrides)-{v['id'] for v in roster}
    if unknown: raise ValueError('Unknown model ids: '+str(sorted(unknown)))
    staged=[]
    manifest={}
    counts=Counter()
    missing=[]
    for u in roster:
        code=u['id']
        candidates=sorted(choices[code],reverse=True)
        if code in overrides:
            path=(ART/overrides[code]['path']).resolve()
            if not path.is_relative_to(ART.resolve()):
                raise ValueError('override path outside 模型交付')
            candidates=[((999,True,0),path)]
        target=MODELS/f'{code}.glb'
        current=old.get(code,{})
        unchanged=target.exists() and current.get('sha256')==hashlib.sha256(target.read_bytes()).hexdigest()
        for rank,path in candidates:
            if unchanged and code not in overrides and rank[0]<revision(current.get('source','')):
                break
            try:
                data,clips,hit=inspect(path)
            except (KeyError, IndexError, TypeError, OSError, ValueError, struct.error) as err:
                if code in overrides: raise ValueError(f'Invalid override: {path}') from err
                print(f'{code} skipped {path.name}: {err}')
                continue
            source=path.relative_to(ART).as_posix()
            meta=index.get(path.resolve(),{})
            if not meta and unchanged and source==current.get('source'):
                meta={'heightMetres':current.get('height',1.95),'displayName':current.get('name',u['name'])}
            if hit is None:
                hit=meta.get('attackHitSeconds',clips['Attack']*.43)
            if not 0 < hit < clips['Attack']:
                raise ValueError(f'{code}: invalid attack time')
            digest=hashlib.sha256(data).hexdigest()
            rec={'source':source,'sha256':digest,'name':meta.get('displayName',u['name']),
                 'hit':round(hit,6),'seconds':clips,'height':meta.get('heightMetres',1.95),
                 'scale':overrides.get(code,{}).get('scale',meta.get('scale',0.093)),
                 'yaw':overrides.get(code,{}).get('yaw',meta.get('yaw',19 if code[:2]=='H8' else 0))}
            if not 0<rec['scale']<=100 or not 0<rec['height']<=1000 or not math.isfinite(rec['yaw']):
                raise ValueError(f'{code}: invalid dimensions or orientation')
            wave=WEAPON_WAVES.get(path.parent.parent.name)
            if wave:
                rec['pins']=read(path.parent.parent/wave[0])[code]
            manifest[code]=rec
            counts[rank[0]]+=1
            if not target.exists() or hashlib.sha256(target.read_bytes()).hexdigest()!=digest:
                staged.append((target,data))
            break
        else:
            if unchanged:
                manifest[code]=old[code]
                counts[revision(current.get('source',''))]+=1
                print(f'{code}: keeping last verified version')
            else:
                if code in old and target.exists():
                    raise ValueError(f'{code}: local file changed and no valid source available')
                missing.append(code)
    sync_air(staged,manifest,old)
    sync_neutrals(staged,manifest,old)
    print(f'GLBs: {len(manifest)}, by version: {sorted(counts.items())}, changed: {len(staged)}, without dedicated GLB: {missing}')
    if args.check:
        raise SystemExit(int(bool(staged) or old!=manifest))
    MODELS.mkdir(exist_ok=True)
    for target,data in staged:
        temp=target.with_suffix('.glb.tmp')
        temp.write_bytes(data)
        temp.replace(target)
    if manifest!=old:
        tmp=META.with_suffix('.json.tmp')
        tmp.write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
        tmp.replace(META)
    print('Run Godot --headless --path game --import after a change.')


if __name__=='__main__':
    main()
