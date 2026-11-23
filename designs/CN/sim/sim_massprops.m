% sim_massprops.m - rigid-body mass properties of the STABLE CN robot for the physics simulation
% Voxelises every component mesh of "BIPED ASSEMBLY CN stable" (assembly coordinates, CAD pose), assigns masses
% (printed ABS x fill, servos, kit electronics) and expresses each body in its joint frame in the STRAIGHT-LEG pose:
%   world/base axes: X forward, Y left, Z up; base origin on the hip axis at the body midline.
%   thigh frame origin = hip joint (0, +/-45.9, 0); shin frame origin = knee joint (0, +/-45.9, -L1).
% Output: sim_model.mat (masses, COMs, inertias about the frame origins, joint positions)
here = fileparts(mfilename('fullpath')); cn = fileparts(here); sa = fullfile(cn, 'stl_stable_assembly');
np = 'C:\Users\drago\Documents\ME4723 Biped Analysis\analysis\cad\new_parts';
h = 1.0; rhoABS = 1040;                                          % kg/m3
hip = [933.9 1379.2]; knee = [1001.1 1315.9]; uT = (knee - hip)/norm(knee - hip); uS = [0.96040 0.27860];
L1 = norm(knee - hip); Yj = 45.9;
nT = [-uT(2) uT(1)]; nS = [-uS(2) uS(1)];
toTorso = @(P) [-(P(:,3) - hip(2)), P(:,1), -(P(:,2) - hip(1))];
toThigh = @(P, s) [-((P(:,2:3) - hip)*nT.'), P(:,1) - s*Yj, -((P(:,2:3) - hip)*uT.')];
toShin  = @(P, s) [-((P(:,2:3) - knee)*nS.'), P(:,1) - s*Yj, -((P(:,2:3) - knee)*uS.')];
RB = [0 0 1; 0 -1 0; 1 0 0]; dz = 28.2;
rd = @(f) stlread(f);
B = struct();
% ---- torso ----
parts = {fullfile(sa, 'Chassis-1.stl'), [], [], 'abs', 0.75; fullfile(sa, 'MotorSideChassis-1.stl'), [], [], 'abs', 0.75;
         fullfile(sa, 'MirrorMotorSideChassis-3.stl'), [], [], 'abs', 0.75;
         fullfile(sa, 'ServoMotor_2-1.stl'), [], [], 'mass', 0.013; fullfile(sa, 'ServoMotor_2-2.stl'), [], [], 'mass', 0.013;
         fullfile(np, 'kit_18650.STL'), RB, [0 986.7 1363.6 + dz], 'mass', 0.053;
         fullfile(np, 'arduino_motor_carrier.STL'), RB, [0 993.0 1363.6 + dz], 'mass', 0.035;
         fullfile(np, 'arduino_nano33iot.STL'), RB, [0 1006.4 1363.1 + dz], 'mass', 0.005};
[m, c, I] = deal(0, [0 0 0], zeros(3));
for k = 1:size(parts, 1)
  TR = rd(parts{k,1}); P = TR.Points; if ~isempty(parts{k,2}), P = P*parts{k,2} + parts{k,3}; end
  [mk, ck, Ik] = voxMass(toTorso(P), TR.ConnectivityList, h, parts{k,4}, parts{k,5}, rhoABS);
  [m, c, I] = addBody(m, c, I, mk, ck, Ik);
end
% kill switch + wiring/misc 25 g at the chassis centroid (as in the analysis)
[m, c, I] = addBody(m, c, I, 0.025, [16.3 0 -21.6]/1000, zeros(3));
B.torso = struct('m', m, 'c', c, 'I', I);
% ---- legs (s = +1 left = +x in the assembly) ----
sides = {'L', 1, 'Thigh_stable-2', 'ServO2_Stabilizer-1', 'CN_shin_bar_stable-1', 'CN_rocker_tab_foot-1';
         'R', -1, 'Thigh_stable-1', 'ServO2_Stabilizer-2', 'CN_shin_bar_stable-2', 'CN_rocker_tab_foot-2'};
for k = 1:2
  s = sides{k,2};
  % thigh: printed plates + rib (ABS x 0.85), knee-servo body 13 g, horn plate
  TR = rd(fullfile(sa, [sides{k,3} '.stl'])); [Pp, Tp, Ps, Tsv] = splitServo(TR, hip, uT);
  [m, c, I] = voxMass(toThigh(Pp, s), Tp, h, 'abs', 0.85, rhoABS);
  [m2, c2, I2] = voxMass(toThigh(Ps, s), Tsv, h, 'mass', 0.013, rhoABS); [m, c, I] = addBody(m, c, I, m2, c2, I2);
  TR = rd(fullfile(sa, [sides{k,4} '.stl']));
  [m2, c2, I2] = voxMass(toThigh(TR.Points, s), TR.ConnectivityList, h, 'abs', 0.85, rhoABS); [m, c, I] = addBody(m, c, I, m2, c2, I2);
  B.(['thigh' sides{k,1}]) = struct('m', m, 'c', c, 'I', I);
  % shin bar + rocker tab foot (ABS x 0.70) + 1.5 g steel knee pin at the knee
  P = []; T = [];
  for nm = sides(k, 5:6)
    TR = rd(fullfile(sa, [nm{1} '.stl'])); T = [T; TR.ConnectivityList + size(P,1)]; P = [P; TR.Points]; %#ok<AGROW>
  end
  [m, c, I] = voxMass(toShin(P, s), T, h, 'abs', 0.70, rhoABS);
  [m, c, I] = addBody(m, c, I, 0.0015, [0 0 0], zeros(3));
  B.(['shin' sides{k,1}]) = struct('m', m, 'c', c, 'I', I);
end
B.L1 = L1/1000; B.L2 = 0.1514; B.R = B.L1 + B.L2; B.Yj = Yj/1000;
B.arcHalf = 0.055; B.tabT = 0.021; B.wHalf = 0.0123; B.tabIn = (Yj + 20)/1000;   % tab reaches 20 mm past the midline
mt = B.torso.m + B.thighL.m + B.thighR.m + B.shinL.m + B.shinR.m;
fprintf('torso %.1f g, COM (%.1f, %.1f, %.1f) mm\n', 1e3*B.torso.m, 1e3*B.torso.c);
for f = {'thighL', 'thighR', 'shinL', 'shinR'}
  b = B.(f{1}); fprintf('%-6s %.1f g, COM (%.1f, %.1f, %.1f) mm, Iyy about COM %.2e kg m2\n', f{1}, 1e3*b.m, 1e3*b.c, b.I(2,2));
end
fprintf('total %.1f g\n', 1e3*mt);
save(fullfile(here, 'sim_model.mat'), 'B');

function [m, c, I] = addBody(m1, c1, I1, m2, c2, I2)
% combine two bodies; I = inertia about each body's COM -> combined COM
  m = m1 + m2; if m == 0, c = [0 0 0]; I = zeros(3); return; end
  c = (m1*c1 + m2*c2)/m;
  sh = @(mm, d) mm*(dot(d,d)*eye(3) - d(:)*d(:).');
  I = I1 + sh(m1, c1 - c) + I2 + sh(m2, c2 - c);
end

function [m, c, I] = voxMass(P, T, h, mode, val, rho)
% voxelise (mm in) -> mass [kg], COM [m], inertia about COM [kg m2]
  X = voxCenters(P, T, h);
  if strcmp(mode, 'abs'), m = size(X,1)*(h*1e-3)^3*rho*val; else, m = val; end
  X = X/1000; c = mean(X, 1); d = X - c; mk = m/size(X,1);
  I = mk*[sum(d(:,2).^2 + d(:,3).^2), -sum(d(:,1).*d(:,2)), -sum(d(:,1).*d(:,3));
          -sum(d(:,1).*d(:,2)), sum(d(:,1).^2 + d(:,3).^2), -sum(d(:,2).*d(:,3));
          -sum(d(:,1).*d(:,3)), -sum(d(:,2).*d(:,3)), sum(d(:,1).^2 + d(:,2).^2)];
end

function X = voxCenters(P, T, h)
  [Pu, ~, ic] = uniquetol(P, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(T);
  G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G); fc = comp(T(:,1));
  lo = floor(min(Pu)/h)*h - h; hi = ceil(max(Pu)/h)*h + h;
  gx = lo(1)+h/2:h:hi(1); gy = lo(2)+h/2:h:hi(2); gz = lo(3)+h/2:h:hi(3); V = false(numel(gx), numel(gy), numel(gz));
  for cc = unique(fc)
    Tc = T(fc == cc, :); if size(Tc,1) < 4, continue; end
    A = Pu(Tc(:,1),:); B = Pu(Tc(:,2),:); C = Pu(Tc(:,3),:);
    dd = (B(:,2)-A(:,2)).*(C(:,3)-A(:,3)) - (C(:,2)-A(:,2)).*(B(:,3)-A(:,3));
    for j = 1:numel(gy), for k = 1:numel(gz)
      y = gy(j) + 1e-7; z = gz(k) + 2e-7;
      l1 = ((B(:,2)-y).*(C(:,3)-z) - (C(:,2)-y).*(B(:,3)-z))./dd; l2 = ((C(:,2)-y).*(A(:,3)-z) - (A(:,2)-y).*(C(:,3)-z))./dd; l3 = 1 - l1 - l2;
      hit = l1 >= 0 & l2 >= 0 & l3 >= 0 & abs(dd) > 1e-12; if ~any(hit), continue; end
      xs = uniquetol(sort(l1(hit).*A(hit,1) + l2(hit).*B(hit,1) + l3(hit).*C(hit,1)), 1e-6);
      for q = 1:2:numel(xs)-1, V(gx > xs(q) & gx < xs(q+1), j, k) = true; end
    end, end
  end
  [I, J, K] = ind2sub(size(V), find(V)); X = [gx(I).' gy(J).' gz(K).'];
end

function [Pp, Tp, Ps, Ts] = splitServo(TR, hip, u)
% printed thigh shells vs the 7.5 cm3 knee-servo shell (entirely above the hip)
  [P, ~, ic] = uniquetol(TR.Points, 1e-6, 'ByRows', true, 'DataScale', 1); T = ic(TR.ConnectivityList);
  G = graph([T(:,1); T(:,2); T(:,3)], [T(:,2); T(:,3); T(:,1)]); comp = conncomp(G); fc = comp(T(:,1)); isS = false(size(T,1),1);
  for c = 1:max(fc)
    idx = unique(T(fc == c, :)); s = (P(idx,2:3) - hip)*u.';
    if max(s) < -5 && numel(idx) > 300, isS(fc == c) = true; end
  end
  Pp = P; Tp = T(~isS,:); Ps = P; Ts = T(isS,:);
end
