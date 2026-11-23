% slice_thigh.m - cross-sections of the Thigh-2 printed plates along the thigh (s from the hip), in (lateral x, w)
d = fileparts(fileparts(mfilename('fullpath')));
TR = stlread(fullfile(d, 'stl_assembly', 'Thigh-2.stl')); p = TR.Points; T = TR.ConnectivityList;
hip = [933.9 1379.2]; knee = [1001.1 1315.9]; u = (knee - hip)/norm(knee - hip); n = [-u(2) u(1)];
S = (p(:,2:3) - hip)*u.'; W = (p(:,2:3) - hip)*n.'; X = p(:,1);
for s0 = [-30 -10 10 30 38 42 50 60 70 80 86 90 95]
  seg = [];
  for i = 1:size(T,1)
    v = T(i,:); dd = S(v) - s0; pts = [];
    for a = 1:3, b = mod(a,3)+1; if dd(a)*dd(b) < 0, t = dd(a)/(dd(a)-dd(b)); pts = [pts; X(v(a))+t*(X(v(b))-X(v(a))), W(v(a))+t*(W(v(b))-W(v(a)))]; end, end %#ok<AGROW>
    if size(pts,1) == 2, seg = [seg; pts(1,:) pts(2,:)]; end %#ok<AGROW>
  end
  if isempty(seg), fprintf('s=%4d: none\n', s0); continue; end
  % group segments into clusters by w (plates are at distinct w)
  wv = [seg(:,2); seg(:,4)]; xv = [seg(:,1); seg(:,3)];
  [~, ~, g] = uniquetol(wv, 1.5, 'DataScale', 1);
  str = '';
  for k = unique(g)', m = g == k; str = [str sprintf('  [x %.1f..%.1f, w %.1f..%.1f]', min(xv(m)), max(xv(m)), min(wv(m)), max(wv(m)))]; end %#ok<AGROW>
  fprintf('s=%4d:%s\n', s0, str);
end
