function out = lzssPack(in)
% LZSSPACK  Compress bytes for the robot's firmware update (decoder: firmware Ota.h, otaf::decode).
%   Format: a flag byte, then 8 items (fewer at the very end). Flag bit k (LSB first) = 1: a match of 2 bytes
%   b0 b1, offset = (b0 + 256*(b1 & 15)) + 1 (1..4096 bytes back), length = (b1 >> 4) + 3 (3..18);
%   bit = 0: one literal byte. Greedy matching with hash chains on the next 2 bytes.
in = uint8(in(:)'); n = numel(in); d = double(in);
WIN = 4096; MINM = 3; MAXM = 18; CHAIN = 48;
head = zeros(1, 65536); prev = zeros(1, n);
out = zeros(1, n + ceil(n/8) + 8, 'uint8'); o = 0;
i = 1; flagPos = 0; bit = 8;
while i <= n
    if bit == 8, o = o + 1; flagPos = o; out(o) = 0; bit = 0; end
    bestLen = 0; bestOff = 0;
    maxLen = min(MAXM, n - i + 1);
    if maxLen >= MINM
        j = head(d(i)*256 + d(i+1) + 1); cnt = 0;
        while j > 0 && i - j <= WIN && cnt < CHAIN
            L = 0;
            while L < maxLen && d(j+L) == d(i+L), L = L + 1; end
            if L > bestLen, bestLen = L; bestOff = i - j; if L == maxLen, break; end, end
            j = prev(j); cnt = cnt + 1;
        end
    end
    if bestLen >= MINM
        out(flagPos) = out(flagPos) + uint8(2^bit);
        off = bestOff - 1;
        out(o+1) = mod(off, 256); out(o+2) = floor(off/256) + 16*(bestLen - 3); o = o + 2;
        step = bestLen;
    else
        out(o+1) = in(i); o = o + 1;
        step = 1;
    end
    for p = i:i+step-1                      % add the positions just coded to the hash chains
        if p < n, h = d(p)*256 + d(p+1) + 1; prev(p) = head(h); head(h) = p; end
    end
    i = i + step; bit = bit + 1;
end
out = out(1:o);
end
