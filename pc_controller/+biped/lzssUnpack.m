function out = lzssUnpack(s, maxOut)
% LZSSUNPACK  Reference decoder of lzssPack (same steps as the firmware's otaf::decode). Errors on a broken stream.
s = double(s(:)'); n = numel(s);
if nargin < 2, maxOut = 16*n + 64; end
out = zeros(1, maxOut, 'uint8'); o = 0; i = 1;
while i <= n
    f = s(i); i = i + 1;
    for b = 0:7
        if i > n, break, end
        if bitand(f, 2^b)
            if i + 1 > n, error('biped:lzss', 'broken stream'); end
            off = s(i) + 256*bitand(s(i+1), 15) + 1; len = floor(s(i+1)/16) + 3; i = i + 2;
            if off > o, error('biped:lzss', 'offset before the start'); end
            for k = 1:len, o = o + 1; out(o) = out(o - off); end
        else
            o = o + 1; out(o) = s(i); i = i + 1;
        end
        if o > maxOut, error('biped:lzss', 'too long'); end
    end
end
out = out(1:o);
end
