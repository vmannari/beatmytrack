"""Small original homologation plates, team numbers and equipment markings."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

root=Path(__file__).resolve().parents[2]
font=root/"game/assets/fonts/BarlowCondensed-SemiBold.ttf"
atlas=Image.new("RGB",(1024,1024),"#1a2023")
cards=[("RALLY  /  R4","HOMOLOGATION  SERIES"),("SUPER RALLY","GT  /  COMPETITION"),
       ("VOLT","DUAL  MOTOR  /  ELECTRIC"),("07","RALLY  /  SPRINT"),
       ("08","SUPER  RALLY"),("09","ELECTRIC  /  GT"),
       ("03","KART  /  SPRINT"),("L 12","COUNTERBALANCE"),
       ("05","AIR  /  SPORT"),("LIFT","KEEP  CLEAR"),
       ("2.5 t","RATED  CAPACITY"),("HOVER","TWIN  IMPELLER"),
       ("SERVICE","HYDRAULIC  SYSTEM"),("R4","ALL  TERRAIN"),("GT","COMPETITION"),("E9","ELECTRIC")]
for i,(title,sub) in enumerate(cards):
    x,y=i%2*512,i//2*128
    light=i in [3,4,5,6,7,8]
    ink="#20272c" if light else "#e8e6da"
    paper="#e8e2c8" if light else "#20282b"
    accent="#d38b3c" if i not in [2,5,8,11,15] else "#79bec7"
    d=ImageDraw.Draw(atlas)
    d.rectangle((x,y,x+511,y+127),fill=paper)
    d.rectangle((x+12,y+8,x+499,y+119),outline="#817f74" if light else "#626967",width=2)
    d.rectangle((x+22,y+20,x+28,y+109),fill=accent)
    if light:
        # Numbers must remain legible when a compact plate projects at a sharp angle.
        number=Image.new("RGB",(200,120),paper)
        letters=ImageDraw.Draw(number)
        letters.text((100,52),title,font=ImageFont.truetype(str(font),106),fill=ink,anchor="mm")
        atlas.paste(number.resize((292,99),Image.Resampling.LANCZOS),(x+52,y+10))
    else:
        d.text((x+45,y+4),title,font=ImageFont.truetype(str(font),61),fill=ink)
        d.text((x+46,y+88),sub,font=ImageFont.truetype(str(font),18),fill=ink)
    for k in range(3):
        px=x+421+16*k
        d.polygon([(px,y+27),(px+9,y+27),(px-8,y+63),(px-17,y+63)],fill=accent)
folder=root/"build/competition-models"
folder.mkdir(parents=True,exist_ok=True)
atlas.save(folder/"markings.png")
