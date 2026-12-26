"""World map, step 2: numbers and measurements. python3 provinces.py GAME WORK (about 20 seconds). Needs step 1.
Writes map/provinces.png, and WORK/geo.json: for each number its middle, neighbours, coast and what its land is like.
If data/provinces.json has the same provinces, their center, neighbours and km2 are brought up to date there, and data/land.json too.
Provinces 0 to 239 are the main province of each area of the first map, so their numbers and ids stay the same."""
import numpy as np,json,sys,re
from PIL import Image
from scipy import ndimage as nd
G,O=sys.argv[1:3];z=np.load(O+'/stage.npz');out=z['out'].astype(int);area,land,el,veg,zone,seeds,spots=[z[k]for k in('area','land','el','veg','zone','seeds','spots')];H,W=out.shape;OLD=len(spots)
KM=4.6   # Kilometres in one map unit.
GROUND=['desert','steppe','grassland','forest','pine_forest','jungle','marsh','mountains','tundra','ice']
HARBOUR=set(json.load(open(G+'/tools/map/harbours.json')))   # numbers whose main province has to lie on the coast
own=area[tuple(seeds.T)];n=len(seeds);size=np.bincount(out[land],minlength=n)
for i in np.nonzero(size<200)[0]:   # specks join a neighbour of the same area
    k=[j for j in np.nonzero(own==own[i])[0] if j!=i and size[j]>=200]
    if k:j=min(k,key=lambda j:np.hypot(*(seeds[j]-seeds[i])));out[out==i]=j;size[j]+=size[i];size[i]=0
l,_=nd.label(~land);sea=l==np.bincount(l.ravel())[1:].argmax()+1;near=nd.binary_dilation(sea,iterations=3);shore=np.bincount(out[near&land],minlength=n)
dt=np.full((H,W),0.,'f4');box=nd.find_objects(out+1);mid={}
for i,b in enumerate(box):
    if b is None or not size[i]:continue
    m=np.pad(out[b]==i,1);d=nd.distance_transform_edt(m)[1:-1,1:-1];y,x=np.nonzero(m[1:-1,1:-1]);c=np.argmax(np.minimum(d[y,x],14)-.35*np.hypot(y-y.mean(),x-x.mean()));mid[i]=(int(x[c]+b[1].start),int(y[c]+b[0].start))
first=int(z['first'])if 'first' in z else n   # what isles.py added comes last, so that everything before it keeps its number
number={};free=OLD
for a in range(own.max()+1):
    k=[i for i in mid if own[i]==a and i<first]
    if a<OLD and k:
        c=[i for i in k if shore[i]>=12] if a in HARBOUR else k;assert c,a
        m=min(c,key=lambda i:np.hypot(*(np.array(mid[i])-spots[a])));number[m]=a;k.remove(m)
    for i in k:number[i]=free;free+=1
for i in sorted(i for i in mid if i>=first):number[i]=free;free+=1
t=np.full(n,65535);
for i,v in number.items():t[i]=v
P=np.where(land,t[np.maximum(out,0)],65535)
Image.fromarray(np.dstack([P&255,P>>8,np.where(P==65535,255,0)]).astype('u1')).save(G+'/map/provinces.png')
N=free;ok=land;ids=P[ok];cnt=np.maximum(np.bincount(ids,minlength=N),1);mean=lambda a:np.bincount(ids,np.asarray(a,float)[ok],minlength=N)/cnt
kind=np.array([mean(veg==k)for k in range(10)]);trees=kind[3]+kind[4]+kind[5];rain,steep,high=mean(z['rain']),mean(z['steep']),mean(el);river=np.zeros(N);np.maximum.at(river,ids,z['R'][ok])
touch={}
for a,b in((P[:,:-1],P[:,1:]),(P[:-1],P[1:])):
    m=(a!=b)&(a!=65535)&(b!=65535);q,c=np.unique(np.sort(np.c_[a[m],b[m]],1),axis=0,return_counts=True)
    for(x,y),v in zip(q.tolist(),c.tolist()):touch[x,y]=touch.get((x,y),0)+v
nb={i:[]for i in range(N)}
for(x,y),v in sorted(touch.items()):
    if v>=5:nb[x].append(y);nb[y].append(x)
geo={}
for i,v in sorted(number.items(),key=lambda t:t[1]):
    g=GROUND[int(kind[:,v].argmax())]
    if g not in('mountains','ice') and .2<high[v] and steep[v]>.25:g='hills'
    geo[v]=dict(center=list(mid[i]),neighbours=nb[v],area=int(own[i]),zone=int(zone[mid[i][1],mid[i][0]]),coast=int(shore[i]),ground=g,size=float(cnt[v]),trees=round(float(trees[v]),3),wet=round(float(kind[6][v]),3),steep=round(float(steep[v]),3),rain=round(float(rain[v]),3),high=round(float(high[v]),3),river=round(float(river[v])),lat=round(float(z['lat'][mid[i][1]]),1))
px,py=z['port'];geo[int(P[py,px])]['port']=True
json.dump(geo,open(O+'/geo.json','w'))
print('provinces',len(geo),'coasts',sum(g['coast']>=12 for g in geo.values()),'alone on land',sum(not g['neighbours']for g in geo.values()),{g:sum(v['ground']==g for v in geo.values())for g in GROUND+['hills']})
f=G+'/data/provinces.json';text=open(f).read();ps=json.loads(text)['provinces']
if {p['number']for p in ps.values()}==set(geo):   # the same provinces: only the measurements may have changed
    name={p['number']:k for k,p in ps.items()};lines=text.split('\n');cur=None
    for j,s in enumerate(lines):
        m=re.search(r'"number": (\d+)',s)
        if m:cur=geo[int(m[1])];s=re.sub(r'"km2": \d+','"km2": %d'%round(cur['size']*KM*KM),s);s=re.sub(r'"center": \[.*?\]','"center": '+json.dumps(cur['center']),s)
        if cur:s=re.sub(r'"neighbours": \[.*?\]',lambda _:'"neighbours": '+json.dumps([name[q]for q in cur['neighbours']]),s)
        lines[j]=s
    open(f,'w').write('\n'.join(lines))
    f=G+'/data/land.json';head=open(f).read();a=head.index('"provinces": {');rows=',\n'.join('    %s: %s'%(json.dumps(k),json.dumps({q:geo[p['number']][q]for q in('size','trees','wet','steep','rain')}))for k,p in ps.items())
    open(f,'w').write(head[:a]+'"provinces": {\n'+rows+'\n  }\n}\n')
else:print('data/provinces.json has other provinces than this map; it was left alone')
