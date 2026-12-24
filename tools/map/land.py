"""World map, step 1: the shape of the land. python3 land.py WORK (about a minute). Reads base.npz (the first map of 240 provinces) beside it.
Writes WORK/stage.npz (height, growth, rivers, provinces and the area each belongs to) and WORK/riv.pkl (river lines).
Scale: 0.0416 degrees, or about 4.6 km, for one unit. 78.4 degrees north at the top. The same seeds always give the same map.
zone: 0 the main continent, 1 the eastern land, 2 the southern land, 3 the northwest isles, 4 the arctic."""
import numpy as np,pickle,sys,heapq,os
from PIL import Image,ImageDraw
from scipy import ndimage as nd
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
O=sys.argv[1];D=dict(np.load(os.path.join(os.path.dirname(os.path.abspath(__file__)),'base.npz')))
D['el']=D['el']/np.float32(150);D['R']=D['R'].astype('f4');D['temp']=D['temp']/np.float32(100)-.3;D['rain']=D['rain']/np.float32(100);pid=D['pid'].astype(int);own=[str(o)or None for o in D['own']];terr=D['terr'];NP=len(own);rng=np.random.default_rng(7)
def noise(c0,oct,seed,p=.55):
    r=np.random.default_rng(seed);out=np.zeros((H,W),np.float32);a=1
    for o in range(oct):
        c=c0*2**o;g=(r.random((c*4//7+2,c+2))*255).astype(np.uint8)
        out+=a*(np.asarray(Image.fromarray(g).resize((W,H),Image.BICUBIC),np.float32)/255-.5);a*=p
    return out
W=3000;H=2150;DY=500;TH=np.deg2rad(14);CX,CY=1180,640
Y,X=np.mgrid[0:H,0:W].astype(np.float32)
# today's map is turned, its north widened, its south tapered to a cape: src = the old point under each new one
def back(x,y):
    a=x-CX;b=y-DY-CY;u=a*np.cos(TH)+b*np.sin(TH);v=-a*np.sin(TH)+b*np.cos(TH)
    e=np.clip((u+100)/700,-1,1);n=np.clip(-v,0,None);q=np.clip(v-60,0,None)
    v2=np.where(v<0,v/(1.12+.14*e),np.where(v>60,60+q/(1.0-.10*e),v))
    k=np.clip(1-.00075*q,.5,1);c=-170
    return c+(u-.30*q-c)/k+CX,v2+CY
BX,BY=back(X+0,Y+0)
_t=cKDTree(np.c_[BX[::4,::4].ravel(),BY[::4,::4].ravel()]);_w=X[::4,::4].shape[1]
def fwd(x,y):
    i=_t.query((x,y))[1];return int(i%_w*4),int(i//_w*4)
inside=(BX>=0)&(BX<1999)&(BY>=0)&(BY<1249);_x=np.clip(BX,0,1999).astype(int);_y=np.clip(BY,0,1249).astype(int)
def grow(a,v):return np.where(inside,a[_y,_x],np.array(v,a.dtype))
land=grow(D['land'],False);el=grow(D['el'],0.);R=grow(D['R'],0.);par=grow(pid,-1);oldveg=grow(D['veg'],-1)
kept=np.isin(par,[i for i in range(NP) if own[i]])
Y,X=np.mgrid[0:H,0:W].astype(np.float32);wx=X+noise(14,6,1,.6)*75;wy=Y+noise(14,6,2,.6)*75
def poly(p,b=1):
    im=Image.new('L',(W,H));ImageDraw.Draw(im).polygon(p,fill=1);a=np.asarray(im)
    return a[np.clip(wy if b else Y,0,H-1).astype(int),np.clip(wx if b else X,0,W-1).astype(int)]>0
_nl=nd.label(land)[0];_mn=_nl==np.argmax(np.bincount(_nl.ravel())[1:])+1
def blob(p,g=0):   # a shape given in old points
    return poly([fwd(*q)for q in p])
# cut: a great bay in the north, an arm of the inner sea, a gulf on the south coast, a bight in the east
carve=blob([(1150,-120),(1270,-130),(1235,-20),(1295,60),(1275,140),(1205,235),(1150,215),(1215,120),(1205,60),(1140,-10)])|blob([(1150,470),(1215,470),(1195,400),(1130,335),(1085,350),(1120,410)])|blob([(1230,1250),(1420,1250),(1400,1060),(1330,985),(1285,1010),(1270,1100)])|blob([(1900,560),(1690,500),(1720,430),(1900,400)])|blob([(1750,1010),(1600,1010),(1660,935),(1790,890)])
carve&=~nd.binary_dilation(kept,iterations=16);land&=~carve
# add: a long cold headland in the northwest, a broad shoulder in the northeast, a hooked cape in the south
ARC=blob([(1580,85),(1700,60),(1850,160),(1960,70),(1935,-60),(2000,-150),(1960,-270),(1850,-345),(1720,-330),(1640,-250),(1540,-190),(1480,-90),(1560,-20)])
add=blob([(640,230),(840,150),(800,60),(690,-20),(590,-60),(520,-30),(545,40),(575,120)])|ARC|blob([(1020,1080),(1190,1080),(1180,1180),(1130,1235),(1010,1240),(1050,1180)])
ARC&=~carve;add&=~land&~carve;add&=~nd.binary_dilation(kept,iterations=6);land|=add
_l,_=nd.label(land);_z=np.bincount(_l.ravel());land&=~np.isin(_l,np.nonzero(_z<250)[0])
el=np.where(land,np.maximum(el,.03),0).astype(np.float32);R=np.where(land,R,0)
_i=nd.distance_transform_edt(par<0,return_distances=False,return_indices=True);par=np.where(land,par[_i[0],_i[1]],-1)
_f=(par<0)|kept|add;_px=np.clip(X+noise(16,2,91)*60,0,W-1).astype(int);_py=np.clip(Y+noise(16,2,92)*60,0,H-1).astype(int)
_i=nd.distance_transform_edt(_f,return_distances=False,return_indices=True);_q=par[_i[0],_i[1]][_py,_px];par=np.where(add&land,_q,par)
def tr(x,y,cx=2480,cy=870,nx=2555,ny=1150,g=np.deg2rad(27)):
    t=(y-cy)*.9;s_=(x-cx)*.9+85*(t/425.)**2-40*np.sin(t/170.);return int(nx+s_*np.cos(g)-t*np.sin(g)),int(ny+s_*np.sin(g)+t*np.cos(g))
CH=[fwd(*t)for t in[(1400,-150),(1500,-160),(1590,-120),(1670,-165),(1745,-135),(1820,-175),(1900,-140),(2060,-170)]]
PORT=fwd(1744,-119)
ell=lambda x,y,a,b,t=0:(((wx-x)*np.cos(t)+(wy-y)*np.sin(t))/a)**2+((-(wx-x)*np.sin(t)+(wy-y)*np.cos(t))/b)**2<1
new=np.zeros((H,W),np.uint8)
# south: torn off today's south coast, so its north shore is that coast moved south and turned a little
main=nd.label(land)[0];main=main==np.argmax(np.bincount(main.ravel())[1:])+1
a=np.deg2rad(-30);u=(X-1050-130);v=(Y-1500-300);sx=(1050+u*np.cos(a)+v*np.sin(a));sy=(1500-u*np.sin(a)+v*np.cos(a))
bot=np.array([np.nonzero(main[:,x])[0].max() if main[:,x].any() else -1 for x in range(W)],float)
xs=np.clip(sx,0,W-1).astype(int);edge_=bot[xs]
new[(sx>520)&(sx<1990)&(edge_>0)&(sy>edge_)&poly([(640,2200),(700,2050),(840,1950),(960,1860),(1150,1810),(1380,1720),(1560,1680),(1700,1610),(1850,1620),(2040,1570),(2070,1640),(1930,1720),(1960,1830),(1840,1930),(1690,1990),(1640,2200)])]=2
new[ell(640,1950,34,17,.7)|ell(2110,1780,34,15,-.6)|ell(2190,1690,17,12)]=2
# east: a closing ocean between; low west shore, a rift through the middle, a range on the far side
e=poly([tr(*t)for t in[(2320, 480), (2400, 400), (2560, 380), (2690, 470), (2730, 630), (2715, 790), (2745, 950), (2690, 1130), (2600, 1240), (2490, 1270), (2430, 1160), (2360, 1090), (2300, 970), (2360, 870), (2280, 770), (2230, 630)]])
def gap(pts,w0,w1):   # a rift that has let the sea in, wide at its mouth
    g=np.zeros((H,W),bool);n=len(pts)-1
    for i in range(n):
        (x0,y0),(x1,y1)=pts[i],pts[i+1];dx,dy=x1-x0,y1-y0;t=np.clip(((wx-x0)*dx+(wy-y0)*dy)/(dx*dx+dy*dy),0,1)
        g|=np.hypot(wx-x0-t*dx,wy-y0-t*dy)<w0+(w1-w0)*(i+t)/n
    return g
e&=~gap([tr(*t)for t in[(2480, 1330), (2500, 1160), (2530, 1030), (2500, 920)]],46,12);e&=~ell(*tr(2275,820),55,38)
new[e]=1;new[ell(*tr(2170,1010),20,36,.5)|ell(*tr(2190,700),17,24)|ell(*tr(2380,1300),26,17)]=1
# arc of volcanoes along the trench off today's east coast, threaded through the islands already there
arc=[(1925,170),(1938,330),(1932,400),(1912,455),(1908,750),(1916,810),(1918,880),(1912,940),(1935,1160),(1960,1215),(1995,1260)]
for k,(x,y) in enumerate(arc):x,y=fwd(x,y);new[ell(x,y,7+k%3*3,11+k%2*6,.2-.07*k)]=1
# hot spot on the ridge of the western ocean, and the trail it left
new[ell(215,465,66,38,.15)]=3
for x,y,r in((305,418,14),(352,394,9),(388,382,7)):new[ell(x,y,r*1.3,r)]=3
new[nd.binary_dilation(land,iterations=9)]=0
al=land|(new>0)
# coast by kind: drowned valleys in the cold north (ice), broken on the active east, smooth low plain in the west
sd=(nd.distance_transform_edt(al)-nd.distance_transform_edt(~al)).astype(np.float32);hill=nd.gaussian_filter(el,9)
lat=78.4-Y*.0416
ice=np.clip((lat-47)/6,0,1);east=np.clip((BX-1450)/250,0,1)*np.where(BX<2050,1,.4)
amp=6+13*ice+9*east+40*hill
al2=sd+noise(110,3,9)*amp*1.5+noise(44,2,10)*amp*1.2*ice>0
# inlets where ice reached the sea: short valleys running in from the shore
gx,gy=np.gradient(nd.gaussian_filter(sd,8))[1],np.gradient(nd.gaussian_filter(sd,8))[0]
r=np.random.default_rng(12);yy,xx=np.nonzero((np.abs(sd)<2)&(ice>.35));cut_=np.zeros((H,W),bool)
im=Image.new('L',(W,H));dr=ImageDraw.Draw(im)
used=[]
for i in r.permutation(len(yy)):
    x,y=float(xx[i]),float(yy[i])
    if any((x-a)**2+(y-b)**2<30**2 for a,b in used):continue
    used.append((x,y));L=r.integers(10,26)*(.4+.8*ice[int(y),int(x)]);n=0;t=r.uniform(-.5,.5)
    while n<L and 0<=int(y)<H and 0<=int(x)<W:
        w=2.6*(1-n/L)+.7;dr.ellipse((x-w,y-w,x+w,y+w),fill=1);q=np.array([gx[int(y),int(x)],gy[int(y),int(x)]]);q/=np.hypot(*q)+1e-6;t+=r.uniform(-.25,.25)
        x+=q[0]*np.cos(t)-q[1]*np.sin(t);y+=q[0]*np.sin(t)+q[1]*np.cos(t);n+=1
al2&=np.asarray(im)==0
al2&=~(nd.gaussian_filter(((R>260)&(sd<16)).astype(np.float32),3)>.28)     # drowned river mouths
# long sand bars with lagoons behind, on the quiet warm west and the low shore of the eastern land
sd2=nd.distance_transform_edt(~al2);low=((lat<44)&(BX<760)&(BX>560)&(hill<.12))|((X>2150)&(X<2420)&(lat<48))
bar=low&(sd2>7)&(sd2<10.5)&(noise(24,2,31)>.17);al2|=bar;newf0=new.copy()
l,n=nd.label(al2);s=np.bincount(l.ravel());al2&=~np.isin(l,np.nonzero(s<90)[0])
l,n=nd.label(~al2);s=np.bincount(l.ravel());al2|=np.isin(l,np.nonzero(s<140)[0])
cw=np.full((H,W),9e9,np.float32)
for i in range(len(CH)-1):
    (x0,y0),(x1,y1)=CH[i],CH[i+1];n=max(abs(x1-x0),abs(y1-y0))
    for k in range(0,n+1,3):
        t=k/n;px=x0+(x1-x0)*t;py=y0+(y1-y0)*t;w=8+26*abs((i+t)/(len(CH)-1)*2-1.05)**2.2;ys=slice(max(0,int(py)-110),int(py)+110);xs_=slice(max(0,int(px)-110),int(px)+110);cw[ys,xs_]=np.minimum(cw[ys,xs_],np.hypot(X[ys,xs_]-px,Y[ys,xs_]-py)-w)
_s=Image.new('L',(W,H));ImageDraw.Draw(_s).line([(766,552),(790,546),(825,550),(846,562),(862,590)],fill=1,width=9);al2&=~(np.asarray(_s)[np.clip(Y+noise(120,2,56)*8,0,H-1).astype(int),np.clip(X+noise(120,2,57)*8,0,W-1).astype(int)]>0)   # the sound that leads to Kongshavn
al2&=~(cw+noise(120,3,55)*9<0);al2|=(np.hypot(X-PORT[0],Y-PORT[1])<9)&(cw>1)
l,n=nd.label(al2);s=np.bincount(l.ravel());al2&=~np.isin(l,np.nonzero(s<90)[0])
sl=nd.label(~al2)[0];p0,p1=CH[0],CH[-1];one=sl[p0[1],p0[0]]==sl[p1[1],p1[0]]!=0
for q_ in(5,4,3,2):
    z=nd.label(nd.distance_transform_edt(~al2)[int(min(c[1]for c in CH))-40:int(max(c[1]for c in CH))+40,CH[1][0]:CH[-2][0]]>q_)[0]
    if set(np.unique(z[:,0]))&set(np.unique(z[:,-1]))-{0}:print('passage open, half width over',q_,'units');break
assert one,'the northern passage is closed'
ix=nd.distance_transform_edt(~al,return_distances=False,return_indices=True);new[ARC&land]=4;newf=np.where(al2,new[ix[0],ix[1]],0);parf=par[ix[0],ix[1]]
# mountains of the new lands, and the join of today's eastern ranges into one chain over the isthmus
dc=nd.distance_transform_edt(al2)
def ridge(pts,h,w,seed):
    i=Image.new('L',(W,H),255);ImageDraw.Draw(i).line(pts,fill=0,width=2);d=nd.distance_transform_edt(np.asarray(i)>0);d=np.abs(d+noise(22,4,seed)*w*.9);return h*np.exp(-(d/w)**1.6)*(1+noise(36,3,seed+50)*.8)
cap=np.clip(dc/18,0,1)*al2;ne=el.copy()
for p,h,w,s_ in[([tr(*t)for t in[(2660, 480), (2690, 650), (2675, 800), (2700, 960), (2640, 1130)]],.9,26,1),([fwd(*t)for t in[(1660,480),(1652,560),(1652,650),(1665,760)]],.38,13,2),([tr(*t)for t in[(2470, 870), (2490, 730), (2470, 630)]],.33,22,3),([(1050,2100),(1330,1950),(1560,1850),(1790,1690)],.4,32,4),([(200,465),(230,460)],.5,22,5),([fwd(*t)for t in[(800,70),(650,10)]],.4,24,6),([fwd(*t)for t in[(1500,120),(1330,30),(1290,-60)]],.5,22,7),([fwd(*t)for t in[(1560,170),(1740,60),(1880,-20),(1900,-90)]],.6,24,8),([fwd(*t)for t in[(1700,-260),(1800,-275),(1900,-240)]],.75,34,9),([fwd(*t)for t in[(1590,-40),(1660,-20)]],.45,20,10)]:ne=np.maximum(ne,ridge(p,h,w,s_)*cap)
ne=np.where(al2,np.maximum(ne,.02),0).astype(np.float32)
# rivers of the new lands: water runs down from every spot to the sea, on a grid of 4 units
S=4;gz=(newf>0)[::S,::S]&al2[::S,::S];gl=al2[::S,::S];GH,GW=gz.shape;hh=nd.gaussian_filter(ne,3)[::S,::S]+.006*dc[::S,::S]+noise(60,3,81)[::S,::S]*.12
low=np.full((GH,GW),np.inf);down=np.full((GH,GW,2),-1);order=[];heap=[]
for y,x in np.argwhere(~gl&nd.binary_dilation(gz)):low[y,x]=0;heapq.heappush(heap,(0.,int(y),int(x)))
while heap:
    e,y,x=heapq.heappop(heap)
    if gl[y,x]:order.append((y,x))
    for dy,dx in((0,1),(1,0),(0,-1),(-1,0),(1,1),(1,-1),(-1,1),(-1,-1)):
        a,b=y+dy,x+dx
        if 0<=a<GH and 0<=b<GW and gz[a,b] and low[a,b]==np.inf:low[a,b]=max(e+1e-4,hh[a,b]);down[a,b]=(y,x);heapq.heappush(heap,(low[a,b],a,b))
flow=np.where(gz,np.where(lat[::S,::S]>66,.45,.8),0.)
for y,x in reversed(order):
    a,b=down[y,x]
    if a>=0:flow[a,b]+=flow[y,x]
lines=[];big_=gz&(flow>60);seen=np.zeros((GH,GW),bool)
for y,x in sorted(map(tuple,np.argwhere(big_)),key=lambda t:flow[t]):
    if seen[y,x]:continue
    l=[]
    while y>=0:
        l.append((x*S,y*S,flow[y,x]*2.2))
        if not gl[y,x] or seen[y,x]:break
        seen[y,x]=True;y,x=down[y,x]
    if len(l)>=9:
        l=np.array(l,'f8');w=noise(300,2,82)[np.clip(l[:,1],0,H-1).astype(int),np.clip(l[:,0],0,W-1).astype(int)]
        l[:,:2]=nd.gaussian_filter1d(l[:,:2],1.2,axis=0,mode='nearest');l[1:-1,0]+=w[1:-1]*7;lines.append(l)
# rivers of the first map, bent with the land
k=0
for n in D['rivlen']:
    r=D['riv'][k:k+n];k+=n;q=np.array([fwd(x,y)for x,y,_ in r],'f8');q=nd.gaussian_filter1d(q,1.5,axis=0,mode='nearest');z=np.c_[q,r[:,2]]
    m=al2[np.clip(z[:,1],0,H-1).astype(int),np.clip(z[:,0],0,W-1).astype(int)];l,c=nd.label(m)
    for j in range(1,c+1):
        t=np.nonzero(l==j)[0]
        if len(t)>=6:lines.append(z[max(0,t[0]-1):t[-1]+2])
im=Image.new('F',(W,H));d=ImageDraw.Draw(im)
for l in sorted(lines,key=len):
    for a,b in zip(l[:-1],l[1:]):d.line((a[0],a[1],b[0],b[1]),fill=float(b[2]),width=2 if b[2]>700 else 1)
R=np.where(al2,np.asarray(im),0);pickle.dump(lines,open(O+'/riv.pkl','wb'));print('rivers',len(lines))
def rain(spin):
    S=4;g=nd.gaussian_filter(ne,5)[::S,::S];gl=al2[::S,::S];GH,GW=g.shape;la=78.4-np.arange(GH)*S*.0416
    def wind(g,gl):
        m=np.full(GH,.9);o=np.zeros((GH,GW))
        for x in range(1,GW):
            up=np.maximum(0,g[:,x]-g[:,x-1]);p=np.where(gl[:,x],m*np.clip(.0085+1.25*up,0,.4),0);m=np.clip(m-p*.8+np.where(gl[:,x],.0022,(1-m)*.045),0,1);m=nd.gaussian_filter1d(m,2);o[:,x]=p
        return o
    W_=wind(g,gl);E_=wind(g[:,::-1],gl[:,::-1])[:,::-1];
    if spin<0:W_,E_=E_,W_
    k=1/(1+np.exp((33-la)/2.5))[:,None]      # poleward of about 33 degrees: westerlies; below: trades
    belt=(.75+.25*np.exp(-((la-50)/12)**2)+.9*np.exp(-(la/9)**2)-.35*np.exp(-((la-25)/7)**2))[:,None]
    r_=((k+.25*(1-k))*W_+((1-k)+.25*k)*E_)*belt;r_=nd.gaussian_filter(r_,(6,6))/np.maximum(nd.gaussian_filter(gl.astype(float),(6,6)),.15);r_/=np.percentile(r_[gl],86)
    return np.clip(nd.zoom(r_.astype(np.float32),S,order=1)[:H,:W],0,1.3)
def veg(r_):
    wet=np.clip(r_*.8+.05+.35*np.exp(-nd.distance_transform_edt(R<200)/26)+noise(18,4,60)*.2,0,1.2);t=lat-ne*-0-0;tc=np.clip((60-lat)/52,0,1.3)+noise(8,3,61)*.1-ne*.35
    v=np.full((H,W),2,np.int8);v[wet<.42]=1;v[wet<.25]=0;v[wet>.64]=3;v[(wet>.5)&(tc<.30)]=4;v[(wet>.62)&(tc>.68)]=5;v[ne>.45]=7;v[~al2]=-1;return v
rf=rain(1);V=veg(rf)
v=np.where((oldveg>=0)&al2&(newf==0),oldveg,V);v=np.where((v<0)&al2,V,v)      # today's land keeps its ground
VAL=[fwd(1742,-92),fwd(1640,30),fwd(1820,60),fwd(1560,-100),fwd(1865,-75),fwd(1700,-190)]
vd=np.min([np.hypot(X-a_,Y-b_)for a_,b_ in VAL],0)+noise(60,3,71)*26
cold=al2&((newf==4)|(lat+noise(30,3,73)*5>66));v=np.where(cold,8,v);v=np.where(cold&(ne>.5)&(lat>66),9,v);v=np.where(cold&(ne>.45)&(v==8),7,v);v=np.where((newf==4)&(vd<24),2,v)
qx=X+noise(200,2,21)*22;qy=Y+noise(200,2,22)*22;out=np.full((H,W),-1);area=out.copy();N=0
seeds=[]
def middles(m,k,w=None):   # k points spread evenly over m, closer together where w is high
    yy,xx=np.nonzero(m);p=np.c_[qx[yy,xx],qy[yy,xx]];n=min(len(p),6000);j=rng.choice(len(p),n,replace=w is not None,p=None if w is None else w[yy,xx]/w[yy,xx].sum());q=p[j];c=q[rng.choice(n,k,replace=False)]
    for _ in range(25):
        o=cKDTree(c).query(q)[1];c=np.array([q[o==i].mean(0)if(o==i).any()else c[i]for i in range(k)])
    j=np.unique(cKDTree(p).query(c)[1]);return[(int(yy[a]),int(xx[a]))for a in j]
def cut(m,k,w=None):
    s=middles(m,k,w);seeds.extend(s);return len(s)
AREAS=NP
for i in range(NP):
    m=(newf==0)&al2&(parf==i);a=m.sum()
    if a<60:continue
    size=2300 if terr[i]in('Desert','Mountains')and not own[i]else 1050 if own[i]else 1450
    area[m]=i;cut(m,max(1,min(14,round(a/size))))
vd0=np.min([np.hypot(X-a_,Y-b_)for a_,b_ in[fwd(1742,-92),fwd(1640,30),fwd(1820,60),fwd(1560,-100),fwd(1865,-75),fwd(1700,-190)]],0)
for z,size,most in((1,1750,5),(2,2500,5),(3,1500,3),(4,0,6)):   # new lands: areas first, then provinces in them
    m=newf==z;n=36 if z==4 else round(m.sum()/size);wz=1/(12+np.clip(vd0,0,75))**2 if z==4 else None
    c=middles(m,max(1,round(n/most)));yy,xx=np.nonzero(m);t=cKDTree(np.array([(qx[a],qy[a])for a in c])).query(np.c_[qx[yy,xx],qy[yy,xx]])[1];share=np.bincount(t,weights=None if wz is None else wz[yy,xx]);share=share/share.sum()
    for j in range(len(c)):
        q=np.zeros((H,W),bool);q[yy[t==j],xx[t==j]]=True;area[q]=AREAS;cut(q,max(1,round(n*share[j])),wz);AREAS+=1
if (int(PORT[1]),int(PORT[0])) not in seeds:   # the harbour of the passage has a province to itself
    a=area[PORT[1],PORT[0]];near=min((s for s in seeds if area[s]==a),key=lambda s:np.hypot(s[0]-PORT[1],s[1]-PORT[0]));seeds[seeds.index(near)]=(int(PORT[1]),int(PORT[0]))
# borders grow out from the middles and stop at rivers and steep ground, so they follow both
gy_,gx_=np.gradient(nd.gaussian_filter(ne,2));cost=(1+9*np.clip(R/500,.25,1)*(R>90)+22*np.hypot(gx_,gy_)*4+noise(260,3,83)*.8).astype('f4');cost=np.maximum(cost,.3)
yy,xx=np.nonzero(al2);ix_=np.full((H,W),-1);ix_[yy,xx]=np.arange(len(yy));I=[];J=[];K=[]
for dy,dx,f in((0,1,1),(1,0,1),(1,1,1.414),(1,-1,1.414)):
    a=(slice(0,H-dy),slice(max(0,-dx),W-max(0,dx)));c=(slice(dy,H),slice(max(0,dx),W-max(0,-dx)));m=(ix_[a]>=0)&(ix_[c]>=0)&(area[a]==area[c]);I.append(ix_[a][m]);J.append(ix_[c][m]);K.append((f*(cost[a]+cost[c])/2)[m])
g_=coo_matrix((np.concatenate(K),(np.concatenate(I),np.concatenate(J))),(len(yy),)*2).tocsr();s_=[ix_[t]for t in seeds]
dist,_,src=dijkstra(g_,directed=False,indices=s_,min_only=True,return_predecessors=True);num=np.full(len(yy),-1);num[s_]=np.arange(len(seeds));num=np.where(np.isfinite(dist),num[np.maximum(src,0)],-1);out[yy,xx]=num
# pieces cut off by water, such as small islands, go to the nearest province of their area
l,n=nd.label(al2&(out<0),np.ones((3,3)));sa=area[tuple(np.array(seeds).T)];sp_=np.array(seeds)
for j,b in enumerate(nd.find_objects(l),1):
    y,x=np.nonzero(l[b]==j);y+=b[0].start;x+=b[1].start
    for a in np.unique(area[y,x]):
        k=np.nonzero(sa==a)[0];t=area[y,x]==a
        if a<0 or not len(k):d_,q=cKDTree(sp_).query((y[t].mean(),x[t].mean()));area[y[t],x[t]]=sa[q]
        else:q=k[np.argmin(np.hypot(sp_[k,0]-y[t].mean(),sp_[k,1]-x[t].mean()))]
        out[y[t],x[t]]=q
N=len(seeds);sz=np.bincount(out[al2],minlength=N);print('provinces',N,'areas',len(np.unique(sa)),'by zone',np.bincount(newf[tuple(sp_.T)]),'sizes',np.percentile(sz,[0,5,50,95,100]))
temp=np.where(newf==0,grow(D['temp'],0.),np.clip((60-lat)/52,0,1.05)).astype('f4');lake=grow(D['lake'],False)&al2&(newf==0);oldrain=grow(D['rain'],0.);rainfall=np.where((newf==0)&(oldrain>0),oldrain,rf);steep=np.where(newf==0,grow(D['steep'],False),ne>.4)&al2
ice=np.clip((lat+noise(20,4,75)*7-70.5)/1.5,0,1)*(~al2)*np.clip((cw-22)/25,0,1)   # sea that stays frozen; the passage does not
np.savez(O+'/stage.npz',land=al2,ice=ice.astype('f4'),el=ne,veg=v.astype('i1'),lake=lake,temp=temp,rain=rainfall.astype('f4'),steep=steep,R=R.astype('f4'),out=out.astype('i2'),area=area.astype('i2'),zone=newf,seeds=sp_,lat=lat[:,0],port=np.array(PORT),spots=np.array([fwd(*p)for p in[(np.nonzero(pid==i)[1].mean(),np.nonzero(pid==i)[0].mean())for i in range(NP)]]))
