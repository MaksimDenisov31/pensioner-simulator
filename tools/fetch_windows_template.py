"""Fetch only the official Windows export template from the multi-platform ZIP.

HTTP range requests avoid downloading templates for unrelated platforms.
"""
import struct
import subprocess
import zlib
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / '.tools' / 'godot'
OUT.mkdir(parents=True, exist_ok=True)
URL = 'https://github.com/godotengine/godot-builds/releases/download/4.7.2-stable/Godot_v4.7.2-stable_export_templates.tpz'
SIZE = 1281349702

def get_range(start, end, filename):
    dest = OUT / filename
    if dest.exists() and dest.stat().st_size == end-start+1:
        return dest.read_bytes()
    subprocess.run(['curl.exe', '--fail', '--silent', '--show-error', '--location',
                    '--connect-timeout', '15', '--max-time', '90', '--retry', '2', '--max-filesize',
                    str(end-start+1), '--range', f'{start}-{end}', '--output', str(dest), URL+'?slice='+str(start)], check=True)
    data = dest.read_bytes()
    if len(data) != end-start+1:
        raise RuntimeError('Server did not return the requested byte range')
    return data

tail_start = SIZE - 262144
tail = get_range(tail_start, SIZE-1, 'templates-tail.bin')
eocd = tail.rfind(b'PK\x05\x06')
header = struct.unpack_from('<4s4H2LH', tail, eocd)
directory_offset = header[6]
position = directory_offset - tail_start
entry = None
while tail[position:position+4] == b'PK\x01\x02':
    fields = struct.unpack_from('<4s6H3L5H2L', tail, position)
    name = tail[position+46:position+46+fields[10]].decode()
    if name.endswith('/windows_release_x86_64.exe'):
        entry = fields
        break
    position += 46 + fields[10] + fields[11] + fields[12]
if entry is None:
    raise RuntimeError('Windows release template is absent from official archive')
offset, compressed = entry[16], entry[8]
end = min(SIZE-1, offset+compressed+65535)
ranges = [(start, min(end, start+4*1024*1024-1)) for start in range(offset, end+1, 4*1024*1024)]
def part(item):
    start, stop = item
    return get_range(start, stop, f'part-{start}.bin')
with ThreadPoolExecutor(max_workers=4) as pool:
    body = b''.join(pool.map(part, ranges))
local = struct.unpack_from('<4s5H3L2H', body)
start = 30 + local[9] + local[10]
payload = body[start:start+compressed]
raw = zlib.decompress(payload, -15) if entry[4] == 8 else payload
if len(raw) != entry[9] or zlib.crc32(raw) & 0xffffffff != entry[7]:
    raise RuntimeError('Template ZIP integrity check failed')
target = OUT / 'windows_release_x86_64.exe'
target.write_bytes(raw)
print('Official Windows template extracted and CRC verified:', len(raw), 'bytes')
