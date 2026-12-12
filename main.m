%MAIN  Single entry point: runs every stage and regenerates every report figure.
%
%   Channel-Aware Speculative Decoding for Edge-Cloud LLM Inference
%   DIGDACM Term Project, Track A (simulation). See README.md.
%
%   Usage (MATLAB R2026a, current folder = project root):
%       main                 full run (about 22 minutes without cached results), figures in figures/out/
%       QUICK = true; main   smoke run with 10x smaller Monte Carlo budgets
%       FORCE = true; main   recompute every stage even if results/*.mat exist
%
%   Stages (each result is cached in results/<stage>.mat):
%     0  trace        data/traces.mat (committed; regenerate with python/export_trace.py)
%     1  source       entropy and acceptance statistics          -> Fig. 3
%     2  pcm          uniform vs mu-law PCM: SQNR, alpha(n_b)      -> Fig. 4
%     3  ber          link-only BER of 3 modulations x 2 codes     -> Fig. 5
%     4  grid         full-link Monte Carlo (Algorithm 1)          -> Figs. 6, 7
%        nblink       full-link E[tau] vs n_b                      -> Fig. 4(c)
%     5  throughput   Eq. (3), gamma*, speedup                     -> Fig. 8
%     6  simulink     Simulink cross-check of the BER (V7)         -> Fig. 5 markers
%     V  validation   checks V0-V6, printed PASS/FAIL
%     7  figures      figures/make_fig_*.m, tables in results/tables/

if ~exist('QUICK', 'var'), QUICK = false; end
if ~exist('FORCE', 'var'), FORCE = false; end
root = fileparts(mfilename('fullpath'));
addpath(fullfile(root, 'config'), fullfile(root, 'validation'), ...
        fullfile(root, 'simulink'), fullfile(root, 'figures'));
addpath(genpath(fullfile(root, 'src')));

P = params(QUICK);
if ~exist(P.results, 'dir'), mkdir(P.results); end
if ~exist(P.figOut, 'dir'), mkdir(P.figOut); end
tMain = tic;

% ---- Stage 0: model trace ----
if ~exist(P.trace, 'file')
    fprintf('Stage 0: trace missing, running python/export_trace.py ...\n');
    py = fullfile(root, '.venv', 'Scripts', 'python.exe');
    if ~exist(py, 'file'), py = 'python'; end
    status = system(sprintf('"%s" "%s"', py, fullfile(root, 'python', 'export_trace.py')));
    assert(status == 0, 'Trace export failed; see README (Python setup).');
end
T = load_trace(P.trace);
fprintf('Trace: %d positions from %d prompts; T_q = %.1f ms, T_p(0) = %.1f ms\n', ...
    T.N, max(T.prompt), 1e3*T.Tq, 1e3*T.Tp(1));

stage = @(name) fullfile(P.results, [name '.mat']);
need  = @(name) FORCE || ~exist(stage(name), 'file');

% ---- Stage 1: source statistics ----
if need('source'), fprintf('Stage 1: source statistics\n');
    Ssrc = analyze_source(T, P); save(stage('source'), 'Ssrc');
else, load(stage('source'), 'Ssrc'); end

% ---- Stage 2: PCM sweep ----
if need('pcm'), fprintf('Stage 2: PCM sweep\n');
    Spcm = run_pcm_sweep(T, P); save(stage('pcm'), 'Spcm');
else, load(stage('pcm'), 'Spcm'); end

% ---- Stage 3: link-only BER ----
if need('ber'), fprintf('Stage 3: link-only BER sweep\n');
    Sber = run_ber_sweep(P); save(stage('ber'), 'Sber');
else, load(stage('ber'), 'Sber'); end

% ---- Stage 4: full-link grid and n_b sweep ----
if need('grid'), fprintf('Stage 4: full-link grid (Algorithm 1)\n');
    G = run_link_grid(T, P); save(stage('grid'), 'G');
else, load(stage('grid'), 'G'); end
if need('nblink'), fprintf('Stage 4b: full-link n_b sweep\n');
    Snb = run_nb_link_sweep(T, P); save(stage('nblink'), 'Snb');
else, load(stage('nblink'), 'Snb'); end

% ---- Stage 4c: statistics of the real frames (16-QAM loading) ----
if need('frames'), fprintf('Stage 4c: frame bit statistics\n');
    F = frame_statistics(T, P); save(stage('frames'), 'F');
else, load(stage('frames'), 'F'); end

% ---- Stage 5: throughput ----
Sthr = run_throughput(T, P, G); save(stage('throughput'), 'Sthr');

% ---- Stage 6: Simulink cross-check ----
if need('simulink'), fprintf('Stage 6: Simulink cross-check\n');
    if FORCE || ~exist(fullfile(root, 'simulink', 'link_ref.slx'), 'file'), build_link_ref(P); end
    X = run_simulink_xcheck(P, Sber); save(stage('simulink'), 'X');
else, load(stage('simulink'), 'X'); end

% ---- Validation ----
fprintf('Validation:\n');
V0 = check_fast_path(P);
V = run_validation(T, P, Sber, G); V.V0 = V0; V.V7 = X;
save(stage('validation'), 'V');

% ---- Stage 7: figures and tables ----
fprintf('Stage 7: figures\n');
R = struct('P', P, 'T', T, 'Ssrc', Ssrc, 'Spcm', Spcm, 'Sber', Sber, 'G', G, ...
           'Snb', Snb, 'Sthr', Sthr, 'X', X, 'V', V, 'F', F);
make_fig_source(R); make_fig_pcm(R); make_fig_ber(R); make_fig_fer(R);
make_fig_tau(R); make_fig_throughput(R);
make_tables(R);
fprintf('Done in %.1f min. Figures: %s\n', toc(tMain)/60, P.figOut);
