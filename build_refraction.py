"""Render the per-dial scene refracted through a face-on Cyclops, not a sticker."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import json,math
from sys import argv
out=Path(argv[1])
classic=['dial-resized','mint-green','bright-blue','bright-black','black-diamond','silver-sunburst','white-roman','champagne']
specs=[{'file':x+'.png','date':[168,108,17.0,10.8]} for x in classic]
specs+=json.loads((out/'premium-faces.json').read_text())
source_wheel=Image.open(out/'CyclopsWheel.png').convert('RGBA')
source_rim=Image.open(out/'CyclopsRim.png').convert('RGBA')
lenses={}
for face in specs:
    d=face.get('date')
    if not d:continue
    cx,cy,dw,dh=d
    classic_face=face['file'] in {x+'.png' for x in classic}
    lw=max(39,min(43,(24.4 if classic_face else dw)+17))
    lh=lw*0.89
    # Front-on lens uses a ~64% wide and ~45% tall paper panel.
    ratio_x,ratio_y=0.645,0.46
    def exponent(src,lens,proportion):
        q=max(0.05,min(0.91,(src/(lens*proportion)-0.4)/0.6))
        return math.log(q)/math.log(proportion)
    px=exponent(dw,lw,ratio_x);py=exponent(dh,lh,ratio_y)
    w,h=round(lw*4),round(lh*4)
    lw=w/4;lh=h/4
    base=Image.open(out/face['file']).convert('RGB')
    # Compose the undistorted date-wheel surface beneath the glass, at the
    # scale of the bare aperture, then sample wheel and dial together.
    plate=source_wheel.resize((max(2,round(dw*4)),max(2,round(dh*4))),Image.Resampling.LANCZOS)
    base.paste(plate,(round(cx*4-plate.width/2),round(cy*4-plate.height/2)),plate)
    raw=base.load()
    taper=Image.new('L',(w,h))
    ImageDraw.Draw(taper).rounded_rectangle((1,1,w-2,h-2),radius=round(h*0.277),fill=255)
    taper=taper.filter(ImageFilter.GaussianBlur(2.1))
    opa=taper.load()
    rim=source_rim.resize((w,h),Image.Resampling.LANCZOS).load()
    dst=Image.new('RGBA',(w,h));dstp=dst.load()
    center_x,center_y=cx*4,cy*4
    for j in range(h):
        v=(j+0.5-h/2)/(h/2)
        sy=center_y+v*h/2*(0.4+0.6*abs(v)**py)
        y0=max(0,min(862,int(sy)));fy=sy-y0
        for i in range(w):
            av=opa[i,j]
            if av<=3:continue
            u=(i+0.5-w/2)/(w/2)
            sx=center_x+u*w/2*(0.4+0.6*abs(u)**px)
            x0=max(0,min(862,int(sx)));fx=sx-x0
            c0,c1,c2,c3=raw[x0,y0],raw[x0+1,y0],raw[x0,y0+1],raw[x0+1,y0+1]
            # Lens shoulder has the procedural reflection profile,
            # applied as light / shade to the selected dial, not gray paint.
            rr,gg,bb,ra=rim[i,j]
            delta=((rr+gg+bb)/3-128)*(ra/255)*0.27
            # Pale, very subtle upper anti-reflective coat outside the wheel.
            radial=min(1,abs(u)**2+abs(v)**2)
            delta+=max(0,-v)*radial*4.2
            rgb=[]
            for k in range(3):
                a=c0[k]*(1-fx)+c1[k]*fx;b=c2[k]*(1-fx)+c3[k]*fx
                rgb.append(max(0,min(255,round(a*(1-fy)+b*fy+delta))))
            dstp[i,j]=(*rgb,av)
    name=Path(face['file']).stem+'.png'
    target=out/'refracted'
    target.mkdir(exist_ok=True)
    dst.save(target/name,optimize=True)
    lenses[face['file']]={'width':lw,'height':lh,'paperWidth':lw*ratio_x,'paperHeight':lh*ratio_y,'file':name}
(out/'refraction.json').write_text(json.dumps(lenses,indent=2)+'\n')
assert len(lenses)==len(specs)
print('Built',len(lenses),'dial-specific optical scenes')
