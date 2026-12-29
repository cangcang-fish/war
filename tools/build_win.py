"""Stage and export an offline Windows x64 distribution without running simulations."""
import argparse
import datetime as dt
import hashlib
import json
import os
import re
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import zipfile
from run_balance import ROOT, GAME, load


VERSION='4.4.1.stable'
RELEASE='军团征战'
BUILD=ROOT/'.work/windows'
DIST=ROOT/'发行'
KEEP_RELEASES=3
FLAGS=(subprocess.CREATE_NO_WINDOW | subprocess.BELOW_NORMAL_PRIORITY_CLASS) if sys.platform=='win32' else 0


def digest(path):
    with path.open('rb') as stream:
        return hashlib.file_digest(stream,'sha256').hexdigest()


def templates(source):
    destination=BUILD/'appdata/Godot/export_templates'/VERSION
    destination.mkdir(parents=True,exist_ok=True)
    if (destination/'windows_release_x86_64.exe').exists() and not source:
        return
    library=Path(os.environ['APPDATA'])/'Godot/export_templates'/VERSION
    if not source and (library/'windows_release_x86_64.exe').is_file():
        for file in library.glob('windows_*_x86_64*.exe'):
            shutil.copy2(file,destination/file.name)
        return
    bundle=Path(source) if source else Path(tempfile.gettempdir())/'survivor-templates.tpz'
    if not bundle.is_file():
        raise FileNotFoundError('Provide a Godot 4.4.1 .tpz with --templates, or install its export templates locally.')
    with zipfile.ZipFile(bundle) as archive:
        if archive.read('templates/version.txt').decode().strip()!=VERSION: raise ValueError('Different engine version')
        for name in ['version.txt','windows_release_x86_64.exe','windows_release_x86_64_console.exe',
                     'windows_debug_x86_64.exe','windows_debug_x86_64_console.exe']:
            tmp=destination/(name+'.part')
            with archive.open('templates/'+name) as src, tmp.open('wb') as dst:
                shutil.copyfileobj(src,dst,1<<20)
            tmp.replace(destination/name)


def call(exe,args,folder,name,workspace,need='',allow_preview=False):
    logs=workspace/'logs'
    logs.mkdir(exist_ok=True)
    log=logs/(name+'.log')
    # Redirect the complete user profile during QA. No personal save is loaded.
    env={**os.environ,'APPDATA':str(BUILD/'appdata')}
    cmd=[str(exe),'--headless','--log-file',str(log),*map(str,args)]
    with (logs/(name+'.stdout')).open('wb') as f:
        code=subprocess.call(cmd,cwd=folder,env=env,stdout=f,stderr=subprocess.STDOUT,
                             creationflags=FLAGS,timeout=1200)
    txt=log.read_text(encoding='utf-8',errors='replace') if log.exists() else ''
    lines=txt.splitlines()
    issues=[]
    for i,line in enumerate(lines):
        if line.startswith('SCRIPT ERROR:') or line.startswith('ERROR:'):
            if 'Failed to read the root certificate store' in line: continue
            if allow_preview and i+1<len(lines) and 'texture_2d_get' in lines[i+1]: continue
            issues.append(line)
    if code or need not in txt or issues:
        raise RuntimeError(f'{name} code {code}, check {log}\n{issues[:4]}\n'+txt[-600:])
    print(name,'OK',next((x for x in lines if need and need in x),''),flush=True)


def stage(project,profile,demo_name=None,card_ids=None,version=None):
    # The dusk battlefield contains the stage GLB and its embedded texture import.
    if not (GAME/'art/dusk/OldRoad.glb').is_file(): raise ValueError('Missing battlefield')
    shutil.copytree(GAME/'art/dusk',project/'art/dusk')
    shutil.copytree(GAME/'art/landmarks',project/'art/landmarks')
    shutil.copytree(GAME/'core',project/'core')
    # Pin delivered faces when the art directory is being updated concurrently.
    ignore=shutil.ignore_patterns('cards') if card_ids is not None else None
    shutil.copytree(GAME/'view',project/'view',ignore=ignore)
    if card_ids is not None:
        cards=project/'view/cards'
        cards.mkdir()
        for code in {'back',*card_ids}:
            if not code.isalnum(): raise ValueError(code)
            shutil.copy2(GAME/'view/cards'/(code+'.png'),cards/(code+'.png'))
    for key in ['main.gd','main.gd.uid','main.tscn','project.godot','export_presets.cfg']:
        if (GAME/key).is_file(): shutil.copy2(GAME/key,project/key)
    if demo_name:
        settings=project/'project.godot'
        original=settings.read_text(encoding='utf-8')
        isolated=original.replace('config/name="军团征战"',f'config/name="{demo_name}"')
        if isolated==original or 'config/use_custom_user_dir=true' in original:
            raise ValueError('Cannot isolate Demo saves')
        settings.write_text(isolated,encoding='utf-8')
    if version:
        settings=project/'project.godot'
        text=settings.read_text(encoding='utf-8')
        label=f'[application]\nconfig/release_label="{RELEASE}_v{version}"'
        settings.write_text(text.replace('[application]',label),encoding='utf-8')
    preset=project/'export_presets.cfg'
    cfg=preset.read_text(encoding='utf-8')
    # The staging tree already contains only the release profile and original.
    cfg='\n'.join('exclude_filter=""' if x.startswith('exclude_filter=') else x for x in cfg.splitlines())
    preset.write_text(cfg+'\n',encoding='utf-8')
    data=project/'data'
    (data/'profiles').mkdir(parents=True)
    shutil.copytree(GAME/'data/profiles/campaign',data/'profiles/campaign')
    (data/'baseline').mkdir()
    shutil.copytree(GAME/'data/maps',data/'maps')
    shutil.copy2(GAME/'data/neutrals.json',data/'neutrals.json')
    shutil.copy2(GAME/'data/combat_v2.json',data/'combat_v2.json')
    for name in ('units','kings','battle','world'):
        for folder in ('','baseline'):
            key=Path(folder)/(name+'.json')
            shutil.copy2(GAME/'data'/key,data/key)
    for p in {profile,'original'}:
        shutil.copy2(GAME/'data/profiles'/(p+'.json'),data/'profiles'/(p+'.json'))
    (data/'active.json').write_text(json.dumps({'profile':profile}),encoding='utf-8')
    shutil.copy2(GAME/'data/models.json',data/'models.json')
    models=project/'models'
    models.mkdir()
    manifest=load(data/'models.json')
    for code,entry in manifest.items():
        if not code.isalnum(): raise ValueError(code)
        model=GAME/'models'/(code+'.glb')
        if digest(model)!=entry['sha256']: raise ValueError('Stale '+str(model))
        shutil.copy2(model,models/model.name)
        settings=model.with_suffix('.glb.import')
        if settings.exists(): shutil.copy2(settings,models/settings.name)


def release_files(folder,archive):
    """Recognize only flat, complete exports made by this builder."""
    if not folder.is_dir() or not archive.is_file(): return []
    if folder.resolve()!=folder or archive.resolve()!=archive: return []
    files=sorted(folder.iterdir())
    names={f.name for f in files}
    stem=folder.name if re.fullmatch(RELEASE+r'_v\d{2,}\.\d{2,}',folder.name) else RELEASE
    required={stem+'.exe',stem+'.pck','SHA256.txt','Godot-LICENSE.txt'}
    if not required<=names or names-required-{'Demo版本.txt','试玩说明.txt'}: return []
    if any(not f.is_file() or f.resolve()!=f for f in files): return []
    with zipfile.ZipFile(archive) as z:
        if sorted(z.namelist())!=[stem+'/'+f.name for f in files]: return []
        manifest=''
        for f in files:
            value=digest(f)
            with z.open(stem+'/'+f.name) as stream:
                if hashlib.file_digest(stream,'sha256').hexdigest()!=value: return []
            if f.name!='SHA256.txt': manifest+=value+'  '+f.name+'\n'
    return files if (folder/'SHA256.txt').read_text(encoding='utf-8-sig')==manifest else []


def prune_releases(latest):
    # A matching directory and ZIP are one version. Leave modified exports,
    # unrelated files, junctions and unfinished builds alone.
    older=[p for p in DIST.glob('*.zip') if p!=latest and (DIST/p.stem).is_dir()]
    keep=KEEP_RELEASES-1
    for archive in sorted(older,key=lambda f:f.stat().st_mtime_ns,reverse=True):
        folder=DIST/archive.stem
        try:
            files=release_files(folder,archive)
            if not files:
                print('Preserved unrecognized or edited release',folder)
                continue
            if keep:
                keep-=1
                continue
            for f in files: f.unlink()
            folder.rmdir()
            archive.unlink()
            print('Removed earlier release',folder.name)
        except (OSError,ValueError,zipfile.BadZipFile) as exc:
            print('Could not clean release',folder,exc)


def publish(out,folder):
    dest=DIST/folder
    archive=DIST/(folder+'.zip')
    DIST.mkdir(exist_ok=True)
    if DIST.resolve()!=DIST or dest.parent!=DIST or dest.resolve()!=dest:
        raise ValueError('Invalid release path')
    if dest.exists() or archive.exists(): raise FileExistsError(dest)
    shutil.copytree(out,dest)
    with zipfile.ZipFile(archive,'x',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for f in sorted(dest.iterdir()): z.write(f,out.name+'/'+f.name)
    if not release_files(dest,archive) or digest(dest/'SHA256.txt')!=digest(out/'SHA256.txt'):
        raise IOError('Release verification failed')
    print('Local release',dest,'archive',archive,archive.stat().st_size,flush=True)
    prune_releases(archive)


def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--godot')
    ap.add_argument('--templates')
    ap.add_argument('--profile',help='Override for QA or an isolated Demo. Final builds use the active profile.')
    ap.add_argument('--demo',action='store_true',help='Separate the playtest from the main campaign save.')
    ap.add_argument('--card-ids',nargs='+',help='Include only these completed card faces and the shared back.')
    ap.add_argument('--publish',action='store_true',help='Publish locally and keep the three newest verified releases. No upload.')
    ap.add_argument('--name',help='Local folder name, optionally including a version.')
    ap.add_argument('--version',help='Numbered release such as 05.17.')
    opts=ap.parse_args()
    if opts.version and (opts.name or not re.fullmatch(r'[0-9]{2,}\.[0-9]{2,}',opts.version)):
        ap.error('Use --version 05.17 without --name.')
    if opts.publish and not opts.version:
        ap.error('Published versions require --version, for example 05.17.')
    active=load(GAME/'data/active.json')['profile']
    profile=opts.profile or active
    if not profile.isidentifier(): raise ValueError(profile)
    if opts.publish and not opts.demo and profile!=active: raise ValueError('Publish only the active profile')
    folder=opts.name or f'{RELEASE}_{dt.datetime.now():%Y%m%d_%H%M%S}'
    if opts.version: folder=f'{RELEASE}_v{opts.version}'
    elif opts.demo and 'demo' not in folder.lower(): folder+='_Demo'
    if any(c not in '._- ' and not c.isalnum() for c in folder) or '..' in folder or folder in ('','.'):
        raise ValueError('Invalid build label')
    editor=Path(opts.godot).resolve() if opts.godot else next((ROOT/'.work/godot441').glob('*console.exe'))
    BUILD.mkdir(parents=True,exist_ok=True)
    templates(opts.templates)
    workspace=Path(tempfile.mkdtemp(prefix='pack_',dir=BUILD))
    project=workspace/'project'
    project.mkdir()
    print('Staging',workspace,profile,flush=True)
    demo_name=folder.replace('_',' ') if opts.demo else None
    if folder=='军团征战_Demo01' and opts.demo: demo_name='军团征战 Demo'
    if opts.demo and folder.startswith('军团征战_Demo05_'): demo_name='军团征战 Demo05'
    if opts.demo and opts.version: demo_name=RELEASE+' Demo'+opts.version.split('.')[0]
    stage(project,profile,demo_name,opts.card_ids,opts.version)
    stem=folder if opts.version else RELEASE
    out=workspace/stem
    out.mkdir()
    exe=out/(stem+'.exe')
    pck=exe.with_suffix('.pck')
    call(editor,['--path',project,'--import'],project,'import',workspace,allow_preview=True)
    call(editor,['--path',project,'--export-release','Windows Desktop',exe],project,'export',workspace)
    if not exe.is_file() or not pck.is_file() or pck.stat().st_size<1_000_000: raise RuntimeError('Export incomplete')
    call(editor,['--path',GAME,'--quit-after','5','--script','res://tests/distribution_notice.gd','--',out/'Godot-LICENSE.txt'],
         GAME,'license',workspace,'Engine licence notice written')
    # The executable's --verify-package mode simulates battles and AI turns.
    # It is a separate, explicitly authorized test, never a packaging step.
    if (ROOT/'试玩说明.txt').is_file():
        guide=(ROOT/'试玩说明.txt').read_text(encoding='utf-8').replace(RELEASE+'.exe',stem+'.exe')
        (out/'试玩说明.txt').write_text(guide,encoding='utf-8')
    if opts.demo:
        (out/'Demo版本.txt').write_text(
            (stem if opts.version else demo_name)+'  ·  试玩版\n当前数值方案 '+profile+'。\n'
            '自动存档与正式版分开。目录为 %APPDATA%\\Godot\\app_userdata\\'+demo_name+'\\\n'
            '试玩进度不承诺跨版本兼容。请保留此目录下的 exe 和 pck 文件。\n', encoding='utf-8-sig')
    checks=out/'SHA256.txt'
    contents=[p for p in sorted(out.iterdir()) if p.is_file()]
    checks.write_text(''.join(digest(path)+'  '+path.name+'\n' for path in contents),encoding='utf-8')
    if opts.publish: publish(out,folder)
    else: print('Local build',out)


if __name__=='__main__': main()
