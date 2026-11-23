import numpy as np, struct, json
def stl(p):
    b=open(p,'rb').read(); n=struct.unpack('<I',b[80:84])[0]
    a=np.frombuffer(b[84:84+50*n],dtype=np.dtype([('n','<3f4'),('v','<9f4'),('a','<u2')]))
    return a['v'].reshape(-1,3).astype(float)
v=stl('team_parts/micro_servo.STL')
T={d['name']:d for d in json.load(open('assembly_transforms.json',encoding='utf-8-sig'))}
for name,ax in [('ServoMotor 2-2',0),('ServoMotor 2-6',0),('ServoMotor 2-3',0),('ServoMotor 2-5',0)]:
    d=T[name]; R=np.array(d['rot']).reshape(3,3); t=np.array(d['pos'])
    if name in('ServoMotor 2-3','ServoMotor 2-5'): pass
    p=v@R+t
    print(name,'min',p.min(0).round(2),'max',p.max(0).round(2))
    # histogram along X: count of verts per 0.5 mm
    xs=np.round(p[:,0]*2)/2
    u,c=np.unique(xs,return_counts=True)
    print('  X levels:',' '.join(f'{a:.1f}:{b}' for a,b in zip(u,c) if b>20))
    # extreme along X both sides: Y,Z extents of points within 0.3mm of each extreme
    for side,xv in (('minX',p[:,0].min()),('maxX',p[:,0].max())):
        s=p[np.abs(p[:,0]-xv)<0.3]; print(f'  {side} {xv:.2f}: Y {s[:,1].min():.2f}..{s[:,1].max():.2f} Z {s[:,2].min():.2f}..{s[:,2].max():.2f}  centre ({s[:,1].mean():.2f},{s[:,2].mean():.2f})')
print('---- layers of 2-2 (X from thigh face outward)')
d=T['ServoMotor 2-2']; R=np.array(d['rot']).reshape(3,3); t=np.array(d['pos']); p=v@R+t
for x0 in np.arange(629.5,662,1.0):
    s=p[(p[:,0]>=x0)&(p[:,0]<x0+1)]
    if len(s): print(f'  X {x0:.1f}..{x0+1:.1f}: Y {s[:,1].min():.2f}..{s[:,1].max():.2f}  Z {s[:,2].min():.2f}..{s[:,2].max():.2f}  n={len(s)}')
print('---- layers of 2-3 (knee, from shin face)')
d=T['ServoMotor 2-3']; R=np.array(d['rot']).reshape(3,3); t=np.array(d['pos']); p=v@R+t
for x0 in np.arange(612.5,646,1.0):
    s=p[(p[:,0]>=x0)&(p[:,0]<x0+1)]
    if len(s): print(f'  X {x0:.1f}..{x0+1:.1f}: Y {s[:,1].min():.2f}..{s[:,1].max():.2f}  Z {s[:,2].min():.2f}..{s[:,2].max():.2f}  n={len(s)}')
