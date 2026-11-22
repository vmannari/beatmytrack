"""Bake six interior views per enclosed vehicle for opaque box-projected glazing."""
from math import cos, pi, sin
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from mesh import Bank, samples, unit


PALETTE = {
    "shell": (43, 50, 54), "suede": (69, 76, 80), "bolster": (87, 92, 93),
    "webbing": (140, 73, 49), "rail": (140, 148, 147), "stitch": (132, 134, 130),
    "satin": (90, 100, 104), "instrument": (30, 39, 41), "lcd": (92, 135, 139),
}


def interior():
    bank = Bank(True)
    x, w = 0, .47
    # A rake through the shoulders and separate head restraint read through a windscreen.
    bank.loft("shell", [(-.13,x,-.35,w*.9,.24),(.06,x,-.25,w,.35),(.23,x,-.19,w,.38)], .62)
    bank.loft("suede", [(.16,x,-.04,w*.82,.37),(.25,x,.035,w,.46),(.35,x,.10,w*.85,.46)], .52)
    bank.loft("bolster", [(.26,x,.62,w*.45,.115),(.31,x,.65,w*.53,.15),(.42,x,.65,w*.48,.15)], .50)
    for s in [-1, 1]:
        bank.tube("bolster", [(x+s*w*.68,-.30,.04),(x+s*w*.83,.05,.08),
                              (x+s*w*.76,.36,.17),(x+s*w*.56,.46,.23)], .050, 12, .2)
        bank.tube("rail", [(x+s*w*.27,.39,.30),(x+s*w*.27,.59,.33)], .014, 8)
        bank.beam("webbing", (x+s*w*.47,.43,.173),(x+s*w*.32,-.19,.02),.065,.014)
    for y in [-.17,-.07,.03,.13,.23]:
        bank.tube("stitch", [(x-w*.42,y,.103+y*.28),(x,y-.014,.10+y*.28),
                              (x+w*.42,y,.103+y*.28)], .0055, 6)
    # Crash pad, brow over the instruments, central binnacle and a tilting steering wheel.
    steer = 0
    bank.loft("shell", [(-.93,0,-.10,.90,.16),(-.75,0,-.11,.93,.17),(-.49,0,-.19,.86,.14)], .53)
    bank.loft("satin", [(-.72,steer,.02,.21,.07),(-.58,steer,.066,.24,.095),(-.53,steer,.06,.22,.083)], .57)
    bank.box("instrument",(steer,-.005,-.52),(.36,.105,.025),.012)
    bank.box("lcd",(steer,.003,-.505),(.20,.055,.012),.004)
    center=np.array([steer,.076,-.31])
    ring=[center+np.array([.198*cos(a),.194*sin(a),.063*sin(a)]) for a in samples(44,0,2*pi)]
    bank.tube("shell",ring,.025,10)
    for a in [0,pi,pi*1.50]:
        bank.beam("satin",center,center+[.183*cos(a),.178*sin(a),.057*sin(a)],.042,.017)
    bank.box("shell",center,(.13,.094,.052),.019)
    bank.loft("shell", [(.67,0,-.35,.86,.16),(.79,0,-.31,.90,.20),(.89,0,-.15,.88,.31)], .60)
    return bank


def bake(bank):
    size=384
    supersample=2
    pixels=size*supersample
    pts, normals, pigments=[],[],[]
    for role, chunks in bank.parts["Chassis"].items():
        for positions, directions, _, indices in chunks:
            faces=indices.reshape(-1,3)
            pts.append(positions[faces])
            normals.append(unit(directions[faces].mean(axis=1)))
            pigments.append(np.tile(PALETTE[role],(len(faces),1)))
    triangles=np.concatenate(pts)
    n=np.concatenate(normals)
    pigments=np.concatenate(pigments)
    illumination=.64+np.clip(n@unit(np.array([-.44,.85,-.35])),0,1)*.48
    colors=np.clip(pigments*illumination[:,None],0,255).astype(np.uint8)
    colors=[tuple(int(c) for c in row) for row in colors]
    atlas=Image.new("RGB",(size*3,size*2))
    # Pixel columns follow local X for the ends and local Z for the sides.
    for i,(depth,sign,horizontal,vertical) in enumerate([
        (2,-1,0,1),(2,1,0,1),(0,-1,2,1),(0,1,2,1),(1,1,0,2),(1,-1,0,2)
    ]):
        face=Image.new("RGB",(pixels,pixels))
        draw=ImageDraw.Draw(face)
        for y in range(pixels):
            t=y/(pixels-1)
            # Tint and light bouncing from the opposite side of the cockpit.
            light=15+13*np.exp(-((t-.26)/.24)**2)+7*t
            draw.line((0,y,pixels,y),fill=(int(light),int(light+4),int(light+6)))
        xy=triangles[:,:,[horizontal,vertical]].copy()
        xy[:,:,0]=(xy[:,:,0]+1)*.5*pixels
        xy[:,:,1]=(1-xy[:,:,1])*.5*pixels
        xy=xy.round().astype(int).reshape(-1,6).tolist()
        for k in np.argsort(sign*triangles[:,:,depth].mean(axis=1),kind="stable"):
            draw.polygon(xy[k], fill=colors[k])
        face=face.resize((size,size),Image.Resampling.LANCZOS)
        atlas.paste(face,((i%3)*size,(i//3)*size))
    return atlas


if __name__ == "__main__":
    output=Path(__file__).resolve().parents[2]/"build/competition-models"
    output.mkdir(parents=True,exist_ok=True)
    bake(interior()).save(output/"hovercraft_cabin.png")
