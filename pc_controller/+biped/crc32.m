function c = crc32(b)
% CRC32  CRC-32 (IEEE 802.3, as zlib) of a byte vector, as a double. Same as the firmware's otaf::crcByte.
persistent T
if isempty(T)
    T = zeros(1, 256);
    for k = 0:255
        v = k;
        for j = 1:8
            if bitand(v, 1), v = bitxor(floor(v/2), 3988292384); else, v = floor(v/2); end   % 0xEDB88320
        end
        T(k+1) = v;
    end
end
b = double(b(:)');
c = 4294967295;
for k = 1:numel(b)
    c = bitxor(T(bitand(bitxor(c, b(k)), 255) + 1), floor(c/256));
end
c = bitxor(c, 4294967295);
end
