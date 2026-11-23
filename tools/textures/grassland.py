# 草原・牧草地10種の広い地表模様と、従来形式の見本チップを描く。
import random
from pathlib import Path
from PIL import Image

PROJECT = Path(__file__).resolve().parents[2] / "prototypes/09_strategy"
OUTPUT = PROJECT / "art/codex_v1/preview/grassland"
W, H = 256, 128
# 暗部・基本色・明部。左から短草、長草、春、夏、秋、枯草、ススキ、白花、紫花、踏跡。
RAMPS = [
    "415e40 506c45 607c4c 6c8851 7b9559 91a661",
    "344f3b 435f3a 526e3f 647e46 788d4c 90a15b",
    "526e40 637e47 75914f 87a456 99af5f aec070",
    "2c4c3b 355a3e 426841 4c7444 5b8048 708d52",
    "74623e 877441 99844a a99851 bba45f c7b671",
    "817355 938568 a09370 b1a280 c1b18d cfc29e",
    "5d664b 737852 84875e 99976a b6ae86 d3cdb1",
    "496947 577849 678450 78925a bbc19a e3e0c0",
    "405941 506b48 607b4e 728555 8c7397 b395ba",
    "675f43 776e4e 857957 918462 777c4e 697447",
]


def make_surface(species):
    colors=[tuple(bytes.fromhex(s)) for s in RAMPS[species].split()]
    rng=random.Random(51823+species)
    im=Image.new("RGB",(W,H))
    pix=im.load()
    def dab(x,y,level):
        pix[x%W,y%H]=colors[max(0,min(level,5))]
    # 周期格子を補間し、画像の両端でも草むらの濃淡がつながるようにする。
    def field(sx,sy):
        nx,ny=W//sx,H//sy
        g=[[rng.random() for _ in range(nx)] for _ in range(ny)]
        def at(x,y):
            i,j=x//sx,y//sy
            u,v=x%sx/sx,y%sy/sy
            u,v=u*u*(3-2*u),v*v*(3-2*v)
            a,b=g[j%ny],g[(j+1)%ny]
            return (1-v)*((1-u)*a[i%nx]+u*a[(i+1)%nx])+v*((1-u)*b[i%nx]+u*b[(i+1)%nx])
        return at
    broad=field(32,16)
    fine=field(8,4)
    for y in range(H):
        for x in range(W):
            value=0.62+2.8*broad(x,y)+0.87*fine(x,y)+rng.uniform(-0.22,0.22)
            dab(x,y,min(3,int(value)) if species>=7 else int(value))
    for _ in range([3800,4200,3700,4300,3600,2700,3400,3400,3500,2100][species]):
        x,y=rng.randrange(W),rng.randrange(H)
        growth=broad(x,y)
        if rng.random()>0.18+growth*0.88: continue
        length=rng.choice([1,1,2,2,3])
        if species in (1,5,6): length+=rng.randrange(1,4)
        tone=1+int(2.5*growth)
        lean=1 if fine(x,y)>0.38 else -1
        dab(x,y,tone-1)
        for d in range(1,length+1):
            col=tone+(d>=length-1)
            if species in (7,8): col=min(3,col)
            if species==9: col=4+(d==length)
            dab(x+lean*(d//2),y-d,col)
        if species in (0,1,2,3,4,6) and length>1:
            dab(x-lean,y-1,tone)
            dab(x-2*lean,y-2,tone+1)
    if species in (6,7,8):
        for _ in range(145 if species==6 else 270):
            x,y=rng.randrange(W),rng.randrange(H)
            if fine(x,y)+broad(x,y)<0.94: continue
            if species==6:
                for dx,dy,c in [(0,0,2),(0,-1,3),(1,-2,3),(1,-3,4),(2,-4,5),(3,-4,4)]:
                    dab(x+dx,y+dy,c)
            else:
                for _ in range(rng.randint(1,4)):
                    dx,dy=rng.randrange(-4,5),rng.randrange(-2,3)
                    dab(x+dx,y+dy,4)
                    dab(x+dx-1,y+dy-1,5)
                    if rng.random()<0.4: dab(x+dx,y+dy-1,5)
    return im


def main():
    OUTPUT.mkdir(parents=True,exist_ok=True)
    mask=Image.open(PROJECT/"assets/tiles_iso/dirt.png").convert("RGBA").getchannel("A")
    gallery=Image.new("RGB",(5*104,2*84),"#262b24")
    for i in range(10):
        name=f"grassland_{i+1:02}"
        field=make_surface(i)
        field.save(OUTPUT/(name+"_field.png"))
        # 全面チップと境界チップを同じ原点から作る。従来の透明形状は完全に維持。
        sheet=Image.new("RGBA",(128,64))
        patch=field.crop((64,32,96,48))
        for bits in range(16):
            sheet.paste(patch,(bits%4*32,bits//4*16))
        sheet.putalpha(mask)
        sheet.save(OUTPUT/(name+".png"))
        gallery.paste(field.crop((36,20,136,100)),(i%5*104+2,i//5*84+2))
    gallery.resize((gallery.width*2,gallery.height*2),Image.Resampling.NEAREST).save(OUTPUT/"grassland_gallery.png")


if __name__=="__main__":
    main()
