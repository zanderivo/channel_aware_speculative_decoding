function bits = demodulate(r, mod)
%DEMODULATE  Hard-decision (minimum-distance) Gray demapping, inverse of MODULATE.
%   Long inputs call pskdemod / qamdemod; short frames use a minimum-distance
%   search over the toolbox constellation table (bit-exact, see check_fast_path).

if numel(r) > 5e3
    switch mod
        case 'BPSK',  bits = pskdemod(real(r), 2);                 % in-phase decision
        case 'QPSK',  bits = pskdemod(r, 4, pi/4, 'gray', 'OutputType', 'bit');
        case '16QAM', bits = qamdemod(r, 16, 'gray', 'OutputType', 'bit', 'UnitAveragePower', true);
        otherwise, error('demodulate: unknown scheme %s', mod);
    end
    return
end
T = link_tables(); t = T.(matlab.lang.makeValidName(mod));
if strcmp(mod, 'BPSK'), r = real(r); end
[~, i] = min(abs(r(:) - t.C.'), [], 2);                       % nearest point
bits = reshape(t.bits(:, i), [], 1);
end
