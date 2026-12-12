function V = check_fast_path(P)
%CHECK_FAST_PATH  Bit-exact agreement of the per-frame lookup tables with the
%   direct Communications Toolbox calls (V0). Random frames of the sizes used
%   by the link (<= 2e4 bits) pass through both paths, with noise before the
%   demodulator so that decision boundaries are exercised.

rng(P.seed, 'twister');
ok = true; nTests = 0;
for m = 1:numel(P.mods)
    modName = P.mods{m}; k = P.bitsPerSym(m);
    for trial = 1:50
        b = randi([0 1], 448*k, 1);
        s = modulate(b, modName);
        switch modName
            case 'BPSK',  s0 = complex(pskmod(b, 2));
            case 'QPSK',  s0 = pskmod(b, 4, pi/4, 'gray', 'InputType', 'bit');
            case '16QAM', s0 = qammod(b, 16, 'gray', 'InputType', 'bit', 'UnitAveragePower', true);
        end
        r = awgn(s0, 4, 0);
        switch modName
            case 'BPSK',  d0 = pskdemod(real(r), 2);
            case 'QPSK',  d0 = pskdemod(r, 4, pi/4, 'gray', 'OutputType', 'bit');
            case '16QAM', d0 = qamdemod(r, 16, 'gray', 'OutputType', 'bit', 'UnitAveragePower', true);
        end
        ok = ok && max(abs(s - s0)) < 1e-12 && isequal(demodulate(r, modName), d0);
        nTests = nTests + 1;
    end
end
for trial = 1:50
    b = randi([0 1], 512, 1);
    c = channel_encode(b, 'hamming', 1);
    c0 = encode(b, 7, 4, 'hamming/binary');
    e = c0; flip = rand(size(e)) < 0.05; e(flip) = 1 - e(flip);
    ok = ok && isequal(c, c0) && isequal(channel_decode(e, 'hamming', 0), decode(e, 7, 4, 'hamming/binary'));
    nTests = nTests + 1;
end
% Scrambler: the stored period equals a fresh comm.PNSequence run over two
% periods (so the sequence is maximal-length, period 127), descrambling
% restores the input, and one channel error stays one error (additive).
pnGen = comm.PNSequence('Polynomial', P.scrPoly, 'InitialConditions', P.scrInit, 'SamplesPerFrame', 254);
ref = logical(pnGen());
T = link_tables();
okScr = isequal(ref, [T.pn; T.pn]) && sum(T.pn) == 64;    % m-sequence: 64 ones, 63 zeros
for trial = 1:50
    b = randi([0 1], 1232, 1);
    y = scramble(b); e = y; j = randi(numel(e)); e(j) = 1 - e(j);
    okScr = okScr && isequal(scramble(y), b) && sum(scramble(e) ~= b) == 1;
    nTests = nTests + 1;
end
ok = ok && okScr;
% Round-trip frame serialization/deserialization (build_frame <-> parse_frame)
okParse = true;
crcCfg = crcConfig('Polynomial', P.crcPoly);
for trial = 1:50
    gTest = P.gammaSweep(mod(trial-1, numel(P.gammaSweep)) + 1);
    nbTest = P.nbSweep(mod(trial-1, numel(P.nbSweep)) + 1);
    lawTest = P.laws{mod(trial-1, 2) + 1};
    qFake = rand(10, P.K); qFake = qFake ./ sum(qFake, 2);
    [codesFake, rFake] = pcm_quantize(qFake, nbTest, lawTest, P.mu);
    Dfake = struct('K', P.K, 'nb', nbTest, 'law', lawTest, ...
        'ids', randi([0 49151], 10, P.K), 'codes', codesFake, ...
        'qhat', rFake ./ sum(rFake, 2));
    idT = Dfake.ids'; cdT = Dfake.codes';
    ib = reshape(int2bit(idT(:), P.idBits), P.idBits, []);
    cb = reshape(int2bit(cdT(:), nbTest), nbTest, []);
    Dfake.entryBits = [ib; cb]';
    Dfake.entryRow = @(r, k) (r - 1) * P.K + k;
    rowsTest = (1:gTest)';
    sTest = randi(P.K, gTest, 1);
    fTest = build_frame(Dfake, rowsTest, sTest, gTest, P, crcCfg);
    [gOut, idsOut, codesOut, qhOut, syncOk] = parse_frame(fTest, P.K, nbTest, lawTest, P.mu, P);
    [~, crcErr] = crcDetect(fTest, crcCfg);
    for gi = 1:gTest
        ord = [sTest(gi), setdiff(1:P.K, sTest(gi))];
        okParse = okParse && syncOk && ~crcErr && gOut == gTest && ...
            isequal(idsOut(gi,:), Dfake.ids(gi, ord)) && ...
            isequal(codesOut(gi,:), Dfake.codes(gi, ord)) && ...
            max(abs(qhOut(gi,:) - Dfake.qhat(gi, ord))) < 1e-12;
    end
    nTests = nTests + 1;
end
ok = ok && okParse;
V.pass = ok; V.nTests = nTests; V.scrambler = okScr; V.parseFrame = okParse;
s = 'FAIL'; if ok, s = 'PASS'; end
fprintf('  [%s] %-28s %d random frames, tables == toolbox calls; scrambler & frame parser exact\n', ...
    s, 'V0 fast path bit-exact', nTests);
end
