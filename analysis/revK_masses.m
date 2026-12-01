function A = revK_masses()
% REVK_MASSES  the sim model brought up to assembly rev K, as point masses for physics_tipover_sim (option 'addMass').
% Written by make_revK_masses.py from the rev K assembly's component STLs; do not edit by hand.
% New links (104-J, 105-J; the sim's own 104-C / 105-C are taken off with negative rows), the supports, and every screw, nut and horn on the legs and supports.
% Rows: [body, mass g, x, y, z mm]; body 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R; position from the hip axis at the
% midline in the CAD pose (x sideways, left +; y up; z forward).
% Net added mass: torso 26.9 g, thigh L 28.3, thigh R 28.3, shin L 8.7, shin R 8.7; total 100.9 g (64 rows).
A = [
  3   29.618   -62.7   -47.1   -1.3   % 104-J thigh linkage unbroken bars-1: 33.50 cm3 x 0.85
  3  -17.256   -58.1   -49.1   -1.3   % less the sim's own thigh (104-C, 19.52 cm3 x 0.85)
  2   29.618    62.6   -47.1   -1.3   % 104-J thigh linkage unbroken bars-2: 33.50 cm3 x 0.85
  2  -17.256    58.0   -49.1   -1.3   % less the sim's own thigh (104-C, 19.52 cm3 x 0.85)
  5   51.742   -38.1  -167.8   -3.3   % 105-J shin and foot continuous bar-1: 71.07 cm3 x 0.70
  5  -44.677   -38.1  -176.3   -3.4   % less the sim's own shin (105-C, 61.37 cm3 x 0.70)
  4   51.742    38.0  -167.8   -3.3   % 105-J shin and foot continuous bar-2: 71.07 cm3 x 0.70
  4  -44.677    38.1  -176.3   -3.4   % less the sim's own shin (105-C, 61.37 cm3 x 0.70)
  1    5.472    51.2    15.5   -0.5   % 106-C hip support body left-1: 6.19 cm3
  1    5.473   -51.3    15.5   -0.5   % 107-C hip support body right-1: 6.19 cm3
  1    6.082    68.2    16.7   -0.0   % 108-C support leg round ring-1: 6.88 cm3
  1    6.082   -68.3    16.7   -0.0   % 108-C support leg round ring-2: 6.88 cm3
  3    6.082   -34.8  -100.5   14.0   % 108-C support leg round ring-3: 6.88 cm3
  2    6.082    34.7  -100.5   14.0   % 108-C support leg round ring-4: 6.88 cm3
  2    6.382    52.3   -96.7   10.3   % 109-C knee support body left-1: 7.22 cm3
  3    6.383   -52.4   -96.7   10.3   % 110-C knee support body right-1: 7.22 cm3
  3    0.135   -56.2   -13.5   -0.4   % 204-A M2 hex nut-1
  3    0.135   -51.2   -80.1   -2.2   % 204-A M2 hex nut-10
  2    0.135    51.2  -109.1   -3.0   % 204-A M2 hex nut-11
  2    0.135    51.2   -80.1   -2.2   % 204-A M2 hex nut-12
  1    0.135   -40.2    -0.0    9.1   % 204-A M2 hex nut-13
  1    0.135    40.2    -0.0    9.1   % 204-A M2 hex nut-14
  1    0.135   -40.2    -0.0  -19.9   % 204-A M2 hex nut-15
  1    0.135    40.2    -0.0  -19.9   % 204-A M2 hex nut-16
  3    0.135   -56.2    13.5    0.4   % 204-A M2 hex nut-2
  2    0.135    56.2   -13.5   -0.4   % 204-A M2 hex nut-3
  2    0.135    56.2    13.5    0.4   % 204-A M2 hex nut-4
  5    0.135   -46.8  -113.5   -2.9   % 204-A M2 hex nut-5
  5    0.135   -46.8   -86.5   -2.7   % 204-A M2 hex nut-6
  4    0.135    46.8  -113.5   -2.9   % 204-A M2 hex nut-7
  4    0.135    46.8   -86.5   -2.7   % 204-A M2 hex nut-8
  3    0.135   -51.2  -109.1   -3.0   % 204-A M2 hex nut-9
  3    0.354   -60.2   -13.5   -0.4   % 205-A M2x8 pan head screw-1
  1    0.354    59.0    28.6   -0.0   % 205-A M2x8 pan head screw-10
  1    0.354   -53.5    28.6   -0.0   % 205-A M2x8 pan head screw-11
  1    0.354   -59.0    28.6   -0.0   % 205-A M2x8 pan head screw-12
  3    0.354   -49.5  -100.8   25.9   % 205-A M2x8 pan head screw-13
  3    0.354   -44.0  -100.8   25.9   % 205-A M2x8 pan head screw-14
  2    0.354    49.5  -100.8   25.9   % 205-A M2x8 pan head screw-15
  2    0.354    44.0  -100.8   25.9   % 205-A M2x8 pan head screw-16
  3    0.354   -60.2    13.5    0.4   % 205-A M2x8 pan head screw-2
  2    0.354    60.1   -13.5   -0.4   % 205-A M2x8 pan head screw-3
  2    0.354    60.1    13.5    0.4   % 205-A M2x8 pan head screw-4
  5    0.354   -42.9  -113.5   -2.9   % 205-A M2x8 pan head screw-5
  5    0.354   -42.9   -86.5   -2.7   % 205-A M2x8 pan head screw-6
  4    0.354    42.8  -113.5   -2.9   % 205-A M2x8 pan head screw-7
  4    0.354    42.8   -86.5   -2.7   % 205-A M2x8 pan head screw-8
  1    0.354    53.5    28.6   -0.0   % 205-A M2x8 pan head screw-9
  3    0.226   -59.5    -0.0   -0.0   % 209-A M2x4 servo horn screw-1
  2    0.226    59.5    -0.0   -0.0   % 209-A M2x4 servo horn screw-2
  5    0.226   -43.5  -100.0   -2.8   % 209-A M2x4 servo horn screw-3
  4    0.226    43.5  -100.0   -2.8   % 209-A M2x4 servo horn screw-4
  3    0.409   -58.1    -0.4   -0.0   % 210-A servo horn double arm drilled-1 (nylon)
  2    0.409    58.0    -0.4   -0.0   % 210-A servo horn double arm drilled-2 (nylon)
  5    0.409   -45.0  -100.4   -2.8   % 210-A servo horn double arm drilled-3 (nylon)
  4    0.409    44.9  -100.4   -2.8   % 210-A servo horn double arm drilled-4 (nylon)
  1    0.452   -47.4    -0.0    9.1   % 211-A M2x12 pan head screw-1
  1    0.452    47.3    -0.0    9.1   % 211-A M2x12 pan head screw-2
  1    0.452   -47.4    -0.0  -19.9   % 211-A M2x12 pan head screw-3
  1    0.452    47.3    -0.0  -19.9   % 211-A M2x12 pan head screw-4
  3    0.452   -58.4  -109.1   -3.0   % 211-A M2x12 pan head screw-5
  3    0.452   -58.4   -80.1   -2.2   % 211-A M2x12 pan head screw-6
  2    0.452    58.3  -109.1   -3.0   % 211-A M2x12 pan head screw-7
  2    0.452    58.3   -80.1   -2.2   % 211-A M2x12 pan head screw-8
];
end
