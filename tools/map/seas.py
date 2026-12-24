"""World map, step 3: the sea. python3 seas.py GAME (about a minute). Needs map/provinces.png and data/provinces.json.
Divides the open sea into tiles and measures the ways of ships. Writes map/seas.png, map/seas_fine.png, data/sea_tiles.json and data/sea.json.
sea_names.json: names and the spots they belong to. Tiles without one are named after the nearest coast. Names in data/sea_tiles.json can be changed freely, but are lost when this runs again."""
import sys,json,re,os,cv2,numpy as np,province_numbers as pn
from multiprocessing import Pool
from PIL import Image
from scipy import ndimage as nd
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import dijkstra
G=sys.argv[1];N=100;S=4   # tiles, and map units in one cell of the grid that ships are measured on
prov=pn.read(G+'/map/provinces.png');H,W=prov.shape;big=prov==pn.SEA;l,_=nd.label(big);big=l==np.bincount(l.ravel())[1:].argmax()+1
f=big.astype('f4');f=np.pad(f,((0,-H%S),(0,-W%S)),mode='edge');h,w=f.shape[0]//S,f.shape[1]//S;s=f.reshape(h,S,w,S).mean((1,3))>=.5
l,_=nd.label(s);s=l==np.bincount(l.ravel())[1:].argmax()+1;ix=np.arange(h*w).reshape(h,w)
coast=nd.distance_transform_edt(np.pad(s,1,constant_values=True))[1:-1,1:-1]*S/2;scale=np.clip(coast/26,.55,2.2)   # smaller tiles near land
def graph(cost):
    I=[];J=[];V=[]
    for dy,dx,k in((0,1,1),(1,0,1),(1,1,1.414),(1,-1,1.414)):
        a=(slice(0,h-dy),slice(max(0,-dx),w-max(0,dx)));c=(slice(dy,h),slice(max(0,dx),w-max(0,-dx)));m=s[a]&s[c];I.append(ix[a][m]);J.append(ix[c][m]);V.append((k*(cost[a]+cost[c])/2)[m])
    return coo_matrix((np.concatenate(V),(np.concatenate(I),np.concatenate(J))),(h*w,)*2).tocsr()
near_=graph(1/scale);plain=graph(np.ones((h,w)))
def far(a):return dijkstra(a[0],directed=False,indices=a[1]).astype('f4')
def split(pool,g,seeds):return np.concatenate(pool.map(far,[(g,list(q))for q in np.array_split(seeds,4)if len(q)]))
def owners(seeds):
    _,_,src=dijkstra(near_,directed=False,indices=seeds,min_only=True,return_predecessors=True);n=np.full(h*w,-1);n[seeds]=np.arange(len(seeds));return np.where(s.ravel(),n[np.maximum(src,0)],-1).reshape(h,w)
def main():
    sea=s.ravel();seeds=[int(np.argmax(np.where(sea,coast.ravel(),-1)))];d=far((near_,seeds))[0]
    while len(seeds)<N:k=int(np.where(sea,d,-1).argmax());seeds.append(k);d=np.minimum(d,far((near_,[k]))[0])
    for _ in range(8):   # move each middle to the middle of its tile
        own=owners(seeds)
        for t in range(N):y,x=np.nonzero(own==t);q=np.argmin((y-y.mean())**2+(x-x.mean())**2);seeds[t]=int(ix[y[q],x[q]])
    seeds.sort(key=lambda k:k%w);own=owners(seeds)   # numbered from west to east
    # the picture: grown a little under the land, so that coasts have no gaps
    fine=np.repeat(np.repeat(own,2,0),2,1)[:H//2,:W//2];gap,near=nd.distance_transform_edt(fine<0,return_indices=True);fine=np.where(gap<=9,fine[near[0],near[1]],-1);full=np.where(fine<0,pn.SEA,fine).astype('u2')
    Image.fromarray(np.dstack([full&255,full>>8,np.where(full==pn.SEA,255,0)]).astype('u1')).save(G+'/map/seas.png')
    pn.write_packed(G+'/map/seas_fine.png',pn.smooth(cv2.resize(full,None,fx=4,fy=4,interpolation=cv2.INTER_NEAREST),(15,21,21,13)))
    js=json.load(open(G+'/data/provinces.json'))['provinces'];name={p['number']:k for k,p in js.items()}
    # a harbour for every province with enough shore: the cell of sea next to the middle of it
    small=cv2.resize(prov,(W//2,H//2),interpolation=cv2.INTER_NEAREST);_,to=nd.distance_transform_edt(~s,return_indices=True);shore=nd.binary_dilation(big,iterations=3)&(prov!=pn.SEA);yy,xx=np.nonzero(shore);num=prov[yy,xx];at={}
    order=np.argsort(num,kind='stable');yy,xx,num=yy[order],xx[order],num[order];ids,start,cnt=np.unique(num,return_index=True,return_counts=True)
    for n,a,c in zip(ids,start,cnt):
        if c<12:continue
        y,x=yy[a:a+c],xx[a:a+c];q=np.argmin((y-y.mean())**2+(x-x.mean())**2);cy,cx=y[q]//S,x[q]//S;at[int(n)]=int(ix[to[0][cy,cx],to[1][cy,cx]])
    order=[n for n in(p['number']for p in js.values())if n in at];ports=[at[n]for n in order]
    with Pool(4)as pool:D=split(pool,plain,ports+seeds)*S
    k=len(ports);P=D[:k][:,ports];west=D[:k][:,ix[:,0][s[:,0]]].min(1);assert np.isfinite(P).all()
    J=lambda v:json.dumps(v,ensure_ascii=False);head=json.load(open(G+'/data/sea.json'))['_help'];P=np.maximum(np.round((P+P.T)/2).astype(int),np.where(np.eye(k)>0,0,4))
    open(G+'/data/sea.json','w').write('{\n  "_help": %s,\n  "coasts": %s,\n  "to_west_edge": %s,\n  "distance": [\n%s\n  ]\n}\n'%(J(head),J([name[n]for n in order]),J(np.round(west).astype(int).tolist()),',\n'.join('    '+json.dumps(r,separators=(',',':'))for r in P.tolist())))
    adj=[set()for _ in range(N)]
    for a,c in((own[:-1],own[1:]),(own[:,:-1],own[:,1:])):
        m=(a!=c)&(a>=0)&(c>=0)
        for p,q in set(zip(a[m].tolist(),c[m].tolist())):adj[p].add(q);adj[q].add(p)
    mid=np.array([((k_%w+.5)*S,(k_//w+.5)*S)for k_ in seeds]);names={}
    want=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'sea_names.json')))
    for n,(x,y)in sorted(want.items(),key=lambda t:np.hypot(*(mid-t[1]).T).min()):
        cy,cx=min(h-1,max(0,y//S)),min(w-1,max(0,x//S));t=own[to[0][cy,cx],to[1][cy,cx]]
        if t in names:t=min((t for t in range(N)if t not in names),key=lambda t:np.hypot(*(mid[t]-(x,y))))
        if np.hypot(*(mid[t]-(x,y)))<260:names[t]=n
    used=set(names.values());cen=np.array([js[name[n]]['center']for n in order])
    for t in range(N):
        if t in names:continue
        d=np.hypot(*(cen-mid[t]).T);kind=('%s Coast','%s Sound','%s Bank')if d.min()<90 else('The %s Sea','Outer %s Sea','The %s Deep')
        names[t]=next(q for j in np.argsort(d)for q in[kind[t%3]%js[name[order[j]]]['name']]if q not in used);used.add(names[t])
    key=[re.sub('[^a-z]+','_',names[t].lower().replace("'",'')).strip('_')for t in range(N)];assert len(set(key))==N
    lies=own.ravel()[ports];T=D[k:];rows=[]
    for t in range(N):rows.append(f'{J(key[t])}: '+J(dict(name=names[t],number=t,center=mid[t].round().astype(int).tolist(),neighbours={key[j]:round(float(T[t][seeds[j]]))for j in sorted(adj[t])},coasts={name[order[i]]:round(float(T[t][ports[i]]))for i in np.nonzero(lies==t)[0]})))
    head=json.load(open(G+'/data/sea_tiles.json'))['_help'].replace('make_seas.py','tools/map/seas.py');open(G+'/data/sea_tiles.json','w').write('{\n"_help": '+J(head)+',\n"tiles": {\n'+',\n'.join(rows)+'\n}}\n')
    print('tiles',N,'coasts',k,'harbours without a way',[a for a,p in js.items()if'harbour'in p['known_for']and p['number']not in at],'most coasts in a tile',np.bincount(lies).max(),names)
if __name__=='__main__':main()
