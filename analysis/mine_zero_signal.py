import re, glob, csv, os, sys, statistics as st
R = r'C:/Users/drago/Documents/GitHub/ABC-biped/pc_controller'
def load_serial(p):
    T=[]; E=[]; kt=None
    for l in open(p,encoding='utf-8',errors='ignore'):
        f=l.split()
        if len(f)<3: continue
        try: t=float(f[0])/1000
        except: continue
        if f[1]=='<' and re.match(r'^T[A-Z]\d,',f[2]):
            a=f[2][4:].split(',')
            try: T.append((t,float(a[0])/10,float(a[1])/10))
            except: pass
        elif f[1]=='<' and f[2]=='ev' and len(f)>4 and f[3]=='seq': E.append((t,f[4],f[5] if len(f)>5 else '',f[6] if len(f)>6 else ''))
        elif f[1]=='<' and f[2]=='ev' and f[3]=='fallen': E.append((t,'fallen','',''))
        elif f[1]=='<' and f[2]=='pv' and f[3]=='k_trim': kt=float(f[4])
    return T,E,kt
def load_walkseq(d):
    T=[]; E=[]
    for r in csv.DictReader(open(d+'/telemetry.csv',encoding='utf-8',errors='ignore')):
        try: T.append((float(r['t_s']),float(r['pitch_deg']),float(r['roll_deg'])))
        except: pass
    for l in open(d+'/run_log.txt',encoding='utf-8',errors='ignore'):
        m=re.match(r'\s*([\d.]+)\s+< ev seq (\w+) (\d+)\s*(\w?)',l)
        if m: E.append((float(m.group(1)),m.group(2),m.group(3),m.group(4)))
        m=re.match(r'\s*([\d.]+)\s+< ev fallen',l)
        if m: E.append((float(m.group(1)),'fallen','',''))
    return T,E,None
def win(T,a,b): return [x for x in T if a<=x[0]<=b]
def mean(v): return sum(v)/len(v) if v else float('nan')
rows=[]
def steps(tag,grp,T,E,kt,note=''):
    for i,e in enumerate(E):
        if e[1]!='step': continue
        te=e[0]; side=e[3]; n=int(e[2])
        nxt=[x for x in E[i+1:] if x[1] in('landed','fallen','fail')]
        done = bool(nxt) and nxt[0][1]=='landed'
        pre=win(T,te-1.5,te); car=win(T,te+1.4,te+3.2); pk=win(T,te+0.9,te+2.3); hl=win(T,te+5,te+8); fn=win(T,te+10.6,te+11.3)
        if not pre or not pk: continue
        d=dict(tag=tag,grp=grp,n=n,side=side,done=done,kt=kt,note=note,
               pre_p=mean([x[1] for x in pre]),pre_r=mean([x[2] for x in pre]),
               car_r=mean([x[2] for x in car]) if done else float('nan'),
               fwd=max(x[1] for x in pk), back=min([x[1] for x in car]) if done and car else float('nan'),
               hl_p=mean([x[1] for x in hl]) if done else float('nan'), hl_r=mean([x[2] for x in hl]) if done else float('nan'),
               fn_p=mean([x[1] for x in fn]) if done else float('nan'), fn_r=mean([x[2] for x in fn]) if done else float('nan'))
        rows.append(d)
before={'203826':'','204134':'','204555':'','205235':'','205631':'','210042':'','210324':'','210809':'','211152':'','213214':'phr.35','213710':'lean.5','214331':'','215011':''}
for p in sorted(glob.glob(R+'/tests/logs_cam/first_walk_20261205_*_serial.log')):
    k=os.path.basename(p).split('_')[3]
    if k in before: T,E,kt=load_serial(p); steps(k[:4],'old',T,E,kt,before[k])
    elif k in('222740','223240'): T,E,kt=load_serial(p); steps(k[:4],'new',T,E,kt)
for d,ex in (('walkseq_20261205_224904',7),('walkseq_20261205_225823',None)):
    T,E,kt=load_walkseq(R+'/logs/'+d)
    n0=len(rows); steps(d[17:21],'new',T,E,kt)
    if ex: rows[:]=[r for r in rows[:n0]]+[r for r in rows[n0:] if r['n']!=ex]
keys=['pre_p','pre_r','car_r','fwd','back','hl_p','hl_r','fn_p','fn_r']
print('per step:'); print('run  n side done '+' '.join('%6s'%k for k in keys)+'  note')
for r in rows: print('%s %d  %s   %d   '%(r['tag'],r['n'],r['side'],r['done'])+' '.join('%+6.1f'%r[k] for k in keys)+'  '+r['grp']+' '+r['note'])
print()
for side in 'RL':
    print('stance',side,': mean (sd, n) old | new | difference / pooled sd')
    for k in keys:
        o=[r[k] for r in rows if r['side']==side and r['grp']=='old' and r[k]==r[k] and (r['note']=='' or side=='L')]
        w=[r[k] for r in rows if r['side']==side and r['grp']=='new' and r[k]==r[k]]
        if len(o)<2 or len(w)<2: continue
        so,sw=st.pstdev(o),st.pstdev(w); ps=((so*so*len(o)+sw*sw*len(w))/(len(o)+len(w)))**0.5
        print('  %-6s %+5.2f (%.2f, %2d) | %+5.2f (%.2f, %2d) | %+5.2f  d=%+.1f'%(k,mean(o),so,len(o),mean(w),sw,len(w),mean(w)-mean(o),(mean(w)-mean(o))/ps if ps else 0))
kt_o=[r['kt'] for r in rows if r['grp']=='old' and r['n']==1 and r['kt'] is not None]; kt_n=[r['kt'] for r in rows if r['grp']=='new' and r['n']==1 and r['kt'] is not None]
print('k_trim old',[round(x,2) for x in kt_o],'new',[round(x,2) for x in kt_n])
