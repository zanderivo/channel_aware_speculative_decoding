function bits = channel_decode(c, code, nPad)
%CHANNEL_DECODE  Remove padding, then Hamming(7,4) syndrome decoding if coded.
%   Syndrome s = r H' (mod 2) selects the most likely error pattern from
%   syndtable(H); any single error per 7-bit codeword is corrected (d_min = 3).
%   Same result as decode(..., 7, 4, 'hamming/binary') (check_fast_path).

c = c(1:end-nPad);
switch code
    case 'none'
        bits = c;
    case 'hamming'
        T = link_tables();
        R = reshape(c, 7, [])';                          % one codeword per row
        s = mod(R * T.ham.H', 2) * T.ham.sw';            % syndrome as an integer
        R = mod(R + T.ham.trt(s + 1, :), 2);             % flip the likely error
        bits = reshape(R(:, 4:7)', [], 1);               % message bits (G = [P | I])
    otherwise
        error('channel_decode: unknown code %s', code);
end
end
