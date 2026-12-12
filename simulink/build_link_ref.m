function mdl = build_link_ref(P)
%BUILD_LINK_REF  Build the Simulink reference link model link_ref.slx programmatically.
%   Three parallel chains, one per modulation, each:
%     Bernoulli Binary Generator -> {BPSK | QPSK | Rectangular 16-QAM} Modulator
%     Baseband (Gray, unit average power) -> AWGN Channel (Eb/No mode) ->
%     Demodulator Baseband (hard decision, bit output) -> Error Rate Calculation
%   Eb/No is the workspace variable EbNo. Each chain processes 1000-bit frames;
%   the stop time sets the number of frames. Used only as an independent
%   cross-check of the MATLAB BER (validation check V7).

mdl = 'link_ref';
here = fileparts(mfilename('fullpath'));
if bdIsLoaded(mdl), close_system(mdl, 0); end
new_system(mdl);
cleanup = onCleanup(@() closeIfOpen(mdl));
load_system('commrandsrc3'); load_system('commchan3'); load_system('commsink2');
load_system('commdigbbndpm3'); load_system('commdigbbndam3');
nl = newline;
src = ['commrandsrc3/Bernoulli Binary' nl 'Generator'];
awg = ['commchan3/AWGN' nl 'Channel'];
ber = ['commsink2/Error Rate' nl 'Calculation'];
lib = struct( ...
    'BPSK',  {{['commdigbbndpm3/BPSK' nl 'Modulator' nl 'Baseband'], ['commdigbbndpm3/BPSK' nl 'Demodulator' nl 'Baseband'], 1}}, ...
    'QPSK',  {{['commdigbbndpm3/QPSK' nl 'Modulator' nl 'Baseband'], ['commdigbbndpm3/QPSK' nl 'Demodulator' nl 'Baseband'], 2}}, ...
    'QAM16', {{['commdigbbndam3/Rectangular QAM' nl 'Modulator' nl 'Baseband'], ['commdigbbndam3/Rectangular QAM' nl 'Demodulator' nl 'Baseband'], 4}});
names = {'BPSK', 'QPSK', 'QAM16'};
frameBits = 1000;
for i = 1:3
    nm = names{i}; L = lib.(nm); k = L{3}; y0 = 40 + (i-1)*110;
    b.src = add_block(src, sprintf('%s/Source_%s', mdl, nm), 'Position', [30 y0 110 y0+50]);
    set_param(b.src, 'SamplesPerFrame', num2str(frameBits), 'SampleTime', sprintf('1/%d', frameBits));
    set_param(b.src, 'SeedSource', enumLike(b.src, 'SeedSource', {'Param', 'Specify', 'Dialog'}));
    set_param(b.src, 'Seed', num2str(P.seed + i));
    b.mod = add_block(L{1}, sprintf('%s/Mod_%s', mdl, nm), 'Position', [160 y0 250 y0+50]);
    b.ch  = add_block(awg, sprintf('%s/AWGN_%s', mdl, nm), 'Position', [300 y0 380 y0+50]);
    b.dem = add_block(L{2}, sprintf('%s/Demod_%s', mdl, nm), 'Position', [430 y0 520 y0+50]);
    b.err = add_block(ber, sprintf('%s/BER_%s', mdl, nm), 'Position', [600 y0-10 690 y0+60]);
    % Modulator / demodulator: Gray mapping, bit I/O, unit average power.
    if k > 1
        set_param(b.mod, 'InType', 'Bit');  set_param(b.dem, 'OutType', 'Bit');
    end
    if k == 4
        set_param(b.mod, 'PowType', 'Average Power', 'AvgPow', '1');
        set_param(b.dem, 'PowType', 'Average Power', 'AvgPow', '1');
    end
    % AWGN: Eb/No per bit, unit signal power, one sample per symbol, seeded.
    % R2026a reads NoiseMethod (noiseMode is the legacy name); set both.
    set_param(b.ch, 'NoiseMethod', enumLike(b.ch, 'NoiseMethod', {'(Eb'}));
    set_param(b.ch, 'noiseMode', enumLike(b.ch, 'noiseMode', {'(Eb'}));
    set_param(b.ch, 'EbNo', 'EbNo', 'BitsPerSymbol', num2str(k), 'SignalPower', '1', 'SamplesPerSymbol', '1');
    set_param(b.ch, 'RandomStream', enumLike(b.ch, 'RandomStream', {'seed'}));
    set_param(b.ch, 'Seed', num2str(100*P.seed + i));
    set_param(b.err, 'PMode', 'Workspace', 'WsName', ['Err' nm]);
    add_line(mdl, sprintf('Source_%s/1', nm), sprintf('Mod_%s/1', nm), 'autorouting', 'on');
    add_line(mdl, sprintf('Mod_%s/1', nm),    sprintf('AWGN_%s/1', nm), 'autorouting', 'on');
    add_line(mdl, sprintf('AWGN_%s/1', nm),   sprintf('Demod_%s/1', nm), 'autorouting', 'on');
    add_line(mdl, sprintf('Demod_%s/1', nm),  sprintf('BER_%s/2', nm), 'autorouting', 'on');
    add_line(mdl, sprintf('Source_%s/1', nm), sprintf('BER_%s/1', nm), 'autorouting', 'on');
end
set_param(mdl, 'StopTime', '999', 'SolverType', 'Fixed-step', 'Solver', 'FixedStepDiscrete');
save_system(mdl, fullfile(here, [mdl '.slx']));
end

function v = enumLike(blk, prm, keys)
% Pick the first dialog option of parameter prm whose text contains one of keys
% (option labels differ slightly between releases).
op = get_param(blk, 'ObjectParameters');
opts = op.(prm).Enum;
for k = 1:numel(keys)
    i = find(contains(opts, keys{k}, 'IgnoreCase', true), 1);
    if ~isempty(i), v = opts{i}; return; end
end
error('build_link_ref: no option of %s matches %s (options: %s)', prm, strjoin(keys, '/'), strjoin(opts, ' | '));
end

function closeIfOpen(mdl)
if bdIsLoaded(mdl), close_system(mdl, 0); end
end
