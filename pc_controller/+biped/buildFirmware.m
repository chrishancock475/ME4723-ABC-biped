function bin = buildFirmware(sketchDir)
% BUILDFIRMWARE  Compile a walker sketch folder with arduino-cli; returns the path of the .bin for updateFirmware.
%   bin = biped.buildFirmware('...\firmware\biped_walker')
sketchDir = char(sketchDir);
if endsWith(sketchDir, filesep), sketchDir = sketchDir(1:end-1); end
[~, name] = fileparts(sketchDir);
out = fullfile(tempdir, ['biped_build_' name]);
cmd = sprintf('arduino-cli compile --fqbn arduino:samd:nano_33_iot --output-dir "%s" "%s"', out, sketchDir);
[st, txt] = system(cmd);
if st ~= 0, error('biped:build', 'compiling %s failed:\n%s', name, txt); end
bin = fullfile(out, [name '.ino.bin']);
if ~isfile(bin), error('biped:build', 'no %s after compiling', bin); end
end
