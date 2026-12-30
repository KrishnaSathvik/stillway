"""The app's icon: the mark, a small light and its three rays, falling on orange that turns to pale blue."""
from PIL import Image, ImageDraw, ImageFilter
import numpy as np, sys
S=2048
def rays(fill, bg):
    im=bg.convert("RGB").resize((S,S)); 
    m=Image.new("L",(S,S),0); d=ImageDraw.Draw(m)
    r=205; cx,cy=560,1024
    d.ellipse([cx-r,cy-r,cx+r,cy+r],fill=255)
    w=74
    for (x1,y1,x2,y2) in [(880,1024,1600,1024),(860,880,1540,560),(860,1168,1540,1488)]:
        d.line([x1,y1,x2,y2],fill=255,width=w)
        for x,y in((x1,y1),(x2,y2)): d.ellipse([x-w/2,y-w/2,x+w/2,y+w/2],fill=255)
    im.paste(Image.new("RGB",(S,S),fill),(0,0),m)
    return im.resize((1024,1024),Image.LANCZOS)
out=sys.argv[1]
rays((14,15,16),Image.new("RGB",(8,8),(255,255,255))).save(out+"/icon.png")
rays((245,245,244),Image.new("RGB",(8,8),(14,15,16))).save(out+"/icon-dark.png")
rays((255,255,255),Image.new("RGB",(8,8),(0,0,0))).convert("L").convert("RGB").save(out+"/icon-tinted.png")
