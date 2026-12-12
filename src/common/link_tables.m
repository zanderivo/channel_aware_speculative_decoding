function L = link_tables()
%LINK_TABLES  Lookup tables built ONCE from Communications Toolbox functions.
%   The full-link Monte Carlo processes ~10^6 short frames. Calling pskmod,
%   qammod, encode, decode, ... for every frame spends most of the time in
%   argument parsing, so the per-frame path uses tables generated here by
%   those same toolbox functions:
%     L.(mod).C     constellation, C(i+1) = toolbox symbol of integer i
%     L.(mod).bits  k x M table, column i+1 = Gray bit label of integer i
%     L.ham.G, L.ham.H   from hammgen(3) (the matrices used by encode/decode)
%     L.ham.trt          syndrome-to-error-pattern table from syndtable(H)
%     L.pn               one period of the scrambler sequence (comm.PNSequence)
%   validation/check_fast_path.m confirms bit-exact agreement with the direct
%   toolbox calls (pskmod/qammod/pskdemod/qamdemod/encode/decode).

persistent cache
if ~isempty(cache), L = cache; return; end
mods = {'BPSK', 'QPSK', '16QAM'}; ks = [1 2 4];
for i = 1:3
    k = ks(i); M = 2^k;
    lab = int2bit(0:M-1, k);                         % k x M, MSB first
    switch mods{i}
        case 'BPSK',  C = complex(pskmod((0:M-1)', 2));
        case 'QPSK',  C = pskmod(lab(:), 4, pi/4, 'gray', 'InputType', 'bit');
        case '16QAM', C = qammod(lab(:), 16, 'gray', 'InputType', 'bit', 'UnitAveragePower', true);
    end
    f = matlab.lang.makeValidName(mods{i});
    L.(f).C = C(:); L.(f).bits = lab; L.(f).k = k; L.(f).w = 2.^(k-1:-1:0);
end
[H, G] = hammgen(3);
L.ham.H = H; L.ham.G = G; L.ham.trt = syndtable(H);
L.ham.sw = 2.^(size(H,1)-1:-1:0);                    % syndrome bits -> row index
% One period (127 bits) of the scrambler PN sequence from comm.PNSequence.
P = params();
pn = comm.PNSequence('Polynomial', P.scrPoly, 'InitialConditions', P.scrInit, ...
                     'SamplesPerFrame', 127);
L.pn = logical(pn());
cache = L;
end
