#!/usr/bin/env python3
"""Budget Planner store image redesign: real app screens in a bold 50/30/20 identity."""
import os, math
from PIL import Image, ImageDraw, ImageFont, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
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

# ---- sources (real screens captured by test/qa_store_shots_test.dart) ----
def frame(lang, name):
    return load(f"store/frames/capture/{lang}/bp-{name}.png")

NAMES = ["01-today", "02-budget", "03-goals", "04-reports", "05-bills",
         "06-calc", "07-paydays", "08-debts", "09-course", "10-settings"]
EN_COPY = [
 ("Safe to spend\ntoday", "One clear number every morning"),
 ("Your budget\nby payday", "Planned vs spent, always current"),
 ("Watch your goal\ngrow", "A savings goal with visible progress"),
 ("Your month,\nin one report", "See where the money went"),
 ("Every bill,\none clear view", "Due dates and paid marks included"),
 ("Split your pay\n50 / 30 / 20", "Needs, wants and savings"),
 ("Know your\nnext payday", "And the bills due before it"),
 ("A clear plan\nfor every debt", "Payoff time and interest, estimated"),
 ("12 full lessons,\nstep by step", "Simple words. Real examples."),
 ("Private by design.\nNo account.", "Everything stays on your phone · EN + عربي"),
]
AR_COPY = [
 ("الآمن للإنفاق\nاليوم", "رقم واحد واضح كل صباح"),
 ("ميزانيتك\nحتى يوم الراتب", "المخطط مقابل المصروف، محدّث دائمًا"),
 ("شاهد هدفك\nينمو", "هدف ادخار بتقدّم واضح أمامك"),
 ("شهرك كله\nفي تقرير واحد", "شاهد أين ذهب المال"),
 ("كل فاتورة\nفي نظرة واحدة", "مواعيد الاستحقاق وعلامات الدفع"),
 ("قسّم راتبك\n50 / 30 / 20", "حاجات ورغبات وادخار"),
 ("اعرف موعد\nراتبك القادم", "والفواتير المستحقة قبله"),
 ("خطة واضحة\nلكل دين", "تقدير مدة السداد والفائدة"),
 ("12 درسًا كاملًا\nخطوة بخطوة", "كلمات بسيطة وأمثلة حقيقية"),
 ("خصوصية بالتصميم.\nبلا حساب.", "كل شيء يبقى على هاتفك · عربي + EN"),
]
EN = [(hl, sub, crop_frac(frame("en", n), 0.0, 0.94))
      for (hl, sub), n in zip(EN_COPY, NAMES)]
AR = [(hl, sub, crop_frac(frame("ar", n), 0.0, 0.94))
      for (hl, sub), n in zip(AR_COPY, NAMES)]

LABELS={"en":["Needs 50%","Wants 30%","Save 20%"],"ar":["الحاجات 50%","الرغبات 30%","الادخار 20%"]}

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
    sub=("Safe to spend today. Bills, goals, reports.\n12 full lessons in simple words."
         if lang=="en" else
         "الآمن للإنفاق اليوم. فواتير وأهداف وتقارير.\n12 درسًا كاملًا بكلمات بسيطة.")
    screen=crop_frac(frame(lang, "01-today"),0,0.94)
    screen2=crop_frac(frame(lang, "03-goals"),0,0.94)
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
    sub="Safe to spend today" if lang=="en" else "الآمن للإنفاق اليوم"
    sub2="Bills · Goals · Reports" if lang=="en" else "فواتير · أهداف · تقارير"
    tx=56 if not rtl else w-56; anchor="la" if not rtl else "ra"
    ic=icon(512).resize((120,120),Image.LANCZOS)
    mask=Image.new("L",(120,120),0); ImageDraw.Draw(mask).rounded_rectangle([0,0,120,120],radius=28,fill=255)
    im.paste(ic,(56 if not rtl else w-176,52),mask)
    text(d,(tx,196),title,font(FB,60),WHITE,anchor=anchor,rtl=rtl)
    text(d,(tx,284),sub,font(FB,40),SOFT,anchor=anchor,rtl=rtl)
    text(d,(tx,352),sub2,font(FR,38),SOFT,anchor=anchor,rtl=rtl)
    seg_bar(d,56 if not rtl else w-56-470,420,470,44,rtl=rtl,labels=None)
    screen=crop_frac(frame(lang, "01-today"),0,0.95)
    phone(im,screen,int(w*0.79) if not rtl else int(w*0.21),46,300)
    return im.convert("RGB")

def main():
    import hashlib
    manifest = {}
    for lang, shots in (("en", EN), ("ar", AR)):
        ios_loc = "en-US" if lang == "en" else "ar-SA"
        play_loc = "en-US" if lang == "en" else "ar"
        for i, (hl, sub, scr) in enumerate(shots, 1):
            im = shot(1320, 2868, hl, sub, scr, lang, i)
            d = f"{ROOT}/fastlane/screenshots/{ios_loc}/designed"
            os.makedirs(d, exist_ok=True)
            im.save(f"{d}/{i:02d}.png")
            d2 = f"{ROOT}/fastlane/screenshots/{ios_loc}/designed-1179x2556"
            os.makedirs(d2, exist_ok=True)
            im.resize((1179, 2556), Image.LANCZOS).save(f"{d2}/{i:02d}.png")
            d4 = f"{ROOT}/fastlane/screenshots/{ios_loc}/designed-ipad-2064x2752"
            os.makedirs(d4, exist_ok=True)
            im.resize((2064, 2752), Image.LANCZOS).save(f"{d4}/{i:02d}.png")
            if i <= 8:
                d3 = (f"{ROOT}/fastlane/metadata/android/{play_loc}"
                      "/images/phoneScreenshots/designed")
                os.makedirs(d3, exist_ok=True)
                im.resize((1080, 2347), Image.LANCZOS).save(f"{d3}/{i:02d}.png")
        hdr = wide(3840, 1646, lang, "header")
        hdr.save(f"{ROOT}/store/ios/header/header_{lang}.png")
        hdr.save(f"{ROOT}/fastlane/screenshots/{ios_loc}/designed/header-3840x1646.png")
        srch = wide(3840, 2560, lang, "search")
        srch.save(f"{ROOT}/store/ios/search/search_{lang}.png")
        srch.save(f"{ROOT}/fastlane/screenshots/{ios_loc}/designed/search-3840x2560.png")
        feat = (f"fastlane/metadata/android/{play_loc}"
                "/images/featureGraphic.png")
        feature(lang).save(f"{ROOT}/{feat}")
        manifest[feat] = hashlib.sha256(
            open(f"{ROOT}/{feat}", "rb").read()).hexdigest()
        print("generated", lang, "10 apple x2 sizes, 8 play, header, search, feature")
    lines = [
        "# Feature graphics the store uploads.",
        "# path<TAB>sha256<TAB>painted lesson count (0 = no count claim).",
    ]
    for path in sorted(manifest):
        lines.append(f"{path}\t{manifest[path]}\t0")
    open(f"{ROOT}/store/art_manifest.txt", "w").write("\n".join(lines) + "\n")
    print("manifest updated", manifest)

if __name__=="__main__": main()
