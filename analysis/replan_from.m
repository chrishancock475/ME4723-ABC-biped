function replan_from(src, name, varargin)
% REPLAN_FROM  plan gait <name> with the options of an existing balanced gait <src>, some of them changed.
%   replan_from('K20F51', 'K20F60', 'D', 0.060)
% Reads analysis/results_bal_<src>/viewer_data.json (params.options) and calls make_balanced_gait.
J = jsondecode(fileread(fullfile(fileparts(mfilename('fullpath')), ['results_bal_' src], 'viewer_data.json')));
o = J.params.options; o = rmfield(o, intersect(fieldnames(o), {'N', 'out'}));
for k = 1:2:numel(varargin), o.(varargin{k}) = varargin{k + 1}; end
f = fieldnames(o); a = {};
for k = 1:numel(f)
  v = o.(f{k}); if isnumeric(v), v = v(:)'; end
  a = [a, {f{k}, v}]; %#ok<AGROW>
end
make_balanced_gait(name, a{:});
end
