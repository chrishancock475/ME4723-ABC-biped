function A = revK_masses_nohw()
% REVK_MASSES  the sim model brought up to assembly rev K, as point masses for physics_tipover_sim (option 'addMass').
% Written by make_revK_masses.py from the rev K assembly's component STLs; do not edit by hand.
% New links (104-J, 105-J; the sim's own 104-C / 105-C are taken off with negative rows), the supports, and NO screws, nuts or horns (--no-hardware).
% Rows: [body, mass g, x, y, z mm]; body 1 torso, 2 / 3 thigh L / R, 4 / 5 shin L / R; position from the hip axis at the
% midline in the CAD pose (x sideways, left +; y up; z forward).
% Net added mass: torso 23.1 g, thigh L 24.8, thigh R 24.8, shin L 7.1, shin R 7.1; total 86.9 g (16 rows).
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
];
end
