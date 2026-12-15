#!/usr/bin/env python3
"""Budget Planner store image redesign: real app screens in a bold 50/30/20 identity."""
import os, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.expanduser("~/workspace/budgetplanner-store-work/repo")
OUT = os.path.expanduser("~/workspace/budgetplanner-store-work/out")
FB = f"{ROOT}/assets/fonts/Almarai-Bold.ttf"
FR = f"{ROOT}/assets/fonts/Almarai-Regular.ttf"

# palette: deep teal base, needs=sky wants=amber savings=emerald
BG_TOP=(6,42,40); BG_BOT=(10,84,72)
NEEDS=(56,189,248); WANTS=(251,191,36); SAVE=(52,211,153)
WHITE=(255,255,255); SOFT=(204,240,228); INK=(8,47,43)

def font(p,s): return ImageFont.truetype(p,s)
def lerp(a,b,t): return tuple(int(a[i]+(b[i]-a[i])*t) for i in range(3))

def bg(w,h,seed=0):
    grad=Image.new("RGB",(1,256))
    for y in range(256): grad.putpixel((0,y),lerp(BG_TOP,BG_BOT,y/255))
    im=grad.resize((w,h))
    # soft glow circles
    glow=Image.new("RGBA",(w,h),(0,0,0,0)); g=ImageDraw.Draw(glow)
    cols=[NEEDS,WANTS,SAVE]
    for i in range(3):
        cx=int(w*(0.12+0.38*i)); cy=int(h*(0.06+0.05*((seed+i)%3))); r=int(w*0.34)
        g.ellipse([cx-r,cy-r,cx+r,cy+r],fill=cols[i]+(30,))
    glow=glow.filter(ImageFilter.GaussianBlur(90))
    im=Image.alpha_composite(im.convert("RGBA"),glow)
    return im

def text(d,xy,s,f,fill,anchor="mm",rtl=False,spacing=6):
    kw=dict(font=f,fill=fill,anchor=anchor,align="center",spacing=spacing)
    if rtl: kw.update(direction="rtl",language="ar")
    d.multiline_text(xy,s,**kw)

def seg_bar(d,x,y,w,h,rtl=False,labels=None,fs=34):
    parts=[(0.50,NEEDS),(0.30,WANTS),(0.20,SAVE)]
    if rtl: parts=parts[::-1]
    cx=x
    for i,(p,c) in enumerate(parts):
        pw=w*p
        # rounded ends only at extremes: draw rect + mask later is complex; use rounded rect per segment with overlap
        d.rounded_rectangle([cx,y,cx+pw-6,y+h],radius=h//2,fill=c)
        if labels:
            lab=labels[i] if not rtl else labels[2-i]
            text(d,(cx+pw/2-3,y+h/2),lab,font(FB,fs),INK,rtl=rtl)
        cx+=pw

def phone(canvas,screen,cx,top,pw):
    """Paste screen (PIL) into a phone frame centered cx, top y, width pw. Extends past bottom."""
    W,H=canvas.size
    ph=int(pw*2.05); rad=max(28,int(pw*0.105))
    # shadow
    sh=Image.new("RGBA",(W,H),(0,0,0,0)); sd=ImageDraw.Draw(sh)
    sd.rounded_rectangle([cx-pw//2,top+26,cx+pw//2,top+ph+26],radius=rad,fill=(0,0,0,150))
    canvas.alpha_composite(sh.filter(ImageFilter.GaussianBlur(38)))
    d=ImageDraw.Draw(canvas,"RGBA")
    d.rounded_rectangle([cx-pw//2,top,cx+pw//2,top+ph],radius=rad,fill=(16,24,23,255))
    inset=max(8,int(pw*0.017))
    iw,ih=pw-2*inset,ph-2*inset
    scr=screen.convert("RGB")
    # cover-crop top aligned
    scale=iw/scr.width
    scr=scr.resize((iw,int(scr.height*scale+1)),Image.LANCZOS)
    if scr.height<ih:
        fill=scr.getpixel((4,scr.height-4))
        pad=Image.new("RGB",(iw,ih),fill); pad.paste(scr,(0,0)); scr=pad
    scr=scr.crop((0,0,iw,ih))
    mask=Image.new("L",(iw,ih),0); md=ImageDraw.Draw(mask)
    md.rounded_rectangle([0,0,iw,ih],radius=max(20,rad-inset),fill=255)
    canvas.paste(scr,(cx-pw//2+inset,top+inset),mask)
    # notch pill
    d=ImageDraw.Draw(canvas,"RGBA")
    nw=int(pw*0.13); d.rounded_rectangle([cx-nw//2,top+inset+int(pw*0.015),cx+nw//2,top+inset+int(pw*0.05)],radius=int(pw*0.017),fill=(16,24,23,255))

def load(p): return Image.open(os.path.join(ROOT,p)).convert("RGB")
def crop_frac(im,y0,y1,x0=0.0,x1=1.0):
    return im.crop((int(im.width*x0),int(im.height*y0),int(im.width*x1),int(im.height*y1)))

# ---- sources (real screens) ----
EN_PERIOD=load("store/frames/en/01-period.png")
AR_PERIOD=load("store/frames/ar/01-period.png")
EN_COURSE=load("store/frames/en/02-course.png")
AR_COURSE=load("store/frames/ar/02-course.png")
EN_CALC=load("fastlane/screenshots/en-US/04-calculator.png")
EN_CALC2=load("store_shots/en/3.png")          # 50/35/15 variant
EN_SET=load("fastlane/screenshots/en-US/03-settings.png")
EN_LESSON=load("store_shots/en/4.png")
AR_CALC=load("store_shots/ar/1.png")
AR_LESSON=load("store_shots/ar/2.png")
EN_HOME=load("fastlane/screenshots/en-US/01-home.png")

# shot: (headline, sub, screen)
EN=[
 ("Split your pay\n50 / 30 / 20","Needs, wants and savings — in one tap",crop_frac(EN_CALC,0.02,0.86)),
 ("See what's left\nthis period","Planned vs spent, always up to date",crop_frac(EN_PERIOD,0.0,0.62)),
 ("Every bill,\none clear view","Rent, phone, internet — due dates included",crop_frac(EN_PERIOD,0.28,1.0)),
 ("Each category\nagainst its plan","Home, food, transport and more",crop_frac(EN_PERIOD,0.46,1.0)),
 ("Your split,\nyour rules","Any percentages that add up to 100",crop_frac(EN_CALC2,0.02,0.80)),
 ("Watch savings\ngrow for a year","600 a month becomes 7,200 a year",crop_frac(EN_CALC,0.42,0.98)),
 ("12 short lessons,\nworked by hand","Budget maths, step by step",crop_frac(EN_COURSE,0.0,0.80)),
 ("One idea at a time,\nthen practice","A quick question after every lesson",crop_frac(EN_LESSON,0.20,1.0)),
 ("Your period starts\non payday","Monthly or every 28 days — you choose",crop_frac(EN_PERIOD,0.0,0.86)),
 ("Private by design.\nNo account.","Everything stays on your phone · EN + عربي",crop_frac(EN_SET,0.0,0.82)),
]
AR=[
 ("قسّم راتبك\n٥٠ / ٣٠ / ٢٠","حاجات ورغبات وادخار — بلمسة واحدة",crop_frac(AR_CALC,0.02,0.88)),
 ("شاهد المتبقي\nفي هذه الفترة","المخطط مقابل المصروف، محدّث دائمًا",crop_frac(AR_PERIOD,0.0,0.62)),
 ("كل فاتورة\nفي نظرة واحدة","إيجار وهاتف وإنترنت — مع مواعيد الاستحقاق",crop_frac(AR_PERIOD,0.28,1.0)),
 ("كل فئة\nمقابل خطتها","البيت والطعام والمواصلات وغيرها",crop_frac(AR_PERIOD,0.46,1.0)),
 ("تقسيمك أنت،\nبقواعدك أنت","أي نسب مجموعها مئة",crop_frac(AR_CALC,0.10,0.78)),
 ("شاهد ادخارك\nينمو طوال عام","٦٠٠ شهريًا تصبح ٧٬٢٠٠ سنويًا",crop_frac(AR_CALC,0.44,0.98)),
 ("١٢ درسًا قصيرًا\nبأمثلة محلولة","حساب الميزانية خطوة بخطوة",crop_frac(AR_COURSE,0.0,0.80)),
 ("فكرة واحدة كل مرة،\nثم تدرّب","سؤال سريع بعد كل درس",crop_frac(AR_LESSON,0.08,0.92)),
 ("فترتك تبدأ\nيوم الراتب","شهريًا أو كل ٢٨ يومًا — أنت تختار",crop_frac(AR_PERIOD,0.0,0.86)),
 ("تقدّمك محفوظ\nعلى هاتفك. بلا حساب.","دروسك وميزانيتك تبقى على جهازك · عربي + EN",crop_frac(AR_COURSE,0.30,1.0)),
]
LABELS={"en":["Needs 50%","Wants 30%","Save 20%"],"ar":["الحاجات ٥٠٪","الرغبات ٣٠٪","الادخار ٢٠٪"]}

def shot(w,h,headline,sub,screen,lang,idx):
    rtl=(lang=="ar"); s=w/1320
    im=bg(w,h,seed=idx); d=ImageDraw.Draw(im,"RGBA")
    # kicker chip
    kick="BUDGET PLANNER" if lang=="en" else "مخطط الميزانية"
    kf=font(FB,int(40*s)); tw=d.textlength(kick,font=kf)
    cx=w//2
    d.rounded_rectangle([cx-tw/2-34*s,64*s,cx+tw/2+34*s,140*s],radius=38*s,fill=(0,0,0,80),outline=(255,255,255,110),width=max(2,int(2*s)))
    text(d,(cx,103*s),kick,kf,WHITE,rtl=rtl)
    text(d,(cx,215*s),headline,font(FB,int(118*s)),WHITE,anchor="ma",rtl=rtl,spacing=int(10*s))
    # headline block approx 2 lines *140
    sy=215*s+2*138*s+26*s
    text(d,(cx,sy),sub,font(FR,int(50*s)),SOFT,anchor="ma",rtl=rtl)
    seg_bar(d,int(w*0.14),int(sy+92*s),int(w*0.72),int(64*s),rtl=rtl,labels=LABELS[lang],fs=int(36*s))
    phone(im,screen,cx,int(sy+205*s),int(w*0.80))
    return im.convert("RGB")

def icon(size=1024):
    im=Image.new("RGB",(size,size)); d=ImageDraw.Draw(im,"RGBA")
    for y in range(size): d.line([(0,y),(size,y)],fill=lerp(BG_TOP,BG_BOT,y/size))
    # three envelope bars 50/30/20
    bars=[(0.86,NEEDS,"50"),(0.62,WANTS,"30"),(0.42,SAVE,"20")]
    y=size*0.24
    for frac,c,lab in bars:
        bw=size*0.72*frac/0.86; bh=size*0.155; x=size*0.14
        d.rounded_rectangle([int(x),int(y),int(x+bw),int(y+bh)],radius=int(bh/2)-2,fill=c)
        text(d,(x+bh*0.62,y+bh/2),lab,font(FB,int(size*0.105)),INK)
        y+=bh+size*0.055
    return im

def wide(w,h,lang,kind):
    rtl=(lang=="ar"); s=w/3840
    im=bg(w,h,seed=1 if kind=="header" else 2); d=ImageDraw.Draw(im,"RGBA")
    title="Budget Planner" if lang=="en" else "مخطط الميزانية"
    sub=("Split your pay 50 / 30 / 20 — needs, wants, savings.\nBills, payday periods and 12 short lessons."
         if lang=="en" else
         "قسّم راتبك ٥٠ / ٣٠ / ٢٠ — حاجات ورغبات وادخار.\nفواتير وفترات راتب و١٢ درسًا قصيرًا.")
    screen=crop_frac(EN_PERIOD,0,0.9) if lang=="en" else crop_frac(AR_PERIOD,0,0.9)
    screen2=crop_frac(EN_CALC,0.02,0.9) if lang=="en" else crop_frac(AR_CALC,0.02,0.9)
    if kind=="header":
        tx=int(w*0.07) if not rtl else int(w*0.93)
        anchor="la" if not rtl else "ra"
        # icon badge
        ic=icon(512).resize((int(300*s*2),int(300*s*2)),Image.LANCZOS)
        mask=Image.new("L",ic.size,0); ImageDraw.Draw(mask).rounded_rectangle([0,0,ic.width,ic.height],radius=int(120*s*2),fill=255)
        ix=int(w*0.07) if not rtl else int(w*0.93)-ic.width
        im.paste(ic,(ix,int(h*0.14)),mask)
        text(d,(tx,int(h*0.14)+ic.height+int(70*s)),title,font(FB,int(255*s)),WHITE,anchor=anchor,rtl=rtl)
        text(d,(tx,int(h*0.14)+ic.height+int(400*s)),sub,font(FR,int(104*s)),SOFT,anchor=anchor,rtl=rtl,spacing=int(26*s))
        seg_bar(d,int(w*0.07) if not rtl else int(w*0.93)-int(w*0.42),int(h*0.14)+ic.height+int(730*s),int(w*0.40),int(110*s),rtl=rtl,labels=LABELS[lang],fs=int(58*s))
        phone(im,screen,int(w*0.835) if not rtl else int(w*0.165),int(h*0.08),int(w*0.27))
    else: # search 3840x2560
        cx=w//2
        text(d,(cx,int(h*0.07)),title,font(FB,int(300*s)),WHITE,anchor="ma",rtl=rtl)
        text(d,(cx,int(h*0.07)+int(380*s)),sub,font(FR,int(112*s)),SOFT,anchor="ma",rtl=rtl,spacing=int(24*s))
        seg_bar(d,int(w*0.29),int(h*0.07)+int(760*s),int(w*0.42),int(104*s),rtl=rtl,labels=LABELS[lang],fs=int(56*s))
        phone(im,screen,int(w*0.34),int(h*0.46),int(w*0.30))
        phone(im,screen2,int(w*0.66),int(h*0.46),int(w*0.30))
    return im.convert("RGB")

def feature(lang):
    w,h=1024,500; rtl=(lang=="ar")
    im=bg(w,h,seed=3); d=ImageDraw.Draw(im,"RGBA")
    title="Budget Planner" if lang=="en" else "مخطط الميزانية"
    sub="Split your pay 50 / 30 / 20" if lang=="en" else "قسّم راتبك ٥٠ / ٣٠ / ٢٠"
    sub2="Needs · Wants · Savings" if lang=="en" else "حاجات · رغبات · ادخار"
    tx=56 if not rtl else w-56; anchor="la" if not rtl else "ra"
    ic=icon(512).resize((120,120),Image.LANCZOS)
    mask=Image.new("L",(120,120),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,120,120],radius=28,fill=255)
    im.paste(ic,(56 if not rtl else w-176,52),mask)
    text(d,(tx,196),title,font(FB,60),WHITE,anchor=anchor,rtl=rtl)
    text(d,(tx,284),sub,font(FB,40),SOFT,anchor=anchor,rtl=rtl)
    text(d,(tx,352),sub2,font(FR,38),SOFT,anchor=anchor,rtl=rtl)
    seg_bar(d,56 if not rtl else w-56-470,420,470,44,rtl=rtl,labels=None)
    screen=crop_frac(EN_PERIOD,0,0.95) if lang=="en" else crop_frac(AR_PERIOD,0,0.95)
    phone(im,screen,int(w*0.79) if not rtl else int(w*0.21),46,300)
    return im.convert("RGB")

def main():
    os.makedirs(OUT,exist_ok=True)
    for lang,shots in (("en",EN),("ar",AR)):
        for i,(hl,sub,scr) in enumerate(shots,1):
            im=shot(1320,2868,hl,sub,scr,lang,i)
            d=f"{OUT}/{lang}"; os.makedirs(d,exist_ok=True)
            im.save(f"{d}/{i:02d}-1320x2868.png")
            im.resize((1179,2556),Image.LANCZOS).save(f"{d}/{i:02d}-1179x2556.png")
        wide(3840,1646,lang,"header").save(f"{OUT}/{lang}/header-3840x1646.png")
        wide(3840,2560,lang,"search").save(f"{OUT}/{lang}/search-3840x2560.png")
        feature(lang).save(f"{OUT}/{lang}/feature-1024x500.png")
    icon(1024).save(f"{OUT}/icon-1024.png")
    icon(512).save(f"{OUT}/icon-512.png")
    print("generated",OUT)

if __name__=="__main__": main()
