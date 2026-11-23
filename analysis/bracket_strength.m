function R = bracket_strength(designs)
% BRACKET_STRENGTH  Strength of the battery drop bracket when the robot SITS on its battery (whole weight through
% the battery holder into the bracket), design load = 1.5 x robot weight, for bracket v3 and candidate upgrades.
%
% Model (fore-aft plane, Z-Y; the weak direction of the 2 mm struts): 2D frame of Euler-Bernoulli beams (N, mm, MPa).
%   - long plate (top) bears on the chassis floor and is screwed to it: strut tops clamped;
%   - two struts (20 mm wide in X, t thick in Z) at Z +-11 from Y -3 to Y -64; gussets modelled as a thicker
%     section over their length at the strut ends;
%   - small plate (bottom): beam 20 (X) x 3 (Y) from Z -22.5 to +22.5;
%   - battery holder + cell: rigid body screwed to the small plate at Z +-18; ground contact at the bottom of the cell
%     (Y -92.8), at the middle or at one end of the 68 mm holder.
% Peak stress = |N|/A + |M|c/I, times a stress-concentration factor Kt at strut ends (2.5 sharp corner, 1.3 with a
% gusset/fillet). Allowable: 20 MPa (printed ABS, load along the layers, 100 % infill; conservative).
% Also: Euler buckling of the struts, sideways (X) bending, screw tension.
if nargin < 1, designs = default_designs(); end
m = 0.38;  g = 9.81;  W = m*g;  F = 1.5*W;                  % robot (rev D, 100 mm legs, about 372 g) -> 0.38 kg
E = 1800;  sAllow = 20;  sLayer = 8;  rho = 1.04e-3*1.00;  % ABS: E, allowable along layers / ACROSS layers [MPa]; g/mm3
yTop = -3; yBot = -64; yPl = -65.5; yG = -92.8;
LC = {  'vertical, centre',              [0 0 F]
        'vertical, one end of battery',  [34 0 F]
        'tilted 30 deg, centre',         [0 F*sind(30) F*cosd(30)]
        'tilted 30 deg, one end',        [34 F*sind(30) F*cosd(30)] };   % [contact Z, force Z, force Y]
fprintf('Robot %.2f kg, weight %.2f N, design load (x1.5) %.2f N; allowable %.0f MPa\n\n', m, W, F, sAllow);
R = struct([]);
for d = 1:numel(designs)
    D = designs(d);
    worst = 0; lines = strings(0);
    for c = 1:size(LC, 1)
        [sMax, where, Nmax] = frame(D, LC{c, 2});
        worst = max(worst, sMax);
        lines(end+1) = sprintf('   %-32s peak %5.1f MPa at %s (strut axial up to %.1f N)', LC{c, 1}, sMax, where, Nmax); %#ok<AGROW>
    end
    % sideways (X) tilt: struts bend about their strong axis (20 mm deep); same portal / lever as fore-aft
    H = F*sind(30); Mx = H*(yTop - yG);                          % N mm at the strut tops (cantilever, conservative)
    Ix = 2*(D.t*20^3/12); sX = D.Kt*Mx*10/Ix;
    worst = max(worst, sX);
    lines(end+1) = sprintf('   %-32s peak %5.1f MPa (strong axis)', 'tilted 30 deg, sideways', sX);
    % buckling (each strut, ends clamped by the plates: K = 0.7), axial from the vertical cases
    Iw = 20*D.t^3/12; Pcr = pi^2*E*Iw/(0.7*(yTop - yBot))^2;
    mass = rho*(D.vol + vol_extra(D));
    sf = sAllow/(worst/1.5); sfL = sLayer/(worst/1.5);            % safety factor on the robot's weight
    ok = worst <= sAllow; okL = worst <= sLayer;
    fprintf('%s: struts at Z +-%g, t %.1f mm, gussets %s, Kt %.1f, mass %.1f g  ->  worst %.1f MPa\n', D.name, D.zs, D.t, gtxt(D), D.Kt, mass, worst);
    fprintf('   safety factor %.2f printed on its side (%s)   |   %.2f printed upright, across layers (%s)\n', ...
            sf, ternary(ok, 'PASS', 'FAIL'), sfL, ternary(okL, 'PASS', 'FAIL'));
    fprintf('%s\n', lines);
    fprintf('   buckling: each strut %.0f N critical vs %.1f N total load -> no issue\n\n', Pcr, F);
    R(d).name = D.name; R(d).mass = mass; R(d).worst = worst; R(d).sf = sf; R(d).sfLayer = sfL; R(d).ok = ok && okL; %#ok<AGROW>
end
% screws: the top joint carries the overturning moment of the tilted case through the long plate edges
Mtilt = F*sind(30)*(yTop - yG) + F*cosd(30)*34;
T = Mtilt/11;                                                  % pivot at the plate edge (11 mm from the screw line)
fprintf('Top screws (2 x M3 into nuts in the floor): up to %.0f N tension in total in the worst tilt -> far below M3 / nut-pocket capacity (> 500 N)\n', T);

    function [sMax, where, Nmax] = frame(D, lc)
        % nodes: struts (n per side), small plate, holder rigid body, contact point
        n = 12; ys = linspace(yTop, yBot, n + 1); zs = D.zs;
        Nd = [[-zs*ones(n+1,1) ys']; [zs*ones(n+1,1) ys']];      % 1..n+1 left strut, n+2..2n+2 right strut
        pz = unique([-22.5 -18 -zs 0 zs 18 22.5]); ipl = size(Nd,1) + (1:numel(pz)); Nd = [Nd; [pz' yPl*ones(numel(pz),1)]];
        ic = size(Nd,1) + 1; Nd = [Nd; [lc(1) yG]];
        el = []; sec = [];                                       % [i j], [A I c Kt isStrut]
        gl = D.g;  for side = 0:1
            for k = 1:n
                i = side*(n+1) + k; j = i + 1; ym = (Nd(i,2) + Nd(j,2))/2;
                tt = D.t; if (yTop - ym) < gl || (ym - yBot) < gl, tt = D.t + D.gEff; end   % gusset zone
                kt = 1; if k == 1 || k == n, kt = D.Kt; end
                w = 20; if D.win(2) > 0 && abs(ym - (yTop + yBot)/2) < D.win(2)/2, w = 20 - D.win(1); end   % lightening window
                el(end+1,:) = [i j]; sec(end+1,:) = [w*tt, w*tt^3/12, tt/2, kt, 1]; %#ok<AGROW>
            end
        end
        il = n + 1; ir = 2*n + 2;                                % strut bottoms
        nodeAt = @(z) ipl(find(abs(pz - z) < 1e-9, 1));
        for k = 1:numel(pz) - 1, el(end+1,:) = [ipl(k) ipl(k+1)]; sec(end+1,:) = [20*3, 20*27/12, 1.5, 1, 0]; end %#ok<AGROW>
        el(end+1,:) = [il nodeAt(-zs)]; sec(end+1,:) = [1e4, 1e8, 1, 1, 0];      % strut -> plate (short, rigid)
        el(end+1,:) = [ir nodeAt(zs)];  sec(end+1,:) = [1e4, 1e8, 1, 1, 0];
        el(end+1,:) = [nodeAt(-18) ic]; sec(end+1,:) = [1e4, 1e8, 1, 1, 0];      % holder: rigid links to contact
        el(end+1,:) = [nodeAt(18) ic];  sec(end+1,:) = [1e4, 1e8, 1, 1, 0];
        nn = size(Nd,1); K = zeros(3*nn); f = zeros(3*nn, 1);
        T6 = cell(size(el,1), 1); kL = T6;
        for e = 1:size(el,1)
            i = el(e,1); j = el(e,2); dz = Nd(j,1) - Nd(i,1); dy = Nd(j,2) - Nd(i,2); L = hypot(dz, dy); cs = dz/L; sn = dy/L;
            A = sec(e,1); I = sec(e,2);
            k = [E*A/L 0 0 -E*A/L 0 0; 0 12*E*I/L^3 6*E*I/L^2 0 -12*E*I/L^3 6*E*I/L^2; 0 6*E*I/L^2 4*E*I/L 0 -6*E*I/L^2 2*E*I/L;
                 -E*A/L 0 0 E*A/L 0 0; 0 -12*E*I/L^3 -6*E*I/L^2 0 12*E*I/L^3 -6*E*I/L^2; 0 6*E*I/L^2 2*E*I/L 0 -6*E*I/L^2 4*E*I/L];
            Tm = blkdiag([cs sn 0; -sn cs 0; 0 0 1], [cs sn 0; -sn cs 0; 0 0 1]);
            dof = [3*i-2:3*i, 3*j-2:3*j]; K(dof, dof) = K(dof, dof) + Tm'*k*Tm; T6{e} = Tm; kL{e} = k;
        end
        f(3*ic-2) = lc(2); f(3*ic-1) = lc(3);
        fixed = [1:3, 3*(n+2)-2:3*(n+2)];                         % strut tops clamped
        free = setdiff(1:3*nn, fixed); u = zeros(3*nn, 1); u(free) = K(free, free)\f(free);
        sMax = 0; where = ''; Nmax = 0;
        for e = 1:size(el,1)
            if sec(e,1) > 5e3, continue, end                      % rigid links
            i = el(e,1); j = el(e,2); dof = [3*i-2:3*i, 3*j-2:3*j];
            q = kL{e}*(T6{e}*u(dof));                             % local end forces [N V M N V M]
            sig = abs(q([1 4]))/sec(e,1) + abs(q([3 6]))*sec(e,3)/sec(e,2);
            sp = max(sig)*sec(e,4);
            if sec(e,5), Nmax = max(Nmax, max(abs(q([1 4])))); end
            if sp > sMax
                sMax = sp;
                if sec(e,5), where = sprintf('strut %s, Y %.0f', ternary(Nd(i,1) < 0, 'rear', 'front'), Nd(i,2) + (Nd(j,2) - Nd(i,2))*(sig(2) > sig(1)));
                else, where = sprintf('small plate, Z %.0f', (Nd(i,1) + Nd(j,1))/2); end
            end
        end
    end
end

function D = default_designs()
    base = struct('name', "", 't', 2, 'zs', 11, 'g', 0, 'gEff', 0, 'Kt', 2.5, 'vol', 11820, 'gus', [0 0 0 0], 'win', [0 0], 'plateW', 22);
    D = base; D.name = "v3 (as built)";
    D(2) = base; D(2).name = "v3 + 2.6 mm struts"; D(2).t = 2.6; D(2).vol = 11820 + 2*61*20*0.6;
    % v4: struts moved in to Z +-8..10 (fully on the long plate, now 24 mm wide); gussets top inner 4 / outer 2,
    % bottom inner 4 / outer 4 (clear of the battery nuts at Z +-18); 10 x 33 mm window mid-strut
    D(3) = base; D(3).name = "v4"; D(3).zs = 9; D(3).g = 4; D(3).gEff = 1.5; D(3).Kt = 1.3; D(3).gus = [4 2 4 4];
    D(3).win = [10 33]; D(3).plateW = 24;
end
function v = vol_extra(D)
    % gussets: triangular ribs, full 20 mm strut width, one per face per end per strut: gus = [top in, top out, bot in, bot out]
    v = 2*20*sum(D.gus.^2/2);
    v = v - 2*D.win(1)*D.win(2)*D.t;                       % windows in both struts
    v = v + 64*(D.plateW - 22)*3;                          % wider long plate
end
function s = gtxt(D), if any(D.gus), s = sprintf('%g / %g mm', D.gus); else, s = 'none'; end, end
function r = ternary(c, a, b), if c, r = a; else, r = b; end, end
