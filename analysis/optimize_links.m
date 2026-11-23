%% optimize_links.m  -  minimum-mass sizing of the thigh and shin plates (Team ABC biped)
% Goal: lightest links that still meet every safety factor in the plan AND keep the robot from
% sagging sideways. Each link is a 40 mm wide x 5 mm thick PLA plate (CAD). Its weak direction is
% side-to-side (out of plane), and in single support the body weight acts 43.5 mm (shin) and 57.5 mm
% (thigh) to the side of the plates. So the design variables shape the MID-SPAN section:
%   w = web width (fore-aft) after cutting rounded scallops from both edges   [mm]
%   b = width of the two edge ribs                                          [mm]
%   d = how far the ribs stand out from the plate face (sideways)           [mm]
% The pivot ends (servo horns, screw patterns) stay as modelled.
% Units: N, mm, MPa.  Outputs: results_opt/ (summary, CSV, figure)

clear; close all; clc;
here = fileparts(mfilename('fullpath')); out = fullfile(here, 'results_opt'); if ~exist(out, 'dir'), mkdir(out); end
fid = fopen(fullfile(out, 'link_sizing_summary.txt'), 'w'); say = @(varargin) fprintf_both(fid, varargin{:});

%% Inputs
W   = 3.68;            % robot weight [N] (0.375 kg: ABS parts, kit Nano + Motor Carrier + 18650)
t   = 5.0;             % plate thickness as modelled [mm]
w0  = 40.0;            % plate width as modelled [mm]
E   = 1800;            % printed ABS modulus, conservative [MPa]
Sxy = 30;              % printed ABS tensile strength along layers (links printed flat) [MPa]
rho = 1.04e-3 * 0.85;  % effective printed ABS density for thin walls [g/mm3]
tauStall = 0.275e3;    % kit-class micro servo stall torque (2.8 kg cm) [N mm]
% Lateral lever arms: plate centre to the contact line under the body midline (single support)
eShin = 43.5; eThigh = 57.5;
% Segments along each link [mm]: (length at original section, length at optimized section)
% Shin: foot block 0-30 is stiff (rigid); 30-78 optimizable; 78-100 knee horn region (original)
% Thigh: 0-32 knee-servo mount (original); 32-95 optimizable (outer face is free); 95-100 hip boss
seg.shin  = struct('orig', 22, 'opt', 48, 'scal', 37);   % scal = length of the narrowed (scalloped) zone
seg.thigh = struct('orig', 37, 'opt', 63, 'scal', 40);
% Load cases on the out-of-plane moment (factor on W*e) and their target FoS (plan Rev B)
LC = struct('name', {'LC2 gait single support', 'LC3 footfall x2', 'LC6 fall x3'}, 'k', {1.05, 2.0, 3.0}, 'FoS', {3.3, 2.0, 1.2});
tiltMax = 1.5;         % allowed sideways tilt from link flex under body weight [deg]  (COM moves ~3.7 mm)
bMin = 1.6; dSlender = 6;   % printable rib: >= 4 perimeters of 0.4 mm, height/width <= 6

%% Section properties
function s = section(w, t, b, d)
  % web: x in [-w/2, w/2], y in [0, t];  ribs: x in [w/2-b, w/2] and mirror, y in [-d, 0]
  A1 = w*t; y1 = t/2; A2 = 2*b*d; y2 = -d/2;
  A = A1 + A2; yc = (A1*y1 + A2*y2)/A;
  Iout = w*t^3/12 + A1*(y1-yc)^2 + 2*(b*d^3/12) + A2*(y2-yc)^2;      % side-to-side bending
  cOut = max(t - yc, yc + d);
  xr = w/2 - b/2;
  Iin = t*w^3/12 + 2*(d*b^3/12 + b*d*xr^2);                           % in-plane (servo torque) bending
  s = struct('A', A, 'Iout', Iout, 'cOut', cOut, 'Iin', Iin, 'cIn', w/2);
end
S0 = section(w0, t, 0, 0);

%% Evaluate one link design
function r = evalLink(e, sg, w, b, d, W, t, w0, E, Sxy, rho, tauStall, LC, S0)
  S = section(w, t, b, d);
  M = W*e;                                            % static out-of-plane moment [N mm]
  r.tilt = rad2deg(M*(sg.orig/(E*S0.Iout) + sg.opt/(E*S.Iout)));
  r.fos = zeros(1, numel(LC));
  for i = 1:numel(LC)
    sig = max(LC(i).k*M*S.cOut/S.Iout, LC(i).k*M*S0.cOut/S0.Iout);   % worst of new mid and old ends
    r.fos(i) = Sxy/sig;
  end
  r.fosStall = Sxy/(tauStall*S.cIn/S.Iin);           % in-plane, servo stall (target 1.5)
  Pcr = pi^2*E*min(S.Iout, S.Iin)/100^2; r.buck = Pcr/(3*W);   % pinned-pinned, fall load
  % mass change vs original: scalloped zone loses web width; ribs run the optimized length
  r.dmass = rho*(-(w0 - w)*t*sg.scal + 2*b*d*sg.opt);
end

%% Original
for nm = ["shin", "thigh"]
  e = eShin; if nm == "thigh", e = eThigh; end
  r = evalLink(e, seg.(nm), w0, 0, 0, W, t, w0, E, Sxy, rho, tauStall, LC, S0);
  orig.(nm) = r;
  say('ORIGINAL %-5s: tilt %.2f deg | FoS %s | stall FoS %.1f | buckling x%.0f\n', nm, r.tilt, sprintf('%.1f ', r.fos), r.fosStall, r.buck);
end
say('Original total sideways tilt from link flex: %.2f deg (limit used here: %.1f deg)\n\n', orig.shin.tilt + orig.thigh.tilt, tiltMax);

%% Search: minimum total mass with all constraints met (both links share the tilt budget)
ws = 14:1:40; bs = [1.6 2.0 2.4 3.0]; ds = 0:0.5:12;
best = struct('m', inf);
cand = {};
for nm = ["shin", "thigh"]
  e = eShin; if nm == "thigh", e = eThigh; end
  L = [];
  for w = ws, for b = bs, for d = ds
    if d > 0 && d/b > dSlender, continue; end
    if d == 0 && b ~= bs(1), continue; end
    bb = b*(d > 0);
    r = evalLink(e, seg.(nm), w, bb, d, W, t, w0, E, Sxy, rho, tauStall, LC, S0);
    ok = all(r.fos >= [LC.FoS]) && r.fosStall >= 1.5 && r.buck >= 3;
    if ok, L(end+1,:) = [w bb d r.tilt r.dmass]; end %#ok<AGROW>
  end, end, end
  cand.(nm) = L;
end
for i = 1:size(cand.shin,1)
  ti = cand.shin(i,4); mi = cand.shin(i,5);
  okj = cand.thigh(:,4) + ti <= tiltMax;
  if ~any(okj), continue; end
  [mj, j] = min(cand.thigh(okj,5)); jj = find(okj); j = jj(j);
  if 2*(mi + mj) < best.m, best = struct('m', 2*(mi + mj), 'shin', cand.shin(i,:), 'thigh', cand.thigh(j,:)); end
end
if ~isfinite(best.m), error('No feasible design - relax tiltMax'); end
for nm = ["shin", "thigh"]
  v = best.(nm); e = eShin; if nm == "thigh", e = eThigh; end
  r = evalLink(e, seg.(nm), v(1), v(2), v(3), W, t, w0, E, Sxy, rho, tauStall, LC, S0);
  opt.(nm) = r; dims.(nm) = v(1:3);
  say('OPTIMIZED %-5s: web %.0f mm, ribs %.1f x %.1f mm | tilt %.2f deg | FoS %s | stall FoS %.1f | buckling x%.0f | mass change %+.1f g each\n', ...
      nm, v(1), v(2), v(3), r.tilt, sprintf('%.1f ', r.fos), r.fosStall, r.buck, r.dmass);
end
say('Total sideways tilt: %.2f deg (was %.2f). Mass change for 2 thighs + 2 shins: %+.1f g\n', ...
    opt.shin.tilt + opt.thigh.tilt, orig.shin.tilt + orig.thigh.tilt, best.m);

%% Trade-off curve: lightest design for each tilt limit
tl = 1.0:0.1:3.0; mm = nan(size(tl));
for k = 1:numel(tl)
  bm = inf;
  for i = 1:size(cand.shin,1)
    okj = cand.thigh(:,4) + cand.shin(i,4) <= tl(k);
    if any(okj), bm = min(bm, 2*(cand.shin(i,5) + min(cand.thigh(okj,5)))); end
  end
  mm(k) = bm;
end
f = figure('Position', [100 100 720 380], 'Color', 'w'); plot(tl, mm, '-', 'Color', [0 114 178]/255, 'LineWidth', 2); hold on;
plot(orig.shin.tilt + orig.thigh.tilt, 0, 'o', 'MarkerFaceColor', [213 94 0]/255, 'MarkerEdgeColor', 'w', 'MarkerSize', 8);
plot(opt.shin.tilt + opt.thigh.tilt, best.m, 's', 'MarkerFaceColor', [0 158 115]/255, 'MarkerEdgeColor', 'w', 'MarkerSize', 9);
yline(0, 'k:'); grid on; xlabel('Sideways tilt from link flex under body weight [deg]'); ylabel('Mass change, 4 links [g]');
title('Lightest link design vs stiffness limit (all safety factors met)'); legend({'Optimum for each limit', 'Current CAD', 'Chosen (1.5 deg)'}, 'Location', 'northeast');
exportgraphics(f, fullfile(out, 'fig_link_tradeoff.png'), 'Resolution', 150);
writematrix([dims.shin; dims.thigh], fullfile(out, 'link_dims_shin_thigh.csv'));
fclose(fid);

function fprintf_both(fid, varargin), fprintf(varargin{:}); fprintf(fid, varargin{:}); end
