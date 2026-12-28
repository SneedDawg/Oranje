"""World map, step 4: the ground. python3 ground.py GAME WORK (about a minute). Needs steps 1, 2 and 3b.
Makes map/ground.jpg (the picture), map/raised.png (which province each dot of that picture shows, see province_numbers.py) and WORK/lie.npz.
The land is tipped towards the viewer: a point (x, y) of the flat map is drawn height(x, y) further up. 1 map unit = Z dots.
The map is drawn in blocks, each with a margin around it, so that a larger map only takes more blocks."""
import sys,pickle,numpy as np,cv2
from multiprocessing import Pool
from scipy import ndimage as nd
from scipy.spatial import cKDTree
import province_numbers as pn
G,O=sys.argv[1:3]; Z=4; f4='f4'; BLOCK=500; EDGE=40; TALLEST=8.5   # BLOCK, EDGE and TALLEST in map units
PROV=pn.read(G+'/map/provinces.png'); H,W=PROV.shape; D={k:np.load(O+'/stage.npz')[k] for k in('el','veg','ice')}; D['lake'],D['salt']=[np.load(O+'/waters.npz')[k] for k in('lakes','salt')]
RIV=[(p,False,True) for p in pickle.load(open(O+'/riv.pkl','rb'))]+[(p,on,False) for p,on in pickle.load(open(O+'/streams.pkl','rb'))]   # line, whether it carries another water on, whether it is one of the great rivers
THIN=.42   # Rivers with a smaller half width, in map units, are a single stroke of the pen.
def meet():
    '''Smooths every river and leads its end on to the river it joins, which was smoothed as well and may have moved away a little.'''
    wet=(PROV==pn.SEA)|D['lake']; lines=[]
    for p,on,great in RIV:
        if len(p)<(4 if great else 3): continue
        s=np.linspace(0,len(p)-1,len(p)*(6 if great else 4)); lines.append((np.stack([nd.gaussian_filter1d(np.interp(s,range(len(p)),p[:,i]),6 if great else 3,mode='nearest') for i in range(3)],1),on,great))
    every=np.concatenate([l for l,_,_ in lines]); of=np.repeat(range(len(lines)),[len(l) for l,_,_ in lines]); big=np.array([g for _,_,g in lines])[of]; tree=cKDTree(every[:,:2]); out=[]
    for i,(l,on,great) in enumerate(lines):
        for e in(-1,0) if on else(-1,):
            x,y=l[e,:2]
            if wet[int(np.clip(y,0,H-1)),int(np.clip(x,0,W-1))]: continue
            k=np.array(tree.query_ball_point((x,y),6),int); k=k[(of[k]!=i)&(big[k]|(every[k,2]>=l[e,2]*.95))]
            if len(k) and e==0 and big[k].any(): l[:,2]=np.maximum(l[:,2],every[k[big[k]],2].max())   # it carries a great river on
            if len(k): q=np.linspace(l[e],[*every[k[np.argmin(np.hypot(*(every[k,:2]-(x,y)).T))],:2],l[e,2]],8)[1:]; l=np.vstack([l,q]) if e else np.vstack([q[::-1],l])
        out.append((l,on,great))
    return out
hx=lambda s:np.array([int(s[i:i+2],16) for i in(0,2,4)],f4)
sm=lambda a,b,v:np.clip((v-a)/(b-a),0,1)**2*(3-2*np.clip((v-a)/(b-a),0,1))
SOFT={}; RIV=meet()
def soft(sc,seed):
    if (sc,seed) not in SOFT: g=np.random.default_rng(seed).standard_normal((int(H*Z/sc)+4,int(W*Z/sc)+4)).astype(f4); SOFT[sc,seed]=cv2.GaussianBlur(g,(0,0),.8)*1.8
    return SOFT[sc,seed]
def block(start):
    x0,y0=start; x1,y1=min(W,x0+BLOCK),min(H,y0+BLOCK); X0,Y0,X1,Y1=max(0,x0-EDGE),max(0,y0-EDGE),min(W,x1+EDGE),min(H,y1+EDGE); cut=(slice(Y0,Y1),slice(X0,X1)); w,h=(X1-X0)*Z,(Y1-Y0)*Z; rng=np.random.default_rng(4)
    def noise(sc,seed,amp=1):   # soft noise, spread about 1; sc in dots. The same everywhere, whichever block asks.
        m=np.float32([[1/sc,0,(X0*Z+.5)/sc],[0,1/sc,(Y0*Z+.5)/sc]]); return cv2.warpAffine(soft(sc,seed),m,(w,h),flags=cv2.INTER_CUBIC|cv2.WARP_INVERSE_MAP,borderMode=cv2.BORDER_REPLICATE)*amp
    yy,xx=np.mgrid[0:h,0:w].astype(f4); el,veg,lake,salt,ice=[D[k][cut] for k in('el','veg','lake','salt','ice')]
    P=cv2.resize(PROV[cut],(w,h),interpolation=cv2.INTER_NEAREST)
    P=cv2.remap(P,xx+noise(22,1,1.3)+noise(7,2,.5),yy+noise(22,3,1.3)+noise(7,4,.5),0,borderMode=1); P=pn.smooth(P,(9,7))
    big=lambda a,s=1.:cv2.resize(cv2.GaussianBlur(a.astype(f4),(0,0),s),(w,h),interpolation=cv2.INTER_LINEAR)
    land=P!=pn.SEA; dt=lambda m:cv2.distanceTransform(m.astype('u1'),2,5)/Z; din,dout=dt(land),dt(~land)
    # washes: one for each kind of growth, light and dark patches in each
    BI=np.array([hx(c) for c in('d5d2bd','cfd3ae','b3cb98','9fbd87','8bb08c','80ab78','a3c0a8','cdccc2','c9c6a6','eef1ef')]); lw=cv2.GaussianBlur((veg>=0).astype(f4),(0,0),7)+1e-3; b=BI[np.maximum(veg,0)]
    b=np.dstack([cv2.resize(cv2.GaussianBlur(b[...,c]*(veg>=0),(0,0),7)/lw,(w,h),interpolation=cv2.INTER_LINEAR) for c in range(3)]).astype(f4)
    n1,n2=noise(150,5),noise(44,6); b*=(1+.055*np.clip(n1,-2,2)+.03*n2)[...,None]; b+=np.clip(n1,-2,2)[...,None]*np.array([5,2,-3],f4)
    wet=np.exp(-din/3.2)[...,None]*.42; b=b*(1-wet)+hx('d2d3ba')*wet
    sea=hx('8fb2c9')+(np.exp(-dout/9)[...,None])*np.array([32,28,17],f4)+(n1*2.5+n2*2.5)[...,None]; fz=big(ice,2)[...,None]; sea=sea*(1-.55*fz)+hx("e8eeee")*.55*fz
    # rivers and lakes
    rv=np.zeros((h,w),'u1'); thin=rv.copy()
    small=rv.copy()
    for n,on,great in sorted(RIV,key=lambda r:len(r[0])):
        n=n-(X0,Y0,0)
        if n[:,0].max()<-9 or n[:,1].max()<-9 or n[:,0].min()>w/Z+9 or n[:,1].min()>h/Z+9: continue
        rises=False
        for e in(0,-1) if great else(-1,):   # a river that ends just short of the water runs on into it
            i,j=int(np.clip(n[e,1]*Z,0,h-1)),int(np.clip(n[e,0]*Z,0,w-1)); m=min(12,len(n)-1)
            if din[i,j]<(9 if great else 3): t=n[e]-n[m if e==0 else -1-m]; q=n[e]+t/np.hypot(*t[:2]).clip(.5)*np.linspace(0,din[i,j]+3,12)[1:,None]; q[:,2]=n[e,2]; n=np.vstack([q[::-1],n]) if e==0 else np.vstack([n,q])
            elif e==0: rises=True
        x,y,fl=n.T; rad=.55+np.minimum(1.7,(fl/85)**.5*.32) if great or on else .025*fl.clip(1)**.5
        if rises: rad*=.35+.65*np.clip(np.arange(len(rad))/90,0,1)   # it grows from its source
        for a,d,q in zip(x,y,rad): cv2.circle((rv if great or on else small) if q>THIN else thin,(int((a+.5)*Z*16),int((d+.5)*Z*16)),int(max(q,.15)*Z*16),255,-1,cv2.LINE_AA,4)
    lk=big(lake&(veg>=-1)&(cv2.resize(land.astype('u1'),(w//Z,h//Z),interpolation=0)>0),1.2); sl=big(salt,1.5)
    wx,wy=xx+noise(62,60,5)+noise(24,7,2),yy+noise(62,61,5)+noise(24,8,2)   # every water winds in the same way, so that they still meet
    lk=cv2.remap(lk,xx+noise(24,7,2.2)+noise(9,62,.8),yy+noise(24,8,2.2)+noise(9,63,.8),1)>.5; sl=cv2.remap(sl,xx+noise(24,7,2.2),yy+noise(24,8,2.2),1)
    rv=(cv2.remap(rv,wx,wy,1)>127)|lk; rv&=land; far=dt(~rv); rv|=(cv2.remap(small,wx,wy,1)>127)&land; drv,div=dt(~rv),dt(rv);   # far: from the great waters, which lie in valleys
    thin=cv2.remap(thin,wx,wy,1).astype(f4)/255*(land&~rv)
    # height: a bank at the shore, rolling ground, hills, and the feet of the mountains; low along water
    BANK=1.0; e0=big(np.nan_to_num(el),3); E=.5*np.clip(noise(110,9)+.4,0,2)+.15*noise(38,10)+2.4*np.clip(noise(54,11)-.6,0,1.5)*(.45+.55*sm(.10,.24,e0))+3.4*sm(.2,.5,e0)+1.5*np.clip(noise(40,12),0,1.5)*sm(.24,.42,e0)
    E=np.clip(E,0,None)*sm(.2,6,din)*np.clip(far/(6+12*sm(.18,.42,e0)),0,1)**2*(3-2*np.clip(far/(6+12*sm(.18,.42,e0)),0,1))*(.6+.4*sm(0,3,drv)); E=cv2.GaussianBlur(E,(0,0),4)+BANK-.6*(1-sm(0,1.3,drv)); E=np.clip(E,.2,7.5).astype(f4)
    I,si=hx('33281d'),hx('31536c'); 
    def over(b,m,c): m=m[...,None]; return b*(1-m)+c*m
    line=lambda d,at,wd:np.clip((wd-np.abs(d-at))*Z+.5,0,1)
    press=lambda a:np.clip(a,0,1)*np.clip(.88+.12*n3+.06*n4,.4,1)
    n3,n4=noise(6,20),noise(1.6,21)
    b*=(1+.012*n3+.016*n4)[...,None]; crust=np.exp(-drv/1.5)*np.clip(sl*3,0,1)*(~rv); b=over(b,crust*.8,hx('efeae0'))
    deep=np.where(lk,1-np.exp(-div/5),0)[...,None]; b=np.where(rv[...,None],hx('8fb2c9')+np.array([12,10,6],f4)*(1-deep)+np.array([20,17,10],f4)*np.exp(-div/1.6)[...,None]*lk[...,None]+(n1*2+n2*2)[...,None]*lk[...,None],b); b=np.where((rv&(sl>.2))[...,None],b*.55+hx('d9dcd0')*.45,b)
    # ink on the water: waterlines that thin out, and rows of small waves
    ink=np.zeros((h,w),f4)
    for i,d in enumerate((1.3,2.6,4.1,5.8,7.7,9.9)): ink=np.maximum(ink,line(dout+noise(26,30+i,.16),d,.10)*np.clip((noise(30,40+i)+.9)*2.2,0,1)*(.62-.085*i)*(~land))
    wv=np.zeros((h,w),'u1'); s=np.linspace(0,1,10)
    for y in np.arange(1,H,4.6):
        x=np.arange(0,W,9.4)+rng.uniform(-3.4,3.4,int(np.ceil(W/9.4)))+(y%9.2>4)*4.7; yb=y+rng.uniform(-1.2,1.2,len(x)); keep=rng.random(len(x))<.40; long=rng.uniform(2.8,5.6,len(x)); x,yb=x-X0,yb-Y0; ok=(x>0)&(x<w/Z)&(yb>0)&(yb<h/Z)&(dout[np.clip(yb*Z,0,h-1).astype(int),np.clip(x*Z,0,w-1).astype(int)]>13)&keep&(fz[np.clip(yb*Z,0,h-1).astype(int),np.clip(x*Z,0,w-1).astype(int),0]<.4)
        for a,d,l in zip(x[ok],yb[ok],long[ok]):
            q=np.stack([(a+l*(s-.5))*Z,(d-.32*np.sin(s*np.pi*3)*np.sin(s*np.pi)+.08*s)*Z],1); cv2.polylines(wv,[(q*8).astype('i4')],0,190,1,cv2.LINE_AA,3)
    sea=over(sea,press(ink),si); sea=over(sea,wv/255.*.62,si); sea*=(1+.012*n3+.014*n4)[...,None]
    # light from the upper left on the slopes, and pen strokes running down the shaded ones
    gx,gy=cv2.Sobel(E,5,1,0,ksize=5)*Z/128,cv2.Sobel(E,5,0,1,ksize=5)*Z/128; lit=cv2.GaussianBlur((gx*.85+gy*.35).astype(f4),(0,0),3)*np.clip(.25+drv/5,0,1); lit=np.clip(lit*1.25,-.85,.85)
    b*=(1+lit*np.where(lit>0,.26,.44))[...,None]; cool=np.clip(-lit,0,1)[...,None]*.25; b=b*(1-cool)+hx('56707a')*cool
    st=np.zeros((h,w),'u1'); sy,sx=np.mgrid[1:H:1.25,1:W:1.0]; sx=(sx+rng.uniform(-.5,.5,sx.shape)).ravel(); sy=(sy+rng.uniform(-.5,.5,sy.shape)).ravel(); luck=rng.random(len(sx)); wide=rng.uniform(.8,1.15,len(sx)); here=(sx>X0)&(sx<X0+w/Z)&(sy>Y0)&(sy<Y0+h/Z); sx,sy,luck,wide=sx[here]-X0,sy[here]-Y0,luck[here],wide[here]; ii,jj=np.clip((sy*Z).astype(int),0,h-1),np.clip((sx*Z).astype(int),0,w-1)
    L=lit[ii,jj]; mg=np.hypot(gx[ii,jj],gy[ii,jj]); k=np.clip((-L-.10)*2,0,1); ok=(L<-.13)&(mg>.1)&(din[ii,jj]>3)&(drv[ii,jj]>2)&(luck<.22+.5*k)
    for x,y,i,j,q,m,s in zip(sx[ok],sy[ok],ii[ok],jj[ok],k[ok],mg[ok],wide[ok]):
        l=(1.6+2.4*q)*s; ux,uy=-gx[i,j]/m,-gy[i,j]/m*.8+.25; cv2.line(st,(int(x*Z*8),int(y*Z*8)),(int((x+ux*l)*Z*8),int((y+uy*l)*Z*8)),int(90+110*q),1,cv2.LINE_AA,3)
    ink=np.maximum(st/255.*.75,line(np.where(rv,-div,drv),0,.16)*.72*(din>.5)); ink=np.maximum(ink,line(div,1.0,.07)*.35*rv); b=over(b,thin*.62*np.clip(.92+.12*n3,.5,1),hx('4f7d9b')); b=over(b,press(ink*land),I)
    ink=np.zeros((h,w),f4)
    for i,d in enumerate((2.0,3.2,4.7,6.5)): ink=np.maximum(ink,line(div+noise(26,30+i,.14),d,.09)*np.clip((noise(30,40+i)+.9)*2.2,0,1)*(.42-.08*i)*lk)   # waterlines, as at sea
    b=over(b,press(ink),si)
    # tip the land up: each dot looks for the nearest ground, which hides what is behind it
    y=yy+TALLEST*Z
    for _ in range(40): y=yy+cv2.remap(E,xx,y,1,borderMode=1)*Z
    T=cv2.remap(land.astype(f4),xx,y,1,borderMode=1)>.5; T&=(y<h+8*Z)|(Y1<H); face=land&~T; out=np.where(T[...,None],cv2.remap(b,xx,y,1,borderMode=1),sea); del b,sea
    up=cv2.distanceTransform((~T).astype('u1'),2,5)/Z; k=np.clip(up/BANK,0,1)[...,None]; fc=(hx('c2ab85')*(1-k)+hx('7d6a55')*k)*(1+.10*n3)[...,None]; fc=over(fc,np.clip(1.1-np.abs(((xx/Z+X0)*.8+noise(9,50,.55))%1-.5)*7,0,1)*.45,I); out=np.where(face[...,None],fc,out)
    L2=T|face; dL=np.where(L2,-dt(L2),dt(~L2)); out=over(out,np.exp(-(np.clip(dL,0,9)/.7)**2)*(dL>0)*.4,hx('e4dcc0')); out=over(out,press(line(np.where(T,-dt(T),dt(~T)),0,.17)*.9),I); out=over(out,press(line(dL,.05,.17)*.92),I)
    R=cv2.remap(P,xx,y,0,borderMode=1); R=np.where(T,R,np.where(face,P,pn.SEA)).astype('u2'); fr=cv2.remap(rv.astype(f4),xx,y,1,borderMode=1)>.5
    pb=(cv2.morphologyEx(P,cv2.MORPH_GRADIENT,np.ones((3,3),'u1'))>0); inside=(slice((y0-Y0)*Z,(y1-Y0)*Z),slice((x0-X0)*Z,(x1-X0)*Z)); s=lambda a:a[inside][Z//2::Z,Z//2::Z]
    return x0,y0,np.clip(out[inside][...,::-1],0,255).astype('u1'),R[inside],((T&fr)|face)[inside],{k:s(v) for k,v in dict(P=P,E=E,din=din,dout=dout,drv=far,dth=dt((thin<.3)&(~rv|(far<=0))),dpb=dt(~pb)).items()}
if __name__=='__main__':
    pic=np.zeros((H*Z,W*Z,3),'u1'); R=np.zeros((H*Z,W*Z),'u2'); wet=np.zeros((H*Z,W*Z),bool); lie={}; cv2.setNumThreads(1)
    for sc,seed in((6,20),(1.6,21)): soft(sc,seed)   # the finest ones once, shared by all
    with Pool(4) as pool:
        for x,y,p,r,m,l in pool.imap_unordered(block,[(x,y) for y in range(0,H,BLOCK) for x in range(0,W,BLOCK)]):
            b=(slice(y*Z,y*Z+r.shape[0]),slice(x*Z,x*Z+r.shape[1])); pic[b],R[b],wet[b]=p,r,m
            for k,v in l.items(): lie.setdefault(k,np.zeros((H,W),v.dtype))[y:y+v.shape[0],x:x+v.shape[1]]=v
    cv2.imwrite(G+'/map/ground.jpg',pic,[1,90]); pn.write_packed(G+'/map/raised.png',R,wet); np.savez(O+'/lie.npz',**lie)
    print('ground',pic.shape,'highest',lie['E'].max(),'of',TALLEST)
