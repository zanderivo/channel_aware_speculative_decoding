function R = run_link(T, D, c, P)
%RUN_LINK  Monte Carlo evaluation of one link configuration (Algorithm 1).
%   R = run_link(T, D, c, P)
%     T  trace (load_trace), D  quantized draft distribution (quantize_draft)
%     c  configuration: c.gamma, c.mod ('BPSK'|'QPSK'|'16QAM'|'ideal'),
%        c.code ('none'|'hamming'), c.EbN0dB
%     P  parameters (params)
%
%   Each block: draw gamma draft tokens from qhat at consecutive trace rows,
%   build the synchronous frame (+CRC-16), [Hamming encode], modulate, add
%   AWGN, demodulate, [decode], check the CRC. A failed CRC discards the block
%   and the target emits one token (tau = 1); otherwise the rejection-sampling
%   verifier returns tau. The next block starts tau rows later (trace replay
%   with per-position independence, as stated in the proposal).
%   Stopping rule: the replay always covers WHOLE passes over the 50-prompt
%   trace, so code and prose prompts are weighted equally in every
%   configuration. After each pass the run stops if (P.maxFrameErr frames have
%   been discarded AND the 95% half-width of E[tau] is at most P.tauHalfWidth)
%   or P.maxBlocks blocks have been run. Every configuration therefore has at
%   least one pass (about 1.5k-5.6k blocks).
%   The transmitted bits are scrambled before the modulator and descrambled
%   after the demodulator (scramble.m, additive, no error multiplication).
%   rng(P.seed) is reset per configuration so all alternatives see common
%   random numbers.

rng(P.seed, 'twister');
g = c.gamma; K = D.K;
ideal = strcmp(c.mod, 'ideal');
if ~ideal
    r  = P.bitsPerSym(strcmp(P.mods, c.mod));
    Rc = 1; if strcmp(c.code, 'hamming'), Rc = 4/7; end
    crcCfg = crcConfig('Polynomial', P.crcPoly);
end

cap = P.maxBlocks + T.N;                     % upper bound on blocks
tau = zeros(cap,1); starts = zeros(cap,1); fail = false(cap,1);
undet = 0; chErr = 0; chBits = 0; fbErr = 0; fbBits = 0; nFail = 0;
t = 1; b = 0; passes = 0; Ntx = NaN; Nf = NaN;
while true
    % ---- end of a pass over the trace: stop or wrap around ----
    if t > T.N
        passes = passes + 1;
        hw = 1.96 * tau_se(tau(1:b));
        if (nFail >= P.maxFrameErr && hw <= P.tauHalfWidth) || b >= P.maxBlocks, break; end
        t = 1;
    end
    % ---- a block needs gamma drafts + 1 bonus position in the same prompt ----
    if t + g > T.lastOfRow(t)
        t = T.last(T.prompt(t)) + 1;          % skip to the next prompt
        continue
    end
    rows = (t:t+g-1)';
    b = b + 1; starts(b) = t;

    % ---- edge: quantize-then-sample gamma draft tokens ----
    cq = cumsum(D.qhat(rows,:), 2);
    s  = min(1 + sum(rand(g,1) > cq, 2), K);  % sampled index into top-K
    lin = sub2ind(size(D.qhat), rows, s);
    pX = D.pAt(lin); qX = D.qhat(lin);

    ok = true;
    if ~ideal
        % ---- frame, error control, modulation, channel, receiver ----
        f = build_frame(D, rows, s, g, P, crcCfg);
        [x, nPad] = channel_encode(f, c.code, r);
        xs = scramble(x);                                       % whiten before the modulator
        y  = scramble(demodulate(awgn_ebn0(modulate(xs, c.mod), c.EbN0dB, r, Rc), c.mod));
        fh = channel_decode(y, c.code, nPad);
        [~, crcErr] = crcDetect(fh, crcCfg);
        e = sum(fh ~= f);
        chErr = chErr + sum(y(1:end-nPad) ~= x(1:end-nPad)); chBits = chBits + numel(x) - nPad;
        fbErr = fbErr + e; fbBits = fbBits + numel(f);
        if crcErr
            ok = false;
        elseif e > 0
            undet = undet + 1;                % corrupted frame passed the CRC
        end
        Nf = numel(f); Ntx = numel(x);
    end

    % ---- cloud: verify, or emit one token if the frame was discarded ----
    if ok
        tau(b) = verify_block(pX, qX);
    else
        tau(b) = 1; fail(b) = true; nFail = nFail + 1;
    end
    t = t + tau(b);
end

tau = tau(1:b); starts = starts(1:b); fail = fail(1:b);
R.cfg = c; R.nBlocks = b; R.passes = passes;
R.tau = mean(tau); R.tauSE = tau_se(tau);
R.nFail = nFail; R.FER = nFail / b; R.undetected = undet;
R.chBER = chErr / max(chBits,1); R.chBits = chBits; R.chErr = chErr;
R.postBER = fbErr / max(fbBits,1); R.fbBits = fbBits; R.fbErr = fbErr;
R.Nf = Nf; R.Ntx = Ntx;
% Trace-conditioned prediction at the start rows actually visited (verifier check):
gv = tau_theory('trace', D.alpha, starts, g);
R.gainVisited = mean(gv);
% E[tau | visited starts, observed frame fates]: gain for kept frames, 1 for lost ones.
R.tauPredVisited = (sum(gv(~fail)) + nFail) / b;
R.alphaVisited = mean(D.alpha(starts));
end

function se = tau_se(x)
%TAU_SE  Standard error of the mean tokens per block, std(x)/sqrt(n).
%   Batch means are not used: the trace is ordered (code prompts, then prose),
%   so batches of consecutive blocks differ systematically and would measure
%   the code/prose difference, not sampling error. Whole passes visit every
%   region once, which removes that variation from the mean. Check V5 confirms
%   this standard error: on the error-free link the z-scores against the exact
%   prediction stay within +-2 for every gamma.
se = std(x) / sqrt(max(numel(x), 1));
end
