import math
from PIL import Image, ImageDraw, ImageChops

PAPER=(255,255,255,255)   # white
INK=(0,0,0,255)           # black

def _mask_c(S, scale):
    cx=cy=S/2
    R=0.31*S*scale
    ri=0.215*S*scale
    dx=0.05*S*scale          # inner circle shifted right: thick on the left, thin on the right
    outer=Image.new('L',(S,S),0); ImageDraw.Draw(outer).ellipse([cx-R,cy-R,cx+R,cy+R],fill=255)
    inner=Image.new('L',(S,S),0); ImageDraw.Draw(inner).ellipse([cx+dx-ri,cy-ri,cx+dx+ri,cy+ri],fill=255)
    m=ImageChops.subtract(outer,inner)
    # open the right side
    half=40
    far=S*2
    wedge=[(cx,cy),
           (cx+far*math.cos(math.radians(-half)),cy+far*math.sin(math.radians(-half))),
           (cx+far*math.cos(math.radians(half)),cy+far*math.sin(math.radians(half)))]
    cut=Image.new('L',(S,S),0); ImageDraw.Draw(cut).polygon(wedge,fill=255)
    m=ImageChops.subtract(m,cut)
    # ball terminal at the top end
    a=math.radians(-half)
    ux,uy=math.cos(a),math.sin(a)
    # distance along the ray where it leaves the shifted inner disc
    b=dx*ux
    t_in=b+math.sqrt(ri*ri-(dx*dx-b*b))
    mid=(R+t_in)/2
    bx,by=cx+mid*ux,cy+mid*uy
    br=0.062*S*scale
    ImageDraw.Draw(m).ellipse([bx-br,by-br,bx+br,by+br],fill=255)
    return m

def draw_c(size, bg=None, scale=1.0, color=INK, rounded=0.0, ss=4):
    S=size*ss
    img=Image.new('RGBA',(S,S),(0,0,0,0))
    if bg is not None:
        d=ImageDraw.Draw(img)
        if rounded>0: d.rounded_rectangle([0,0,S-1,S-1],radius=int(S*rounded),fill=bg)
        else: d.rectangle([0,0,S,S],fill=bg)
    glyph=Image.new('RGBA',(S,S),color)
    img.paste(glyph,(0,0),_mask_c(S,scale))
    return img.resize((size,size),Image.LANCZOS)

if __name__=='__main__':
    draw_c(512,bg=PAPER).save('/tmp/icon/preview.png')
