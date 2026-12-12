function s = modulate(bits, mod)
%MODULATE  Gray-mapped BPSK / QPSK / 16-QAM with unit average symbol energy.
%   s = modulate(bits, mod), bits a column of 0/1 whose length is a multiple
%   of log2(M). Output is complex baseband, one sample per symbol.
%   Long inputs call the toolbox functions directly; short frames use the
%   constellation table built from the same functions (link_tables).

if numel(bits) > 2e4
    switch mod
        case 'BPSK',  s = complex(pskmod(bits, 2));          % 0 -> +1, 1 -> -1
        case 'QPSK',  s = pskmod(bits, 4, pi/4, 'gray', 'InputType', 'bit');
        case '16QAM', s = qammod(bits, 16, 'gray', 'InputType', 'bit', 'UnitAveragePower', true);
        otherwise, error('modulate: unknown scheme %s', mod);
    end
    return
end
T = link_tables(); t = T.(matlab.lang.makeValidName(mod));
idx = t.w * reshape(bits, t.k, []);                          % bit groups -> integers
s = t.C(idx + 1);
end
