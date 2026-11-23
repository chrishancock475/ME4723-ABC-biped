%% cn_size_parts.m - minimum-mass sizing of the stable CN legs (rocker-tab foot, shin bar, thigh strap rib)
% Same approach as Chris's optimize_links.m: beam formulas pick the lightest sections that meet every safety
% factor and the stiffness limits; cn_voxel_fea_opt.m then checks the built parts with voxel FEA.
% Loads from results_rocker/loads.mat (W, peak knee torque). Units: N, mm, MPa.
clear; clc;
here = fileparts(mfilename('fullpath'));
L = load(fullfile(here, 'results_rocker', 'loads.mat'));
W = L.A.Mtot*9.81; e = 49.6;                 % weight; lever leg line -> midline (tab contact)
E = 1800; S = 30;                            % ABS modulus, strength along layers
tauStall = 0.343e3*1.5;                      % MG92B stall x1.5, as in the FEA load case [N mm]
tauWalk = max(abs([L.A.tK(:); 0]))*1e3;      % nominal-gait peak knee torque [N mm]
tauBrisk = 0.063e3;                          % brisk-gait peak knee torque (results_rocker summary)
M = W*e;                                     % sideways moment in single support [N mm]
FoS = struct('gait', 3.3, 'foot', 2.0, 'stall', 1.5, 'fall', 1.2);
tiltMax = 1.5; thighTilt = 0.10;             % deg; thigh value from the voxel FEA of CN's thigh
fid = fopen(fullfile(here, 'results_rocker', 'part_sizing.txt'), 'w'); say = @(varargin) fprintf_both(fid, varargin{:});
say('W = %.2f N, sideways moment W*e = %.0f N mm, knee torque walk %.0f / brisk %.0f / stall x1.5 %.0f N mm\n\n', W, M, tauWalk, tauBrisk, tauStall);

%% 1. Shin bar: t = lateral thickness, b = fore-aft width, constant section from s = 12 to 121.7 mm
% knee eye + stub 4.4 mm wide (CN's fork slot is only ~4.8 mm; CN's own 5.1 mm eye does not fit), stub 10 mm fore-aft
% from s = 5 to 12.5 mm; the eye disk adds a little
Lb = 122 - 12.5; Istub = 10*4.4^3/12; thStub = rad2deg(M*7.5/(E*Istub)) + 0.2;
best = []; bestA = inf;
for t = 4:0.5:12.4, for b = 6:0.5:14          % b >= 6 mm: printable and robust to handling
  Ilat = b*t^3/12; Isag = t*b^3/12;
  tilt = rad2deg(M*Lb/(E*Ilat)) + thStub;
  sLat = 2*M*(t/2)/Ilat;                       % footfall x2, sideways
  sStall = tauStall*(b/2)/Isag;                % knee stall x1.5 through the bar (fore-aft bending)
  sFall = 3*W*55*(b/2)/Isag;                   % fall onto the rocker tip, 55 mm lever
  ok = tilt + thighTilt <= tiltMax && S/sLat >= FoS.foot && S/sStall >= FoS.stall && S/sFall >= FoS.fall;
  if ok && t*b < bestA, bestA = t*b; best = [t b tilt sLat sStall sFall]; end
end, end
say('Shin bar: %.1f mm sideways x %.1f mm fore-aft (%.0f mm2; CN''s bar 5.4 x 10.2-15.2 = 55-82 mm2)\n', best(1), best(2), bestA);
say('  sideways tilt %.2f deg (+ thigh %.2f = %.2f, limit %.1f) | FoS footfall %.1f, stall %.1f, fall %.1f\n\n', ...
    best(3), thighTilt, best(3) + thighTilt, tiltMax, S/best(4), S/best(5), S/best(6));
shin = best;

%% 2. Rocker sole: thickness ts, 24.6 mm wide, cantilevered from the socket (x = +/-9) to the tip (55 mm)
for ts = 2.5:0.5:6
  I = 24.6*ts^3/12; Lc = 55 - 9;
  sFoot = 2*W*Lc*(ts/2)/I; sFall = 3*W*Lc*(ts/2)/I; d = 2*W*Lc^3/(3*E*I);
  if S/sFoot >= FoS.foot && S/sFall >= FoS.fall && d <= 0.5, break; end
end
say('Sole plate: %.1f mm thick (footfall FoS %.1f, fall FoS %.1f, tip deflection %.2f mm at 2W; limit 0.5 mm)\n', ts, S/sFoot, S/sFall, d);
say('  plus two 3 mm gusset ribs from the socket to the sole (stiffness of the rocker profile)\n\n');

%% 3. Tab: thickness tt, length 2*21 = 42 mm, cantilever from the foot's inner edge to 20 mm past the midline
Lt = (e - 12.3) + 20;                        % 57.3 mm
for tt = 2.5:0.5:6
  I = 42*tt^3/12; sTab = W*Lt*(tt/2)/I; sTab2 = 2*W*Lt*(tt/2)/I; d = W*Lt^3/(3*E*I);
  if S/sTab >= FoS.gait && S/sTab2 >= FoS.foot && d <= 1.0, break; end
end
say('Tab: %.1f mm thick, 42 x %.1f mm (weight on the tip: FoS %.1f, footfall FoS %.1f, tip deflection %.2f mm; limit 1 mm)\n\n', tt, Lt, S/sTab, S/sTab2, d);

%% 4. Thigh strap rib: strap 17.5 x 3.0 mm (s = 40..86 mm) + web 3 mm wide x h deep on its inner face
% knee deflection at brisk torque = strap part (beam) + rest of the thigh (from CN's voxel FEA: 1.50 mm total)
Is0 = 17.5*3^3/12; strap = @(I) tauBrisk*46*(23 + 6)/(E*I); rest = 1.50 - strap(Is0);
for h = 0:0.5:8
  Af = 17.5*3; Aw = 3*h; yc = (Af*0 + Aw*(-1.5 - h/2))/(Af + Aw);
  I = 17.5*3^3/12 + Af*yc^2 + 3*h^3/12 + Aw*(-1.5 - h/2 - yc)^2;
  dK = strap(I) + rest; c = max(1.5 - yc, 1.5 + h + yc); sSt = tauStall*c/I;
  if dK <= 1.0 && S/sSt >= FoS.stall, break; end
end
say('Thigh strap rib: 3 mm wide x %.1f mm deep along s = 40..84 mm (knee fore-aft flex at brisk torque %.2f mm, was 1.50; limit 1.0)\n', h, dK);
say('  stall stress in the strap %.1f MPa (FoS %.1f)\n', sSt, S/sSt);
sz = struct('shinT', shin(1), 'shinB', shin(2), 'ts', ts, 'tt', tt, 'rib', h);
save(fullfile(here, 'results_rocker', 'sizing.mat'), 'sz'); fclose(fid);
function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end
