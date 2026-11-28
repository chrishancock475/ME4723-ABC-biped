function o = tuneOpts(base, extra, tag)
% TUNEOPTS  options struct for physics_tipover_sim from two name-value cell lists: the values in EXTRA replace
% those in BASE (struct() itself refuses a repeated field name). Used by run_tune_stand.ps1.
  o = struct();
  for c = {base, extra}
    l = c{1};
    for k = 1:2:numel(l), o.(l{k}) = l{k + 1}; end
  end
  o.tag = tag;
end
