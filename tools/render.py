"""Replay the CLI's HUD calls into an antialiased framebuffer with the bundled Barlow font."""
from functools import lru_cache
from pathlib import Path
from PIL import Image, ImageFont, ImageDraw

root = Path(__file__).resolve().parents[1]
build = root / 'build'
frames = build / 'frames'
frames.mkdir(exist_ok=True)
S = 3
def x(v): return round((float(v)-950)*S)
def y(v): return round((float(v)-150)*S)
def size(v): return max(1,round(float(v)*S))
def color(args): return tuple(max(0,min(255,round(float(c)*255))) for c in args)

@lru_cache(maxsize=128)
def font(n):
    return ImageFont.truetype(str(root / 'scripts/lib/leonida/fonts/Barlow-SemiBold.ttf'),n)

@lru_cache(maxsize=512)
def sprite(name,w,h,col):
    mask=Image.open(root / 'scripts' / name).convert('RGBA').getchannel('A').resize((w,h),Image.Resampling.LANCZOS)
    if col[3]!=255: mask=mask.point(lambda a:round(a*col[3]/255))
    img=Image.new("RGB",(w,h),col[:3])
    return img,mask

def render(name,commands):
    img=Image.new('RGB',(906*S,740*S),(30,32,49))
    d=ImageDraw.Draw(img,"RGBA")
    for op,*a in commands:
        if op=='R':
            u,v=x(a[0]),y(a[1])
            w,h=size(a[2]),size(a[3])
            d.rounded_rectangle((u,v,u+w-1,v+h-1),round(float(a[8])*S),color(a[4:8]))
        elif op=='L':
            points=[(x(a[0]),y(a[1])),(x(a[2]),y(a[3]))]
            width=size(a[8])
            c=color(a[4:8])
            d.line(points,c,width)
            if width>6:
                for u,v in points:
                    r=width//2
                    d.ellipse((u-r,v-r,u+r,v+r),c)
        elif op=='T':
            n=size(a[3])
            d.text((x(a[0]),y(a[1])+n*.95),a[2],color(a[4:8]),font(n), anchor='ls')
        elif op=='I':
            if float(a[8])<=0: continue
            art,mask=sprite(a[0],size(a[3]),size(a[4]),color(a[5:9]))
            img.paste(art,(x(a[1]),y(a[2])),mask)
    img.resize((906,740),Image.Resampling.LANCZOS).save(frames / (name+'.png'),compress_level=2)

name=None
commands=[]
for line in (build / 'draw.txt').read_text().splitlines():
    op,*args=line.split('\t')
    if op=='FRAME':
        if name: render(name,commands)
        name,commands=args[0],[]
    elif op in ('I','L','T','R'):
        commands.append([op,*args])
if name: render(name,commands)
