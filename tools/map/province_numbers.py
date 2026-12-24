"""How province and sea tile numbers are kept in the map pictures. Used by ground.py, places.py and finish.py.
Flat pictures (provinces.png, seas.png): number = red + 256 * green. White, or SEA, is no province or no tile. Blue is free.
Packed pictures (raised.png, seas_fine.png; grey and alpha, half the memory): number = grey + 256 * (127 - alpha % 128).
Alpha below 128 marks water or a bank. No province or tile is PACKED_SEA. Alpha is never 0, because Godot repaints such dots on import."""
import numpy as np,cv2
from PIL import Image
SEA=65535; PACKED_SEA=32511    # Numbers can go up to 32510.
def read(path):
    a=np.asarray(Image.open(path).convert('RGB')).astype('u2'); return a[...,0]+a[...,1]*256
def write_packed(path,n,water=None):
    n=np.where(n==SEA,PACKED_SEA,n); assert n.max()<=PACKED_SEA
    a=255-(n>>8)
    if water is not None: a=np.where(water,a-128,a)
    Image.merge('LA',(Image.fromarray((n&255).astype('u1')),Image.fromarray(a.astype('u1')))).save(path)
def smooth(a,sizes):
    """Median blurs of these sizes, one after the other. OpenCV does wide ones only on 8 bits, so each block is renumbered from 0 in the same order."""
    pad=sum(k//2 for k in sizes); out=np.empty_like(a)
    def block(y0,y1,x0,x1):
        t,l=max(0,y0-pad),max(0,x0-pad); part=a[t:y1+pad,l:x1+pad]; found=np.unique(part)
        if len(found)>256:
            if y1-y0>x1-x0: m=(y0+y1)//2; block(y0,m,x0,x1); block(m,y1,x0,x1)
            else: m=(x0+x1)//2; block(y0,y1,x0,m); block(y0,y1,m,x1)
            return
        b=np.searchsorted(found,part).astype('u1')
        for k in sizes: b=cv2.medianBlur(b,k)
        out[y0:y1,x0:x1]=found[b[y0-t:y1-t,x0-l:x1-l]]
    for y in range(0,a.shape[0],1250):
        for x in range(0,a.shape[1],1250): block(y,min(y+1250,a.shape[0]),x,min(x+1250,a.shape[1]))
    return out
