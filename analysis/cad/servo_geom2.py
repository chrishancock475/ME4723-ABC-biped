import numpy as np, struct, json
exec(open('servo_geom.py').read().split("for name,ax")[0])
for name in ['ServoMotor 2-2','ServoMotor 2-3','ServoMotor 2-6','ServoMotor 2-5']:
    d=T[name]; R=np.array(d['rot']).reshape(3,3); t=np.array(d['pos']); p=v@R+t
    u,c=np.unique(np.round(p[:,0],2),return_counts=True)
    print(name, ' '.join(f'{a:.2f}:{b}' for a,b in zip(u,c) if b>=15))
c=json.load(open('assembly_transforms.json',encoding='utf-8-sig'))
