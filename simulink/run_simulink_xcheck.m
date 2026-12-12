function X = run_simulink_xcheck(P, B)
%RUN_SIMULINK_XCHECK  Validation check V7: Simulink BER vs MATLAB BER.
%   Builds link_ref.slx if needed, simulates 10^6 bits per modulation at
%   Eb/N0 = 2, 4, 6, 8 dB, and compares each point with the MATLAB link-only
%   BER (B, uncoded) using both 95% Clopper-Pearson intervals.

here = fileparts(mfilename('fullpath'));
mdl = 'link_ref';
if ~exist(fullfile(here, [mdl '.slx']), 'file'), build_link_ref(P); end
load_system(fullfile(here, [mdl '.slx']));
X.EbN0dB = [2 4 6 8]; names = {'BPSK', 'QPSK', 'QAM16'};
for e = 1:numel(X.EbN0dB)
    in = Simulink.SimulationInput(mdl);
    in = in.setVariable('EbNo', X.EbN0dB(e));
    sim(in);
    for m = 1:3
        % The Error Rate Calculation block writes [BER; errors; bits] to the
        % base workspace (variable ErrBPSK / ErrQPSK / ErrQAM16).
        nm = ['Err' names{m}];
        ev = evalin('base', nm); evalin('base', ['clear ' nm]);
        ev = ev(:)';
        X.ber(m,e) = ev(1); X.errs(m,e) = ev(2); X.bits(m,e) = ev(3);
        [~, ci] = binofit(ev(2), ev(3)); X.lo(m,e) = ci(1); X.hi(m,e) = ci(2);
        idx = B.EbN0dB == X.EbN0dB(e);
        X.matlab(m,e) = B.ber(m,1,idx);
        X.overlap(m,e) = X.lo(m,e) <= B.berHi(m,1,idx) && B.berLo(m,1,idx) <= X.hi(m,e);
    end
end
close_system(mdl, 0);
X.pass = all(X.overlap(:));
s = 'FAIL'; if X.pass, s = 'PASS'; end
fprintf('  [%s] %-28s %d of %d points: Simulink and MATLAB 95%% CIs overlap\n', s, 'V7 Simulink cross-check', ...
    sum(X.overlap(:)), numel(X.overlap));
end
