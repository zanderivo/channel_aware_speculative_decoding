function P = params(quick)
%PARAMS  All system and simulation parameters in one struct (report Table II).
%   P = params()       full run (used for every figure in the report)
%   P = params(true)   QUICK smoke run: Monte Carlo budgets cut by 10x
%
%   Every random draw in the project is seeded from P.seed.

if nargin < 1, quick = false; end
P.quick = quick;
P.seed  = 42;

% ---- Paths ----
P.root    = fileparts(fileparts(mfilename('fullpath')));
P.trace   = fullfile(P.root, 'data', 'traces.mat');
P.results = fullfile(P.root, 'results');
P.figOut  = fullfile(P.root, 'figures', 'out');

% ---- Source formatting (draft distribution) ----
P.K        = 4;              % top-K draft entries sent per token
P.idBits   = 16;             % ceil(log2(49152)) = 16-bit token IDs
P.nb       = 8;              % PCM bits per probability (baseline)
P.nbSweep  = [2 3 4 6 8];
P.laws     = {'uniform', 'mulaw'};
P.law      = 'uniform';      % baseline quantizer
P.mu       = 255;            % mu-law constant

% ---- Synchronous frame ----
P.syncFlag = [0 1 1 1 1 1 1 0];   % 8-bit flag 0x7E; header = flag + 8-bit gamma
P.hdrBits  = 16;
P.crcPoly  = 'z^16 + z^12 + z^5 + 1';   % CRC-16 (CCITT generator)
P.crcBits  = 16;

% ---- Additive (synchronous) scrambler, IEEE 802.11 generator ----
% Applied to the transmitted bits right before the modulator and removed right
% after the demodulator. It whitens the structured frame bits (token IDs and
% small probability codes are mostly 0s), so 16-QAM symbols are equiprobable
% and the mean symbol energy equals the nominal 1 used to set the noise.
% Additive scrambling maps each channel bit error to exactly one bit error.
P.scrPoly  = 'z^7 + z^4 + 1';     % period 127
P.scrInit  = ones(1, 7);          % register reset at the start of every frame

% ---- Lookahead ----
P.gamma      = 5;
P.gammaSweep = [1 3 5 7];

% ---- Modulation and channel ----
P.mods       = {'BPSK', 'QPSK', '16QAM'};
P.bitsPerSym = [1 2 4];
P.codes      = {'none', 'hamming'};   % CRC-16 only, or Hamming(7,4) + CRC-16
P.B          = 100e3;                 % channel bandwidth (Hz)
P.d          = 0;                     % pulse-shaping factor, B = (1+d) S
P.S          = P.B / (1 + P.d);       % signal (symbol) rate, baud
P.EbN0dB     = 0:16;                  % sweep, dB per information (frame) bit
P.Trtt       = 20e-3;                 % edge-cloud round trip (s)

% ---- Monte Carlo budgets (full-link, Algorithm 1) ----
% Whole passes over the trace. After each pass the run stops when
%   (frame errors >= maxFrameErr AND 95% half-width of E[tau] <= tauHalfWidth)
%   OR blocks >= maxBlocks.
% The half-width condition keeps points near the knee of the curves (many
% frame errors, large spread of tau) running until E[tau] is resolved.
P.maxFrameErr  = 100;   % frame errors ...
P.tauHalfWidth = 0.04;  % ... and E[tau] known to +-0.04 tokens (95%) ...
P.maxBlocks    = 1e4;   % ... or this many blocks

% ---- Link-only BER sweep ----
P.berMinErr  = 200;     % stop a point after this many bit errors ...
P.berMaxBits = 1e7;     % ... or this many bits
P.berChunk   = 1e6;     % bits per vectorized chunk (multiple of 4*7)

if quick
    P.maxBlocks  = P.maxBlocks / 10;    % in practice: one pass per configuration
    P.maxFrameErr = 30;
    P.tauHalfWidth = 0.15;
    P.EbN0dB     = 0:2:16;
    P.berMaxBits = P.berMaxBits / 10;
    P.results = fullfile(P.root, 'results', 'quick');
    P.figOut  = fullfile(P.root, 'figures', 'out', 'quick');
end
end
