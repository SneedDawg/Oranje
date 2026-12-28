"""World map, step 5: where everything may stand. python3 places.py GAME WORK (about a minute). Needs steps 2 and 4. Writes map/places.json and map/height.png.
For each province it finds a town with lots for houses, plots for fields, sites for mines and the like, a wharf, anchorages and spots for trees.
The game decides from its own figures which of them are used. All points are where the thing is drawn, so they are already lifted by the height of the land."""
import sys,json,numpy as np,cv2
from multiprocessing import Pool
from scipy import ndimage as nd
from province_numbers import SEA
G,O=sys.argv[1:3]; S=1.4; DX,DY=.5,.43       # S: map units for one unit of the drawings. DX, DY: the slant of the drawings.
z=np.load(O+'/lie.npz'); P,E,din,dout,drv,dth,dpb=[z[k] for k in('P','E','din','dout','drv','dth','dpb')]; h0,w0=P.shape; D=np.load(O+'/stage.npz'); el,veg,temp=D['el'],D['veg'],D['temp']; E0=E
# Everything is worked out on a map K times as large, where the drawings have the size they were made for, and shrunk at the end.
K=1.4; W,H=int(w0*K),int(h0*K); near=lambda a:cv2.resize(a,(W,H),interpolation=cv2.INTER_NEAREST); soft=lambda a:cv2.resize(a.astype('f4'),(W,H),interpolation=cv2.INTER_LINEAR)
P,veg=near(P),near(veg); E,din,dout,drv,dth,dpb=[soft(a)*K for a in(E,din,dout,drv,dth,dpb)]; el,temp=soft(el),soft(temp); shrink=lambda v:round(float(v)/K,1)
data=json.load(open(G+'/data/provinces.json'))['provinces']; rng=np.random.default_rng(12); clear=np.minimum(np.minimum(dpb,din),drv)
at=lambda a,x,y:a[min(H-1,max(0,int(y))),min(W-1,max(0,int(x)))]; up=lambda x,y:[shrink(x),shrink(y-at(E,x,y))]
g=cv2.GaussianBlur(rng.standard_normal((H,W)).astype('f4'),(0,0),7); clump=g/g.std()
KIND={'tree':0,'pine':1,'jungle':2,'palm':3,'reeds':4,'scrub':5,'tuft':6,'cactus':7,'bush':8}
# mountains first: they stand whatever people do
peaks={}; block=[]
for y in np.arange(12,H,12.5):
    for x in np.arange(12+(int(y/12.5)%2)*10,W,20):
        X,Y=x+rng.uniform(-5,5),y+rng.uniform(-3,3); n=int(at(P,X,Y)); v=float(at(el,X,Y))
        if n==SEA or v<.385 or at(din,X,Y)<9 or at(drv,X,Y)<8: continue
        peaks.setdefault(n,[]).append([X,Y,v])
BOX=nd.find_objects(np.where(P==SEA,0,P.astype(int)+1))
def place(id_):
    p=data[id_]; n=p['number']; rng=np.random.default_rng(1000+n); q=BOX[n]; ys,xs=np.nonzero(P[q]==n); ys,xs=ys+q[0].start,xs+q[1].start; cx,cy=[v*K for v in p['center']]; known=p.get('known_for',[]); r=dict(peaks=[],lots=[],plots=[],sites=[],trees=[],anchors=[],canoes=[],wharf=[])
    box=(max(0,ys.min()-60),min(H,ys.max()+60),max(0,xs.min()-60),min(W,xs.max()+60)); dc=np.hypot(xs-cx,ys-cy)
    # a wharf: a shore spot from which the drawn deck lies over water all the way
    sh=np.nonzero((din[ys,xs]<1.4)&(din[ys,xs]>.4))[0]; shore=None
    if len(sh):
        o=sh[np.argsort(dc[sh])][::2][:260]
        def fits(x,y,pts): return all(at(P,x+a*S,y+b*S)==SEA and at(dout,x+a*S,y+b*S)>m for a,b,m in pts)
        far=[(-1.8,1.5,.6),(-3.6,3.1,1.5),(-5.4,4.6,1.5),(-7,6,2),(-10.4,7.5,1),(-3.4,7.5,1),(-9.5,5.5,1),(-3,5.6,1)]; near=[(1.6,-1.2,.6),(3,-2.4,1.5),(4.5,-3.7,1.5),(6.6,-5,1.5)]; short=[(-1.6,1.4,.6),(-3,2.6,1),(-5,4.7,1),(-3.2,4.6,1)]
        m=lambda q:[(-a,b,c) for a,b,c in q]
        for name,pts in(('wharf',far),('wharf_west',m(far)),('jetty',near),('jetty_west',m(near)),('pier',short),('pier_west',m(short))):
            hit=next((i for i in o if fits(xs[i],ys[i],pts)),None)
            if hit is not None and (shore is None or dc[hit]<shore[3]*.72): shore=[name,float(xs[hit]),float(ys[hit]),dc[hit]]
        if shore: r['wharf']=[shore[0],shrink(shore[1]),shrink(shore[2])]
        # ships ride where the whole hull is over deep water, near the wharf
        ox,oy=(shore[1],shore[2]) if shore else (xs[o[0]],ys[o[0]]); cand=[]
        for a in range(40): 
            for d in range(16,64,4):
                x,y=ox+d*np.cos(a*.157),oy+d*np.sin(a*.157)
                if not(16<x<W-16 and 24<y<H-6): continue
                hull=[(-8,0),(8,0),(-8,-4),(8,-4),(0,2),(-5,-12),(5,-12)]
                if all(at(P,x+u,y+v)==SEA and at(dout,x+u,y+v)>1.5 for u,v in hull) and at(dout,x,y)>7: cand.append((d+rng.uniform(0,9),x,y))
        used=[]
        if shore: used+= [(shore[1]+a*S,shore[2]+b*S-4) for a,b in((-7,6),)] if 'wharf'==shore[0] else [(shore[1]+(7 if 'west' in shore[0] else -7)*S*(1 if 'jetty' not in shore[0] else -.6),shore[2]+(6 if 'jetty' not in shore[0] else -4)*S-4)]
        for d,x,y in sorted(cand):
            if all(abs(x-a)>19 or abs(y-b)>14 for a,b in used): used.append((x,y)); r['anchors'].append([shrink(x),shrink(y)])
            if len(r['anchors'])>=4: break
        for i in o:
            for a in range(0,628,70):
                x,y=xs[i]+6*np.cos(a/100),ys[i]+6*np.sin(a/100)
                if all(at(P,x+u,y+v)==SEA and at(dout,x+u,y+v)>.8 for u,v in((-5,0),(5,0),(0,-2),(0,1))) and all(np.hypot(x-c[0]*K,y-c[1]*K)>13 for c in r['canoes']): r['canoes'].append([shrink(x),shrink(y)]); break
            if len(r['canoes'])>=2: break
    # the town: clear of water and borders, under the name, or by the wharf of a port
    tx,ty=cx,cy+15
    if 'harbour' in known and shore: tx,ty=shore[1]*.7+cx*.3,shore[2]*.7+(cy+8)*.3
    c=clear[ys,xs]; pk=peaks.get(n,[]); bad=np.zeros(len(xs)); 
    cost=np.hypot(xs-tx,(ys-ty)*1.3)+np.clip(13-c,0,None)*3+np.clip(el[ys,xs]-.33,0,None)*120; i=int(np.argmin(cost)); sx,sy=float(xs[i]),float(ys[i]); r['town']=up(sx,sy)
    own=lambda x,y,m:at(P,x,y)==n and at(clear,x,y)>m*.8
    people=100*sum(v for q in p['pops'] for k,v in q.items() if k!='culture'); MOST=int(np.clip(people/280+4,6,22))
    taken=[]                                                    # boxes: x0, y0, x1, y1, code
    free=lambda b,pad=0:all(b[2]+pad<t[0] or b[0]-pad>t[2] or b[3]+pad<t[1] or b[1]-pad>t[3] for t in taken)
    taken.append((sx-5.5,sy-4,sx+9,sy+1.5,100)); L=[]
    # mountains keep clear of the town square and of the name
    for X,Y,v in pk:
        b=(X-9,Y-6,X+10,Y+2)
        if free(b) and not(abs(X-cx)<24 and -8<Y-cy<24): r['peaks'].append(up(X,Y)+[1 if v>.47 else 0]); taken.append((X-10,Y-15,X+12,Y+2.5,300))
    for j in range(-6,7):
        for k in range(-6,7):
            x=sx+k*6.4+(j%2)*3.2+rng.uniform(-.8,.8); y=sy+j*4.7+rng.uniform(-.5,.5); b=(x-2.6,y-3,x+3.5,y+.6)
            if own(x-3,y,2) and own(x+4,y,2) and own(x,y-4,1.5) and at(dth,x,y-1)>1.8 and free(b): L.append((np.hypot(x-sx-2,(y-sy)*1.5),x,y,b))
    L=sorted(L,key=lambda v:v[0])[:MOST]
    for k,(d,x,y,b) in enumerate(L): taken.append(b+(101+k,)); r['lots'].append(up(x,y))
    # sites for what the province is known for, a mill and a fort
    want=[g for g in known if g in('iron_ore','coal','silver','salt','timber','saltpetre','canal','wool')]+['mill','fort']; pick=np.arange(0,len(xs),7)
    for w in want:
        small=w in('mill','fort'); hw,hh=(4,4) if small else (8.5,5.8); best=None
        q=pick[clear[ys[pick],xs[pick]]>(5 if small else 6)]; x,y=xs[q].astype(float),ys[q].astype(float); d=np.hypot(x-sx,y-sy); k=np.abs(d-(17 if small else 23))+rng.uniform(0,6,len(q))+(np.abs(x-cx)<20)*(np.abs(y-cy+2)<11)*14
        if w=='salt': k=k+din[ys[q],xs[q]]*1.2
        if w in('iron_ore','coal','silver'): k=k-60*np.clip(el[ys[q],xs[q]],0,.4)
        if w=='fort': k=k-4*E[ys[q],xs[q]]
        for i in q[np.argsort(k)][:400]:
            X,Y=float(xs[i]),float(ys[i]); b=(X-hw,Y-hh*(2 if small else 1.1),X+hw*1.05,Y+hh*.35)
            if free(b) and all(at(P,u,v)==n for u in(b[0],b[2]) for v in(b[1]+2,b[3])): best=(X,Y,b); break
        if best: taken.append(best[2]+(200,)); r['sites'].append([w]+up(best[0],best[1]))
    # drv: the great rivers and lakes, which nothing stands in. dth: the small ones, which houses and trees leave free.
    # plots lie edge to edge along the slant, like strips
    w_,d_=8.6*S,10.6*DY*S; sh_=10.6*DX*S; pl=[]; ax,ay=rng.uniform(0,w_),rng.uniform(0,d_)
    for j in range(-9,10):
        for k in range(-9,10):
            x=sx+ax+k*(w_+1.2)+j*-sh_*(d_+1)/d_+round(j*sh_/w_)*(w_+1.2); y=sy+ay+j*(d_+1.4); co=[(x-w_/2,y),(x+w_/2,y),(x+w_/2+sh_,y-d_),(x-w_/2+sh_,y-d_),(x+sh_/2,y-d_/2)]
            if all(own(u,v,1.5) for u,v in co) and free((x-w_/2+2,y-d_+.5,x+w_/2+sh_-2,y-.5),0) and max(at(el,u,v) for u,v in co)<.36: pl.append((np.hypot(x+4-sx,(y-3-sy)*1.3)+rng.uniform(0,7)+14*(min(at(dth,u,v) for u,v in co)<.7),x,y))   # rather not over a small river
    pl=sorted(pl)[:40]; r['plots']=[up(x,y) for _,x,y in pl]
    # trees and ground plants, each with the lot or plot it gives way to
    T=[]
    for y in np.arange(ys.min(),ys.max(),4.1):
        for x in np.arange(xs.min()+(int(y/4.1)%2)*2.8,xs.max(),5.6):
            X,Y=x+rng.uniform(-1.5,1.5),y+rng.uniform(-1.1,1.1)
            if at(P,X,Y)!=n or at(dpb,X,Y)<1.2 or at(din,X,Y)<2 or at(drv,X,Y)<2.2 or at(dth,X,Y)<1.1: continue
            gone=0
            for t in taken:
                if t[0]-1.6<X<t[2]+1.2 and t[1]<Y<t[3]+2.6: gone=t[4]; break
            if gone in(200,300): continue
            if not gone:
                for k,(_,a,b) in enumerate(pl):
                    v=(b-Y)/d_
                    if -.35<v<1.12 and a-w_/2-1.6<X-v*sh_<a+w_/2+1.6: gone=k+1; break
            v=int(at(veg,X,Y))
            if v==9 or v==8 and rng.random()<.6: continue
            hot=float(at(temp,X,Y)); mt=float(at(el,X,Y)); tall={5:'jungle',4:'pine',0:'pine',7:'pine',6:'reeds'}.get(v,'tree')
            if tall=='tree': tall='pine' if hot<.24 or mt>.33 else 'palm' if hot>.74 and rng.random()<.5 else 'tree'
            if tall=='jungle' and rng.random()<.25: tall='palm'
            low={6:'reeds',0:'tuft',8:'tuft',7:'tuft',1:'cactus' if hot>.6 and rng.random()<.3 else 'scrub'}.get(v,'bush' if rng.random()<.35 else 'tuft')
            T.append((float(at(clump,X,Y))+rng.normal(0,.35)+(0 if v in(3,4,5) else .5),X,Y,KIND[tall],KIND[low],gone))
    order=np.argsort([t[0] for t in T]); rank=np.empty(len(T)); rank[order]=np.arange(len(T))*100/max(1,len(T))
    for t,k in zip(T,rank): r['trees']+=up(t[1],t[2])+[int(k),t[3],t[4],t[5]]
    return id_,r
with Pool(4) as pool: out=dict(pool.imap(place,data,8))
json.dump(out,open(G+'/map/places.json','w'),separators=(',',':')); cv2.imwrite(G+'/map/height.png',cv2.resize((E0*30).clip(0,255).astype('u1'),(w0//4,h0//4),interpolation=cv2.INTER_AREA))
print('trees',sum(len(v['trees'])//6 for v in out.values()),'peaks',sum(len(v['peaks']) for v in out.values()),'plots',np.mean([len(v['plots']) for v in out.values()]),'lots',np.mean([len(v['lots']) for v in out.values()]),'coast without wharf',[k for k,v in out.items() if 'harbour' in data[k].get('known_for',[]) and not v['wharf']])
from collections import Counter; print(Counter(g for k,v in out.items() for g in [g for g in data[k].get('known_for',[]) if g in('iron_ore','coal','silver','salt','timber','saltpetre','canal','wool')]+['mill','fort'] if g not in [q[0] for q in v['sites']]));print(Counter(v['wharf'][0] for v in out.values() if v['wharf']),'sites missing',sum(len([g for g in data[k].get('known_for',[]) if g in('iron_ore','coal','silver','salt','timber','saltpetre','canal','wool')])+2-len(v['sites']) for k,v in out.items()))
