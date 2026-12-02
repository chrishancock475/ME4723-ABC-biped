import numpy as np,glob,sys
f=sys.argv[1] if len(sys.argv)>1 else sorted(glob.glob('pc_controller/tests/logs_cam/first_walk_2026120*_bb.csv'))[-1]; print(f)
D=np.genfromtxt(f,delimiter=',',names=True); t=D['t_s']
print('robot_ms %d..%d  right knee mean %.0f  roll mean %.1f  pitch %.1f..%.1f'%(D['robot_ms'][0],D['robot_ms'][-1],D['qRk'].mean(),D['roll_deg'].mean(),D['pitch_deg'].min(),D['pitch_deg'].max()))
for a,b in ((0,1.2),(1.2,2.56)):
    seg=(t>=a)&(t<b)
    def comp(x,f0):
        x=x[seg]-np.polyval(np.polyfit(t[seg],x[seg],1),t[seg]); return 2*np.mean(x*np.exp(-2j*np.pi*f0*t[seg]))
    fs=np.arange(2.0,30.01,0.05); A=[abs(comp(D['duLk'],f0)) for f0 in fs]; f0=fs[int(np.argmax(A))]
    print(f"t {a}-{b}: stance knee correction p-p {np.ptp(D['duLk'][seg]):5.2f} deg, hip {np.ptp(D['duLh'][seg]):5.2f}; rate p-p {np.ptp(D['rate_dps'][seg]):5.1f}; pitch p-p {np.ptp(D['pitch_deg'][seg]):4.2f}; strongest knee line {f0:.2f} Hz amp {max(A):.2f}")
