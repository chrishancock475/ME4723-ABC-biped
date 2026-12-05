function A = revL_masses()
% REVL_MASSES  the sim model brought up to assembly rev L, as point masses for physics_tipover_sim (option 'addMass').
% Written by make_revL_masses.py from the rev L assembly's component STLs; do not edit by hand.
% New links (104-K, 105-M, 111-C in ABS-CF 1.10 g/cm3, assumed; the sim's own 104-C / 105-C are taken off with negative rows), the supports, and every screw, nut and horn on the legs and supports.
% Rows: [body, mass g, x, y, z mm]; body 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R; position from the hip axis at the
% midline in the CAD pose (x sideways, left +; y up; z forward).
% Net added mass: torso 27.4 g, thigh L 30.5, thigh R 30.5, shin L 11.9, shin R 11.9; total 112.2 g (72 rows).
A = [
  3   31.570   -62.7   -46.6   -1.3   % 104-K thigh linkage nut wells CF-1: 33.77 cm3 x 0.85, ABS-CF
  3  -17.256   -58.1   -49.1   -1.3   % less the sim's own thigh (104-C, 19.52 cm3 x 0.85)
  2   31.570    62.6   -46.6   -1.3   % 104-K thigh linkage nut wells CF-2: 33.77 cm3 x 0.85, ABS-CF
  2  -17.256    58.0   -49.1   -1.3   % less the sim's own thigh (104-C, 19.52 cm3 x 0.85)
  4   54.954    38.0  -167.5   -3.8   % 105-M shin left nut wells CF-1: 71.37 cm3 x 0.70, ABS-CF
  4  -44.677    38.1  -176.3   -3.4   % less the sim's own shin (105-C, 61.37 cm3 x 0.70)
  1    5.384    51.2    15.5   -0.6   % 106-D hip support body left nut pockets-1: 6.09 cm3
  1    5.385   -51.3    15.5   -0.6   % 107-D hip support body right nut pockets-1: 6.09 cm3
  1    6.082    68.2    16.7   -0.0   % 108-C support leg round ring-1: 6.88 cm3
  1    6.082   -68.3    16.7   -0.0   % 108-C support leg round ring-2: 6.88 cm3
  3    6.082   -34.8  -100.5   14.0   % 108-C support leg round ring-3: 6.88 cm3
  2    6.082    34.7  -100.5   14.0   % 108-C support leg round ring-4: 6.88 cm3
  2    6.325    52.4   -96.7   10.2   % 109-D knee support body left nut pockets-1: 7.15 cm3
  3    6.326   -52.5   -96.7   10.2   % 110-D knee support body right nut pockets-1: 7.16 cm3
  5   54.956   -38.1  -167.5   -3.8   % 111-C shin right nut wells CF-1: 71.37 cm3 x 0.70, ABS-CF
  5  -44.677   -38.1  -176.3   -3.4   % less the sim's own shin (105-C, 61.37 cm3 x 0.70)
  3    0.135   -62.8   -13.5   -0.4   % 204-A M2 hex nut-1
  3    0.135   -61.0   -80.1   -2.2   % 204-A M2 hex nut-10
  2    0.135    61.0  -109.1   -3.0   % 204-A M2 hex nut-11
  2    0.135    61.0   -80.1   -2.2   % 204-A M2 hex nut-12
  1    0.135   -42.0    -0.0    9.1   % 204-A M2 hex nut-13
  1    0.135    42.0    -0.0    9.1   % 204-A M2 hex nut-14
  1    0.135   -42.0    -0.0  -19.9   % 204-A M2 hex nut-15
  1    0.135    42.0    -0.0  -19.9   % 204-A M2 hex nut-16
  1    0.135    53.5    21.6   -0.0   % 204-A M2 hex nut-17
  1    0.135    59.0    21.6   -0.0   % 204-A M2 hex nut-18
  1    0.135   -53.5    21.6   -0.0   % 204-A M2 hex nut-19
  3    0.135   -62.8    13.5    0.4   % 204-A M2 hex nut-2
  1    0.135   -59.0    21.6   -0.0   % 204-A M2 hex nut-20
  2    0.135    49.5  -100.7   20.9   % 204-A M2 hex nut-21
  2    0.135    44.0  -100.7   20.9   % 204-A M2 hex nut-22
  3    0.135   -49.5  -100.7   20.9   % 204-A M2 hex nut-23
  3    0.135   -44.0  -100.7   20.9   % 204-A M2 hex nut-24
  2    0.135    62.8   -13.5   -0.4   % 204-A M2 hex nut-3
  2    0.135    62.8    13.5    0.4   % 204-A M2 hex nut-4
  5    0.135   -40.2  -113.5   -2.9   % 204-A M2 hex nut-5
  5    0.135   -40.2   -86.5   -2.7   % 204-A M2 hex nut-6
  4    0.135    40.2  -113.5   -2.9   % 204-A M2 hex nut-7
  4    0.135    40.2   -86.5   -2.7   % 204-A M2 hex nut-8
  3    0.135   -61.0  -109.1   -3.0   % 204-A M2 hex nut-9
  3    0.354   -58.9   -13.5   -0.4   % 205-A M2x8 pan head screw-1
  3    0.354   -49.5  -100.8   25.9   % 205-A M2x8 pan head screw-13
  3    0.354   -44.0  -100.8   25.9   % 205-A M2x8 pan head screw-14
  2    0.354    49.5  -100.8   25.9   % 205-A M2x8 pan head screw-15
  2    0.354    44.0  -100.8   25.9   % 205-A M2x8 pan head screw-16
  3    0.354   -58.9    13.5    0.4   % 205-A M2x8 pan head screw-2
  2    0.354    58.8   -13.5   -0.4   % 205-A M2x8 pan head screw-3
  2    0.354    58.8    13.5    0.4   % 205-A M2x8 pan head screw-4
  5    0.354   -44.2  -113.5   -2.9   % 205-A M2x8 pan head screw-5
  5    0.354   -44.2   -86.5   -2.7   % 205-A M2x8 pan head screw-6
  4    0.354    44.1  -113.5   -2.9   % 205-A M2x8 pan head screw-7
  4    0.354    44.1   -86.5   -2.7   % 205-A M2x8 pan head screw-8
  1    0.403    53.5    27.7   -0.0   % 206-A M2x10 pan head screw-1
  1    0.403    59.0    27.7   -0.0   % 206-A M2x10 pan head screw-2
  1    0.403   -53.5    27.7   -0.0   % 206-A M2x10 pan head screw-3
  1    0.403   -59.0    27.7   -0.0   % 206-A M2x10 pan head screw-4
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
  3    0.452   -55.7  -109.1   -3.0   % 211-A M2x12 pan head screw-5
  3    0.452   -55.7   -80.1   -2.2   % 211-A M2x12 pan head screw-6
  2    0.452    55.6  -109.1   -3.0   % 211-A M2x12 pan head screw-7
  2    0.452    55.6   -80.1   -2.2   % 211-A M2x12 pan head screw-8
];
end
