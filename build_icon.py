from PIL import Image,ImageDraw
from sys import argv
from pathlib import Path
from math import sin,cos,pi
a=Image.open(argv[1]).convert('RGBA').resize((932,932),Image.Resampling.LANCZOS)
mask=Image.new('L',a.size)
ImageDraw.Draw(mask).ellipse((10,10,922,922),fill=255)
a.putalpha(mask)
i=Image.new('RGBA',(1024,1024))
i.alpha_composite(a,(46,46))
d=ImageDraw.Draw(i)
def end(angle,length):
    return 512+length*sin(angle),512-length*cos(angle)
for hour,len_,w in [(10.16,212,26),(2,304,18),(6.4,325,8)]:
    xy=[(512,512),end(hour/6*pi,len_)]
    d.line(xy, fill=(21,25,28,255),width=w+8)
    d.line(xy,fill=(242,242,230,255),width=w)
d.ellipse((500,500,524,524),fill=(248,248,240,255))
out=Path(argv[2]);out.mkdir()
for px in [16,32,128,256,512]:
    for scale in [1,2]:
        i.resize((px*scale,px*scale),Image.Resampling.LANCZOS).save(out/(f'icon_{px}x{px}'+('@2x' if scale==2 else '')+'.png'))
