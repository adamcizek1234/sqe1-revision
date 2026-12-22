import re,glob,sys
rows=[]
for f in sorted(glob.glob((sys.argv[2] if len(sys.argv)>2 else 'content')+'/*.md')):
    L=open(f).read().split('\n')
    for i,l in enumerate(L):
        if l.startswith('+ '):
            c=len(l)-2; w=[len(L[i+k])-2 for k in range(1,5)]
            rows.append((c-max(w),c/ (sum(w)/4),f,i+1))
big=[r for r in rows if r[0]>0]
print(len(big),[sum(r[0]>t for r in rows) for t in (0,5,10,15,20,30,40)], 'mean ratio',sum(r[1] for r in rows)/len(rows))
if len(sys.argv)>1:
    for d,_,f,n in rows:
        if d>int(sys.argv[1]):
            L=open(f).read().split('\n'); print(f[8:],n,L[n-2][-150:]); [print('  ',n+k,L[n-1+k]) for k in range(5)]
