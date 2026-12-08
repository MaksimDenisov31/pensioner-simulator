"""Generate the original sprout icon, using only the Python standard library."""
import struct, zlib
from pathlib import Path

def png(size):
    rows=[]
    for y in range(size):
        row=bytearray([0])
        for x in range(size):
            xx, yy=x/size, y/size
            edge=max(abs(xx-.5)-.31,0)**2+max(abs(yy-.5)-.31,0)**2
            color=(249,247,233,255) if edge<.035 else (0,0,0,0)
            if ((xx-.5)/.32)**2+((yy-.76)/.065)**2<1: color=(192,166,110,255)
            if .47<xx<.53 and .35<yy<.76: color=(78,119,70,255)
            if ((xx-.36)/.18)**2+((yy-.39)/.105)**2<1: color=(117,155,83,255)
            if ((xx-.63)/.16)**2+((yy-.30)/.115)**2<1: color=(78,127,73,255)
            row.extend(color)
        rows.append(row)
    def chunk(t,data): return struct.pack('>I',len(data))+t+data+struct.pack('>I',zlib.crc32(t+data)&0xffffffff)
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',size,size,8,6,0,0,0))+chunk(b'IDAT',zlib.compress(b''.join(rows)))+chunk(b'IEND',b'')

sizes=[16,24,32,48,64,128,256]
images=[png(n) for n in sizes]
offset=6+16*len(sizes)
entries=[]
for n,data in zip(sizes,images):
    entries.append(struct.pack('<BBBBHHII',n%256,n%256,0,0,1,32,len(data),offset)); offset+=len(data)
root=Path(__file__).resolve().parents[1]/'assets'
root.mkdir(exist_ok=True)
(root/'icon.ico').write_bytes(struct.pack('<HHH',0,1,len(sizes))+b''.join(entries)+b''.join(images))
(root/'icon.png').write_bytes(images[-1])
