% run_variants.m - sensitivity runs of cn_biped_analysis.m
cfg = struct('outName', 'results_S40', 'S', 0.040);  cn_biped_analysis; %#ok<*NASGU>
cfg = struct('outName', 'results_S45', 'S', 0.045);  cn_biped_analysis;
cfg = struct('outName', 'results_kneeServoAtKnee', 'kneeServoS', 0.085);  cn_biped_analysis;
