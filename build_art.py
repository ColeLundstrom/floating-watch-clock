"""Original procedural dial art and lens components; no photographic sources."""
from math import atan2, cos, hypot, pi, sin
from pathlib import Path
import json
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

S = 864
C = 432
OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)
faces = [
    ("dial-resized", (102, 111, 109), "silver", "roman_green", False),
    ("mint-green", (89, 137, 117), "silver", "batons", False),
    ("bright-blue", (30, 68, 131), "silver", "batons", False),
    ("bright-black", (34, 39, 47), "silver", "batons", False),
    ("black-diamond", (35, 31, 45), "silver", "facets", False),
    ("silver-sunburst", (166, 174, 184), "silver", "batons", False),
    ("white-roman", (217, 212, 202), "silver", "roman_dark", False),
    ("champagne", (163, 134, 84), "yellow", "batons", False),
    ("olive-day", (71, 88, 67), "rose", "batons", True),
    ("ice-day", (138, 175, 189), "silver", "facets", True),
]
metals = {"silver":(182,190,201),"yellow":(203,162,92),"rose":(208,154,136)}
day = [108, 45, 66, 13]
date = [168, 108, 24.4, 17]
try:
    numeral = ImageFont.truetype("/System/Library/Fonts/Supplemental/Georgia Bold.ttf",46)
except OSError:
    numeral = ImageFont.load_default(size=46)
serif = ImageFont.load_default(size=17)

def clamp(n): return max(0,min(255,round(n)))
def radial(a,r): return (round(C+r*sin(a)),round(C-r*cos(a)))
def shade(rgb,m): return tuple(clamp(x*m) for x in rgb)
def render(stem, color, metal, style, weekday):
    img=Image.new("RGB",(S,S),(5,8,12))
    pixels=img.load()
    for y in range(8,S-8):
        dy=y-C
        for x in range(8,S-8):
            dx=x-C
            radius=hypot(dx,dy)
            if radius>424: continue
            theta=atan2(dy,dx)
            if radius<345:
                grain=((x*237+y*179+x*y*83)%31-15)/175
                angular=0.99+0.17*cos(2*theta+0.6)+0.09*sin(theta-0.9)+0.035*sin(theta*151)
                brightness=(angular+grain)*(1.11-0.15*radius/345)
                pixels[x,y]=shade(color,brightness)
            else:
                flute=(theta*60/(2*pi))%1
                facets=(0.56+1.18*flute) if flute<0.66 else 0.52+0.23*cos(flute*pi)
                twist=(0.76+0.27*cos(theta-3.8)+0.19*cos(theta*2+1.0))
                radial_glint=(0.76 if radius<356 else 1.08 if radius>412 else 1)
                pixels[x,y]=shade(metals[metal],facets*twist*radial_glint)
    d=ImageDraw.Draw(img)
    d.ellipse((8,8,856,856),outline=shade(metals[metal],0.60),width=4)
    d.ellipse((74,74,790,790),outline=shade(metals[metal],0.63),width=7)
    d.ellipse((84,84,780,780),outline=shade(metals[metal],1.26),width=3)
    d.ellipse((108,108,756,756),outline=shade(color,1.28),width=2)
    for tick in range(60):
        a=tick*pi/30
        base=(227,230,228) if sum(color)<490 else (42,53,58)
        d.line([radial(a,319 if tick%5 else 313),radial(a,327)],fill=shade(base,0.85),width=2 if tick%5 else 4)
    roman=["XII","I","II","","IV","V","VI","VII","VIII","IX","X","XI"]
    for i in range(12):
        if i==3 or (i==0 and weekday): continue
        a=i*pi/6
        p=radial(a,287)
        if style.startswith("roman"):
            fill=(171,202,170) if style=="roman_green" else (44,45,45)
            stroke=(35,73,42) if style=="roman_green" else (201,188,156)
            d.text(p,roman[i],fill=fill,font=numeral,anchor="mm",stroke_width=2,stroke_fill=stroke)
        elif style=="facets":
            x,y=p
            d.polygon([(x,y-13),(x+10,y),(x,y+13),(x-10,y)],fill=(224,239,247),outline=(111,132,164),width=2)
            d.polygon([(x,y-12),(x+10,y),(x,y),(x-10,y)],fill=(249,250,252))
        else:
            points=[]
            for radius,offset in ((301,-7),(301,7),(263,9),(263,-9)):
                px,py=radial(a,radius);points.append((px+round(offset*cos(a)),py+round(offset*sin(a))))
            d.polygon(points,fill=(222,226,218),outline=shade(metals[metal],0.58),width=3)
    title=(232,233,225) if sum(color)<525 else (38,48,52)
    d.text((C,280),"F L O A T I N G",fill=title,font=serif,anchor="mm")
    d.text((C,307),"W A T C H  C L O C K",fill=title,font=serif,anchor="mm")
    if weekday:
        x,y,w,h=[q*4 for q in day]
        d.rounded_rectangle((x-w/2,y-h/2-3,x+w/2,y+h/2+5),radius=11,fill=(228,226,211),outline=shade(metals[metal],0.62),width=4)
    img.save(OUT/(stem+".png"),optimize=True)

for args in faces: render(*args)
(OUT/"premium-faces.json").write_text(json.dumps([
    dict(name="Olive & Rose",file="olive-day.png",day=day,date=date,bright=False,metal="rose",group="Day & Date"),
    dict(name="Ice Blue Facet",file="ice-day.png",day=day,date=date,bright=True,metal="silver",group="Day & Date"),
],indent=2)+"\n")
wheel=Image.new("RGBA",(252,160),(0,0,0,0))
d=ImageDraw.Draw(wheel)
d.rounded_rectangle((3,3,248,156),radius=8,fill=(242,240,229,255),outline=(180,184,178,250),width=5)
wheel.save(OUT/"CyclopsWheel.png")
rim=Image.new("RGBA",(380,348))
ring=ImageDraw.Draw(rim)
ring.rounded_rectangle((12,17,367,330),radius=104,outline=(235,247,252,120),width=18)
ring.arc((16,18,363,328),198,338,fill=(255,255,255,148),width=12)
ring.arc((16,18,363,328),26,154,fill=(26,38,43,112),width=13)
rim.filter(ImageFilter.GaussianBlur(3)).save(OUT/"CyclopsRim.png")
print(f"Generated {len(faces)} original dials.")
