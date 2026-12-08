"""Publish this project's source and release using Git Credential Manager.

Credentials stay in memory and are never logged or saved to disk.
Run --check for an authenticated read-only access check.
"""
import json
import os
import subprocess
import sys
import ssl
import urllib.request
import urllib.error
from pathlib import Path

ROOT=Path(__file__).resolve().parents[1]
OWNER='MaksimDenisov31'
REPO='pensioner-simulator'
env=dict(os.environ,GIT_TERMINAL_PROMPT='0',GCM_INTERACTIVE='never')
tls=ssl.create_default_context()
if hasattr(ssl,'enum_certificates'):
    # OpenSSL does not retrieve missing intermediate certificates like Windows TLS.
    # Supply the Windows intermediate store while retaining certificate validation.
    for certificate,encoding,trust in ssl.enum_certificates('CA'):
        if encoding=='x509_asn':
            tls.load_verify_locations(cadata=ssl.DER_cert_to_PEM_cert(certificate))

def main():
    result=subprocess.run(['git','credential','fill'],input='protocol=https\nhost=github.com\n\n',text=True,capture_output=True,env=env)
    pairs=dict(line.split('=',1) for line in result.stdout.splitlines() if '=' in line)
    token=pairs.get('password')
    if not token:
        print('No Git credential available in this execution account; helper exit:',result.returncode)
        return 2
    def api(path,method='GET',data=None,raw=False):
        body=data if raw else (json.dumps(data,ensure_ascii=False).encode() if data is not None else None)
        url=path if path.startswith('https://') else 'https://api.github.com'+path
        req=urllib.request.Request(url,data=body,method=method,headers={'Authorization':'Bearer '+token,'Accept':'application/vnd.github+json','X-GitHub-Api-Version':'2022-11-28','Content-Type':'application/octet-stream' if raw else 'application/json','User-Agent':'PensionerSimulator-Release'})
        with urllib.request.urlopen(req,timeout=120,context=tls) as response:
            return json.load(response)
    user=api('/user')
    print('Authenticated GitHub account:',user['login'])
    if user['login'].lower()!=OWNER.lower():
        print('Account mismatch; no changes made.'); return 3
    if '--check' in sys.argv:
        print('Authenticated REST read succeeded.'); return 0
    try: repo=api(f'/repos/{OWNER}/{REPO}')
    except urllib.error.HTTPError as ex:
        if ex.code!=404: raise
        repo=api('/user/repos','POST',{'name':REPO,'private':False,'description':'Симулятор пенсионера — уютная игра для Windows: дача, огород и четыре времени года.'})
    if not repo.get('permissions',{}).get('push',False):
        print('Repository does not grant push permission.'); return 4
    def git(*args):
        subprocess.run(['git','-c','safe.directory='+ROOT.as_posix(),*args],cwd=ROOT,env=env,check=True)
    remotes=subprocess.check_output(['git','-c','safe.directory='+ROOT.as_posix(),'remote'],cwd=ROOT,text=True).split()
    if 'origin' not in remotes: git('remote','add','origin',f'https://github.com/{OWNER}/{REPO}.git')
    git('push','-u','origin','main')
    git('push','origin','v0.1.0')
    try: release=api(f'/repos/{OWNER}/{REPO}/releases/tags/v0.1.0')
    except urllib.error.HTTPError as ex:
        if ex.code!=404: raise
        release=api(f'/repos/{OWNER}/{REPO}/releases','POST',{'tag_name':'v0.1.0','name':'Симулятор пенсионера 0.1.0 — первый игровой прототип','body':'Первый игровой прототип для Windows 10/11 x64. Участок, дедушка 67 лет, огород, теплица, баня, яблони, цветы, четыре сезона, торговля и автосохранение. Управление: WASD/стрелки, E, R, 1–3.\n\nPensionerSimulator-Setup-0.1.0.exe — установщик. PensionerSimulator-0.1.0-win-x64.zip — переносная версия. .NET включён.\n\nПроверены игровые сценарии и отрисовка всех сезонов в обеих темах. Это небольшой 2D-прототип; звук и 3D-графика пока отсутствуют.','prerelease':True})
    names={a['name'] for a in release['assets']}
    for path in [ROOT/'dist'/'PensionerSimulator-Setup-0.1.0.exe', ROOT/'dist'/'PensionerSimulator-0.1.0-win-x64.zip']:
        if path.name not in names:
            api(release['upload_url'].split('{')[0]+'?name='+path.name,'POST',path.read_bytes(),True)
        print('Published asset:',path.name)
    print('Release:',release['html_url'])
    # Verify the installer using the public URL and its complete hash.
    import hashlib
    url=f'https://github.com/{OWNER}/{REPO}/releases/download/v0.1.0/PensionerSimulator-Setup-0.1.0.exe'
    with urllib.request.urlopen(url,timeout=120,context=tls) as response: remote=hashlib.sha256(response.read()).hexdigest()
    local=hashlib.sha256((ROOT/'dist'/'PensionerSimulator-Setup-0.1.0.exe').read_bytes()).hexdigest()
    if local!=remote: raise RuntimeError('Published installer checksum differs')
    print('Public installer download verified; SHA256:',remote)
    return 0

if __name__=='__main__':
    try: sys.exit(main())
    except urllib.error.HTTPError as ex:
        print('GitHub API HTTP error:',ex.code,ex.reason); sys.exit(5)
    except urllib.error.URLError as ex:
        print('Network error:',str(ex.reason)); sys.exit(6)
