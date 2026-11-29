function A = support_masses_hip()
% SUPPORT_MASSES_HIP  the HIP supports only, as point masses for physics_tipover_sim (option 'addMass'):
% bodies 106 / 107, the outer legs 108-B at the hips, their screws and the bosses of the 104-D thighs.
% This is the robot as it stood on 2026-11-28 in the evening (knee supports not fitted yet). See support_masses.m.
A = support_masses();
A = A(A(:, 1) == 1 | (ismember(A(:, 1), [2 3]) & abs(A(:, 4)) < 1), :);
end
