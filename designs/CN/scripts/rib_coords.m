% rib_coords.m - thigh strap rib (thigh frame: lateral x, s along thigh, w across) -> Thigh.SLDPRT part coordinates
d = fileparts(fileparts(mfilename('fullpath')));
txt = fileread(fullfile(d, 'inspection', 'assembly_transforms.json')); txt = txt(txt ~= char(65279));
J = jsondecode(strtrim(txt));
c = J(strcmp({J.name}, 'Thigh-2')); R = reshape(c.rot, 3, 3).'; t = c.pos(:).';   % rows = images of part axes; mm
hip = [933.9 1379.2]; knee = [1001.1 1315.9]; u = (knee - hip)/norm(knee - hip); n = [-u(2) u(1)];
sz = load(fullfile(d, 'analysis', 'results_rocker', 'sizing.mat')); h = sz.sz.rib;
X = [42.7 45.7 45.7 42.7]; Sv = [40 40 84 84]; w0 = 5.9; w1 = 5.7 - h;
pl = zeros(4, 3);
for k = 1:4
  pa = [X(k), hip + Sv(k)*u + w0*n]; pl(k,:) = (pa - t)/R;        % p_asm = p_local*R + t
end
pw = ([X(1), hip + Sv(1)*u + w1*n] - t)/R;
fprintf('local y at w0 = %.3f, at w1 = %.3f (spread of y over the corners %.4f)\n', pl(1,2), pw(2), max(pl(:,2)) - min(pl(:,2)));
xy = [pl(:,1), -pl(:,3)].';                                          % Top Plane sketch coords: (x, -z), metres below
fid = fopen(fullfile(d, 'scripts', 'rib_coords.txt'), 'w');
fprintf(fid, '%.6f,', xy(:)/1000); fprintf(fid, '\n%.6f\n%.6f\n', mean(pl(:,2))/1000, pw(2)/1000); fclose(fid);
type(fullfile(d, 'scripts', 'rib_coords.txt'));
