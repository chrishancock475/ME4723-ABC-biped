function A = support_masses()
% SUPPORT_MASSES  the hip and knee supports as point masses for physics_tipover_sim (option 'addMass').
% Written by make_support_masses.py from the trial assembly's part STLs; do not edit by hand.
% Rows: [body, mass g, x, y, z mm]; body 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R; position from the hip axis at the
% midline in the CAD pose (x sideways, left +; y up; z forward).
% Added mass: torso 23.3 g, thigh L 13.4, thigh R 13.4, shin L 0.9, shin R 0.9; total 52.0 g.
A = [
  1    4.75    50.5    14.8   -0.9   % 106-A hip support body left-1: 5.37 cm3
  1    4.75   -50.6    14.8   -0.9   % 107-A hip support body right-1: 5.38 cm3
  1    6.28    68.2    16.2    0.3   % 108-B hip support outer leg-1: 7.10 cm3
  1    6.28   -68.3    16.2   -0.3   % 108-B hip support outer leg-2: 7.10 cm3
  3    6.28   -34.8  -100.8   13.4   % 108-B hip support outer leg-3: 7.10 cm3
  2    6.28    34.7  -100.1   13.4   % 108-B hip support outer leg-4: 7.10 cm3
  2    5.31    52.3   -92.1   13.1   % 109-B knee support body left-1: 6.01 cm3
  3    5.31   -52.4   -92.1   13.0   % 110-B knee support body right-1: 6.01 cm3
  2    1.05    69.0     0.0    0.0   % 104-D boss (104-D less 104-C, 1.19 cm3) on the hip axis
  4    0.91    33.0  -100.0   -2.8   % 105-E boss less shoulder reliefs (1.25 cm3, shin infill 0.70) on the knee axis
  1    0.60    56.0    28.0    0.0   % 2 x M2x8 in the hip tongue
  2    0.60    49.0  -100.0   25.2   % 2 x M2x8 in the knee tongue
  2    0.20    52.0   -95.0   -2.8   % 2 x M2x12 in place of M2x10 at the knee tabs (the extra length)
  3    1.05   -69.0     0.0    0.0   % 104-D boss (104-D less 104-C, 1.19 cm3) on the hip axis
  5    0.91   -33.0  -100.0   -2.8   % 105-E boss less shoulder reliefs (1.25 cm3, shin infill 0.70) on the knee axis
  1    0.60   -56.0    28.0    0.0   % 2 x M2x8 in the hip tongue
  3    0.60   -49.0  -100.0   25.2   % 2 x M2x8 in the knee tongue
  3    0.20   -52.0   -95.0   -2.8   % 2 x M2x12 in place of M2x10 at the knee tabs (the extra length)
];
end
