classdef pspm_tam_test < matlab.unittest.TestCase

properties (TestParameter)

    nFiles = struct( ...
        'oneFile', 1, ...
        'twoFiles', 2);

    stdExpCond = struct( ...
        'byName', 'condition_A', ...
        'byIndex', 1);

end

methods (Test)

function testSingleConditionTrialAverage(testCase, nFiles)

    sr = 10;
    duration = 50;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    response = exp(-((t - 2).^2) / (2 * 0.5^2));
    onsets = [10 20 30];

    datafiles = testCase.createTestData( nFiles, sr, duration, {response}, {onsets});

    timing.names = {'condition_1'};
    timing.onsets = {onsets};
    timing.durations = {zeros(size(onsets))};

    timings = repmat({timing}, 1, nFiles);

    [model, options] = testCase.createDefaultModel(datafiles, timings, window);

    tam = testCase.runTam(model, options);

    expected = response - response(1);

    testCase.verifyEqual(tam.data.Y{1}, expected(:), 'AbsTol', 1e-10);

    testCase.verifyEqual(tam.data.sr, repmat({sr}, 1, nFiles));

end


function testDownsamplingTo5Hz(testCase)

    sr = 10;
    duration = 50;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    response = exp(-((t - 2).^2) / (2 * 0.5^2));
    onsets = [10 20 30];

    datafiles = testCase.createTestData(1, sr, duration, {response}, {onsets});

    timing.names = {'condition_1'};
    timing.onsets = {onsets};
    timing.durations = {zeros(size(onsets))};

    [model, options] = testCase.createDefaultModel( datafiles, {timing}, window);

    model.filter = struct( 'lpfreq', 'none', 'lporder', 0, 'hpfreq', 'none', 'hporder', 0, 'down', 5, 'direction', 'bi');

    tam = testCase.runTam(model, options);

    expectedSize = [25 1];

    testCase.verifySize(tam.data.Y{1}, expectedSize);
    testCase.verifySize(tam.data.std{1}, expectedSize);
    testCase.verifySize(tam.data.sem{1}, expectedSize);
    testCase.verifySize(tam.data.X{1}, expectedSize);
    testCase.verifyEqual(tam.data.sr{1}, 5);

end


function testLowpassFilterWithoutDownsampling(testCase)

    sr = 10;
    duration = 50;
    window = 5;

    t = (0:1/sr:window-1/sr)';

    response = exp(-((t - 2).^2) / (2 * 0.5^2)) + 0.1 * sin(2*pi*4*t);

    onsets = [10 20 30];

    datafiles = testCase.createTestData( 1, sr, duration, {response}, {onsets});

    timing.names = {'condition_1'};
    timing.onsets = {onsets};
    timing.durations = {zeros(size(onsets))};

    [model, options] = testCase.createDefaultModel( datafiles, {timing}, window);

    model.filter = struct( 'lpfreq', 1, 'lporder', 1, 'hpfreq', 'none', 'hporder', 0, 'down', 'none', 'direction', 'bi');

    tam = testCase.runTam(model, options);

    testCase.verifySize(tam.data.Y{1}, [50 1]);
    testCase.verifySize(tam.data.std{1}, [50 1]);
    testCase.verifySize(tam.data.sem{1}, [50 1]);
    testCase.verifySize(tam.data.X{1}, [50 1]);

    testCase.verifyEqual(tam.data.sr{1}, 10);
    testCase.verifyTrue(tam.data.filtered);

    expected_t = (1:50)' / sr;

    testCase.verifyEqual(tam.data.X{1}, expected_t, 'AbsTol', 1e-12);

    unfiltered = response - response(1);

    testCase.verifyGreaterThan( norm(tam.data.Y{1} - unfiltered), 1e-6);

end


function testTwoSessions(testCase)

    sr = 10;
    duration = 50;
    window = 5;

    t = (0:1/sr:window-1/sr)';

    response1 = exp(-((t - 2).^2) / (2 * 0.5^2));
    response2 = 2 * response1;

    onsets = [10 20 30];

    datafiles = testCase.createTestData( 2, sr, duration, {response1; response2}, {onsets});

    timing.names = {'condition_1'};
    timing.onsets = {onsets};
    timing.durations = {zeros(size(onsets))};

    timings = {timing, timing};

    [model, options] = testCase.createDefaultModel( datafiles, timings, window);

    tam = testCase.runTam(model, options);

    expected = (response1 + response2) / 2;
    expected = expected - expected(1);

    testCase.verifyEqual( tam.data.Y{1}, expected(:), 'AbsTol', 1e-10);

    testCase.verifyEqual(tam.data.sr, {10, 10});
    testCase.verifyEqual(numel(tam.data.Y), 1);

end


function testStandardExperimentalCondition(testCase, stdExpCond)

    sr = 10;
    duration = 60;
    window = 5;

    t = (0:1/sr:window-1/sr)';

    baseResponse = exp(-((t - 2).^2) / (2 * 0.5^2));

    responseA = 0.5 * baseResponse;
    responseB = 2 * baseResponse;

    onsetsA = [10 30];
    onsetsB = [20 40];

    datafiles = testCase.createTestData( 1, sr, duration, {responseA, responseB}, {onsetsA, onsetsB});

    timing.names = {'condition_A', 'condition_B'};
    timing.onsets = {onsetsA, onsetsB};
    timing.durations = { zeros(size(onsetsA)), zeros(size(onsetsB))};

    [model, options] = testCase.createDefaultModel( datafiles, {timing}, window);

    model.std_exp_cond = stdExpCond;

    tam = testCase.runTam(model, options);

    expectedA = responseA - responseA(1);

    expectedB = responseB - responseA;
    expectedB = expectedB - expectedB(1);

    testCase.verifyEqual( tam.data.Y{1}, expectedA(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( tam.data.Y{2}, expectedB(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( tam.data.std_exp_cond.name, 'condition_A');

    testCase.verifyEqual( tam.data.std_exp_cond.ind, 1);

end


function testMarkerTimeunits(testCase, nFiles)

    sr = 10;
    duration = 50;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    response = exp(-((t - 2).^2) / (2 * 0.5^2));

    markerTimes = [10 20 30];

    datafiles = testCase.createTestData( nFiles, sr, duration, {response}, {markerTimes}, markerTimes);

    timing.names = {'condition_1'};
    timing.onsets = {[1 2 3]};
    timing.durations = {zeros(1,3)};

    timings = repmat({timing}, 1, nFiles);

    [model, options] = testCase.createDefaultModel( datafiles, timings, window);

    model.timeunits = 'markers';
    options.marker_chan = 'marker';

    tam = testCase.runTam(model, options);

    expected = response - response(1);

    testCase.verifyEqual( tam.data.Y{1}, expected(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( tam.data.sr, repmat({sr}, 1, nFiles));

end


function testZscoreNormalization(testCase)

    sr = 10;
    duration = 50;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    response = exp(-((t - 2).^2) / (2 * 0.5^2));

    onsets = [10 20 30];

    [datafiles, signals] = testCase.createTestData( 1, sr, duration, {response}, {onsets});

    y = signals{1};

    timing.names = {'condition_1'};
    timing.onsets = {onsets};
    timing.durations = {zeros(size(onsets))};

    [model, options] = testCase.createDefaultModel( datafiles, {timing}, window);

    model.norm = 1;

    tam = testCase.runTam(model, options);

    mu = mean(y, 'omitnan');
    sigma = std(y, 0, 'omitnan');

    expected = (response - mu) / sigma;
    expected = expected - expected(1);

    testCase.verifyEqual( tam.data.Y{1}, expected(:), 'AbsTol', 1e-10);

    testCase.verifyEqual(tam.data.norm, 1);

end


function testBaselineEqualWindowIsInvalid(testCase)

    sr = 10;
    duration = 50;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    response = exp(-((t - 2).^2) / (2 * 0.5^2));

    onsets = [10 20 30];

    datafiles = testCase.createTestData( 1, sr, duration, {response}, {onsets});

    timing.names = {'condition_1'};
    timing.onsets = {onsets};
    timing.durations = {zeros(size(onsets))};

    [model, options] = testCase.createDefaultModel( datafiles, {timing}, window);

    model.baseline = window;

    testCase.verifyWarning( @() pspm_tam(model, options), 'ID:invalid_input');

end


function testThreeSessionsWithTimingFiles(testCase)

    sr = 10;
    duration = 50;
    window = 5;
    nSessions = 3;

    t = (0:1/sr:window-1/sr)';
    response = exp(-((t - 2).^2) / (2 * 0.5^2));
    onsets = [10 20 30];

    datafiles = testCase.createTestData( ...
        nSessions, sr, duration, {response}, {onsets});

    timing.names = {'condition_1'};
    timing.onsets = {onsets};
    timing.durations = {zeros(size(onsets))};

    timings = repmat({timing}, 1, nSessions);

    timingfiles = testCase.createTimingFiles(timings);

    [model, options] = testCase.createDefaultModel( ...
        datafiles, timingfiles, window);

    tam = testCase.runTam(model, options);

    testCase.verifyEqual(tam.names, {'condition_1'});
    testCase.verifyEqual(tam.timing, timingfiles);
    testCase.verifyEqual( ...
        tam.data.sr, repmat({sr}, 1, nSessions));

end

function testTwoSessionsTwoConditions(testCase)

    sr = 10;
    duration = 60;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    baseResponse = exp(-((t - 2).^2) / (2 * 0.5^2));

    responseA1 = 1 * baseResponse;
    responseB1 = 2 * baseResponse;

    responseA2 = 3 * baseResponse;
    responseB2 = 4 * baseResponse;

    onsetsA1 = [10 30];
    onsetsB1 = [20 40];

    onsetsA2 = [12 32];
    onsetsB2 = [22 42];

    responses = {
        responseA1, responseB1
        responseA2, responseB2
        };

    onsets = {
        onsetsA1, onsetsB1
        onsetsA2, onsetsB2
        };

    datafiles = testCase.createTestData( 2, sr, duration, responses, onsets);

    timing1.names = {'condition_A', 'condition_B'};
    timing1.onsets = {onsetsA1, onsetsB1};
    timing1.durations = {zeros(size(onsetsA1)), zeros(size(onsetsB1))};

    timing2.names = {'condition_A', 'condition_B'};
    timing2.onsets = {onsetsA2, onsetsB2};
    timing2.durations = {zeros(size(onsetsA2)), zeros(size(onsetsB2))};

    [model, options] = testCase.createDefaultModel( datafiles, {timing1, timing2}, window);

    tam = testCase.runTam(model, options);

    expectedA = (responseA1 + responseA2) / 2;
    expectedA = expectedA - expectedA(1);

    expectedB = (responseB1 + responseB2) / 2;
    expectedB = expectedB - expectedB(1);

    testCase.verifyEqual( tam.names, {'condition_A', 'condition_B'});

    testCase.verifyEqual( tam.data.Y{1}, expectedA(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( tam.data.Y{2}, expectedB(:), 'AbsTol', 1e-10);

    testCase.verifyEqual(tam.data.sr, {sr, sr});

end

function testConditionOrderDiffersAcrossSessions(testCase)

    sr = 10;
    duration = 60;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    baseResponse = exp(-((t - 2).^2) / (2 * 0.5^2));

    responseA1 = 1 * baseResponse;
    responseB1 = 2 * baseResponse;

    responseA2 = 3 * baseResponse;
    responseB2 = 4 * baseResponse;

    onsetsA1 = [10 30];
    onsetsB1 = [20 40];

    onsetsA2 = [12 32];
    onsetsB2 = [22 42];

    % Session 1: A, B
    % Session 2: B, A
    responses = {
        responseA1, responseB1
        responseB2, responseA2
        };

    onsets = {
        onsetsA1, onsetsB1
        onsetsB2, onsetsA2
        };

    datafiles = testCase.createTestData( 2, sr, duration, responses, onsets);

    timing1.names = {'condition_A', 'condition_B'};
    timing1.onsets = {onsetsA1, onsetsB1};
    timing1.durations = {zeros(size(onsetsA1)), zeros(size(onsetsB1))};

    timing2.names = {'condition_B', 'condition_A'};
    timing2.onsets = {onsetsB2, onsetsA2};
    timing2.durations = {zeros(size(onsetsB2)), zeros(size(onsetsA2))};

    [model, options] = testCase.createDefaultModel( ...
        datafiles, {timing1, timing2}, window);

    tam = testCase.runTam(model, options);

    % Conditions should be matched by NAME, not by position.
    expectedA = (responseA1 + responseA2) / 2;
    expectedA = expectedA - expectedA(1);

    expectedB = (responseB1 + responseB2) / 2;
    expectedB = expectedB - expectedB(1);

    testCase.verifyEqual( ...
        tam.names, {'condition_A', 'condition_B'});

    testCase.verifyEqual( ...
        tam.data.Y{1}, expectedA(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( ...
        tam.data.Y{2}, expectedB(:), 'AbsTol', 1e-10);

end

function testConditionMissingInSecondSession(testCase)

    sr = 10;
    duration = 60;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    baseResponse = exp(-((t - 2).^2) / (2 * 0.5^2));

    responseA1 = 1 * baseResponse;
    responseB1 = 2 * baseResponse;

    responseA2 = 3 * baseResponse;
    responseB2 = 4 * baseResponse;

    onsetsA1 = [10 30];
    onsetsB1 = [20 40];

    onsetsA2 = [12 32];
    onsetsB2 = [];

    responses = {
        responseA1, responseB1
        responseA2, responseB2
        };

    onsets = {
        onsetsA1, onsetsB1
        onsetsA2, onsetsB2
        };

    datafiles = testCase.createTestData(2, sr, duration, responses, onsets);

    timing1.names = {'condition_A', 'condition_B'};
    timing1.onsets = {onsetsA1, onsetsB1};
    timing1.durations = {zeros(size(onsetsA1)), zeros(size(onsetsB1))};

    timing2.names = {'condition_A', 'condition_B'};
    timing2.onsets = {onsetsA2, onsetsB2};
    timing2.durations = {zeros(size(onsetsA2)), zeros(size(onsetsB2))};

    [model, options] = testCase.createDefaultModel(datafiles, {timing1, timing2}, window);

    tam = testCase.runTam(model, options);

    % A exists in both sessions.
    expectedA = (responseA1 + responseA2) / 2;
    expectedA = expectedA - expectedA(1);

    % B exists only in session 1.
    % Session 2 must therefore not contribute a zero response.
    expectedB = responseB1;
    expectedB = expectedB - expectedB(1);

    testCase.verifyEqual( tam.names, {'condition_A', 'condition_B'});

    testCase.verifyEqual( tam.data.Y{1}, expectedA(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( tam.data.Y{2}, expectedB(:), 'AbsTol', 1e-10);

end
function testConditionAbsentFromSecondSession(testCase)

    sr = 10;
    duration = 60;
    window = 5;

    t = (0:1/sr:window-1/sr)';
    baseResponse = exp(-((t - 2).^2) / (2 * 0.5^2));

    responseA1 = 1 * baseResponse;
    responseB1 = 2 * baseResponse;
    responseA2 = 3 * baseResponse;

    onsetsA1 = [10 30];
    onsetsB1 = [20 40];
    onsetsA2 = [12 32];

    %% Session 1: A and B
    datafile1 = testCase.createTestData( ...
        1, sr, duration, ...
        {responseA1, responseB1}, ...
        {onsetsA1, onsetsB1});

    %% Session 2: only A
    datafile2 = testCase.createTestData( ...
        1, sr, duration, ...
        {responseA2}, ...
        {onsetsA2});

    datafiles = {datafile1{1}, datafile2{1}};

    %% Session 1 timing: A and B
    timing1.names = {'condition_A', 'condition_B'};
    timing1.onsets = {onsetsA1, onsetsB1};
    timing1.durations = { ...
        zeros(size(onsetsA1)), ...
        zeros(size(onsetsB1))};

    %% Session 2 timing: only A
    timing2.names = {'condition_A'};
    timing2.onsets = {onsetsA2};
    timing2.durations = {zeros(size(onsetsA2))};

    [model, options] = testCase.createDefaultModel( ...
        datafiles, {timing1, timing2}, window);

    tam = testCase.runTam(model, options);

    %% Expected condition A:
    % present in both sessions
    expectedA = (responseA1 + responseA2) / 2;
    expectedA = expectedA - expectedA(1);

    %% Expected condition B:
    % present only in session 1
    expectedB = responseB1;
    expectedB = expectedB - expectedB(1);

    testCase.verifyEqual( ...
        tam.names, {'condition_A', 'condition_B'});

    testCase.verifyEqual( ...
        tam.data.Y{1}, expectedA(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( ...
        tam.data.Y{2}, expectedB(:), 'AbsTol', 1e-10);

    testCase.verifyEqual( ...
        tam.data.sr, {sr, sr});

end 
end


%% helper functions
methods (Access = private)

function [model, options] = createDefaultModel( testCase, datafiles, timing, window)

modelfile = [tempname '.mat'];

testCase.addTeardown( @() pspm_tam_test.deleteIfExists(modelfile));

model = struct();

model.modelfile = modelfile;
model.datafile = datafiles;
model.timing = timing;

model.timeunits = 'seconds';
model.window = window;
model.modelspec = 'dilation';
model.modality = 'pupil';
model.channel = 'pupil';

model.norm = 0;
model.baseline = 0;
model.norm_max = 0;

model.filter = struct( ...
    'lpfreq', 'none', ...
    'lporder', 1, ...
    'hpfreq', 'none', ...
    'hporder', 1, ...
    'down', 'none', ...
    'direction', 'bi');

options = struct();
options.overwrite = 1;

end


function tam = runTam(testCase, model, options)

[sts, tam] = pspm_tam(model, options);

testCase.assertEqual(sts, 1);

end


function timingfiles = createTimingFiles(testCase, timings)

timingfiles = cell(size(timings));

for k = 1:numel(timings)

    timing = timings{k};

    timingfiles{k} = [tempname '.mat'];

    save(timingfiles{k}, '-struct', 'timing');

    testCase.addTeardown( ...
        @() pspm_tam_test.deleteIfExists(timingfiles{k}));

end

end


function [datafiles, signals] = createTestData(testCase, nFiles, sr, duration, responses, onsets, markerTimes)
% responses:
%   1 x nCond      -> same responses for all files
%   nFiles x nCond -> different responses between files
%
% onsets:
%   1 x nCond      -> same onsets for all files
%   nFiles x nCond -> different onsets between files
%
% markerTimes:
%   optional; [] means no marker channel

if nargin < 7
markerTimes = [];
end

if size(responses, 1) == 1 && nFiles > 1
responses = repmat(responses, nFiles, 1);
end

if size(onsets, 1) == 1 && nFiles > 1
onsets = repmat(onsets, nFiles, 1);
end

datafiles = cell(1, nFiles);
signals = cell(1, nFiles);

for k = 1:nFiles

y = zeros(duration * sr, 1);

for iCond = 1:size(responses, 2)
    response = responses{k, iCond};
    condOnsets = onsets{k, iCond};

    for iTrial = 1:numel(condOnsets)

        startSample = round(condOnsets(iTrial) * sr) + 1;
        stopSample = startSample + numel(response) - 1;

        y(startSample:stopSample) =  y(startSample:stopSample) + response;

    end

end

signals{k} = y;

data = cell(1, 1);
data{1}.header = struct('chantype', 'pupil', 'sr', sr, 'units', 'a.u.');
data{1}.data = y;

if ~isempty(markerTimes)

    if iscell(markerTimes)
        thisMarkerTimes = markerTimes{k};
    else
        thisMarkerTimes = markerTimes;
    end

    data{2}.header = struct('chantype', 'marker', 'sr', 1, 'units', 'events');
    data{2}.data = thisMarkerTimes(:);

end

infos.duration = duration;
infos.durationinfo = 'Duration in seconds';
infos.source = struct();

datafiles{k} = [tempname '.mat'];

save(datafiles{k}, 'data', 'infos');

testCase.addTeardown( @() pspm_tam_test.deleteIfExists(datafiles{k}));

end

end

end


methods (Static, Access = private)

function deleteIfExists(filename)

if exist(filename, 'file')
delete(filename);
end

end

end



%% ========================================================================
%% [REGRESSION] BEGIN: regression tests from the TAM audit
%% Source: ~/Project/pspm_tam/PsPM/test/pspm_tam_regression_test.m
%% Everything between BEGIN and END below belongs to the regression tests.
%% ========================================================================

%% [REGRESSION] Properties: temporary working folder per test
properties
    workdir
end

%% [REGRESSION] Test parameters (invalid windows/baselines, gamma functions)
properties (TestParameter)
    badWindow = {0, -1, NaN, Inf, [1 2], 1i};
    badBaseline = {NaN, Inf, [0 1], 1i};
    gammaFunction = {@pspm_bf_ldrf_gm, @pspm_bf_lcrf_gm};
end

%% [REGRESSION] Setup: temp folder + restore warning state (runs for every test)
methods (TestMethodSetup)
    function setup(testCase)
        testCase.workdir = tempname;
        mkdir(testCase.workdir);
        testCase.addTeardown(@() rmdir(testCase.workdir, 's'));
        previousWarnings = warning;
        testCase.addTeardown(@() warning(previousWarnings));
    end
end

%% [REGRESSION] Tests from the TAM audit (bugs B01-B21)
% Adapted to current TAM output:
%   - recoverAmplitudeFromIndependentLeastSquares: fit.exitflag is numeric, not a cell
%   - failedOptimizationIsSavedAndMarked: failed fits are saved with fit.status = failed
methods (Test)
    function noInputReturnsFailure(testCase)
        [sts, out] = testCase.verifyWarning(@() pspm_tam(), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
        testCase.verifyEmpty(fieldnames(out));
    end
    function invalidModelReturnsFailure(testCase)
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(42), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function rejectInvalidWindow(testCase, badWindow)
        [model, options] = testCase.fixture;
        model.window = badWindow;
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function rejectInvalidBaseline(testCase, badBaseline)
        [model, options] = testCase.fixture;
        model.baseline = badBaseline;
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function rejectMissingTimeunits(testCase)
        [model, options] = testCase.fixture;
        model = rmfield(model, 'timeunits');
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function rejectUnsupportedTimeunits(testCase)
        [model, options] = testCase.fixture;
        model.timeunits = 'minutes';
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function customInputHandleWithoutBasis(testCase)
        [model, options] = testCase.fixture;
        model.if = struct('fhandle', @pspm_bf_ldrf_gm, ...
            'args', [0 2.76 .09 .31], 'lb', [0 .1 .01 0], 'ub', [0 10 2 10]);
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyTrue(all(isfinite(out.fit.Y{1})));
    end
    function customFunctionNames(testCase)
        [model, options] = testCase.fixture;
        model.if = struct('fhandle', 'pspm_bf_ldrf_gm', ...
            'args', [0 2.76 .09 .31], 'lb', [0 .1 .01 0], 'ub', [0 10 2 10]);
        model.bf = struct('fhandle', 'pspm_bf_ldrf_gm', 'args', [.2 2.4 .29 .77]);
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifySize(out.fit.Y{1}, [50 1]);
    end
    function referenceConditionFromTimingFile(testCase)
        [model, options] = testCase.fixture;
        timing = model.timing;
        timing.names{2} = 'B'; timing.onsets{2} = [5 15];
        timingfile = fullfile(testCase.workdir, 'timing.mat');
        save(timingfile, '-struct', 'timing');
        model.timing = timingfile; model.std_exp_cond = 'A';
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(out.data.std_exp_cond.ind, 1);
    end
    function rejectFractionalReferenceIndex(testCase)
        [model, options] = testCase.fixture;
        model.timing.names{2} = 'B'; model.timing.onsets{2} = [5 15];
        model.std_exp_cond = 1.5;
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function defaultMarkerChannel(testCase)
        [model, options] = testCase.fixture;
        model.timeunits = 'markers'; model.timing.onsets = {[1 2 3]};
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifySize(out.data.Y{1}, [50 1]);
    end
    function sampleAndSecondUnitsAgree(testCase)
        [model, options] = testCase.fixture;
        [~, seconds] = pspm_tam(model, options);
        model.timeunits = 'samples'; model.window = 50;
        model.timing.onsets = {model.timing.onsets{1}*10+1};
        [sts, samples] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(samples.data.Y, seconds.data.Y, 'AbsTol', 1e-12);
        testCase.verifyEqual(samples.fit.args, seconds.fit.args, 'AbsTol', 1e-8);
        testCase.verifyEqual(samples.infos.duration, 5);
    end
    function sampleWindowBaselineInSeconds(testCase)
        [model, options, response] = testCase.fixture;
        model.timeunits = 'samples'; model.window = 50; model.baseline = .2;
        model.timing.onsets = {model.timing.onsets{1}*10+1};
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(out.data.Y{1}, response-response(3), 'AbsTol', 1e-12);
    end
    function onsetOutsideRecordingRejected(testCase)
        [model, options] = testCase.fixture;            % recording is 40 s long
        model.timing.onsets = {[10 20 500]};
        sts = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end  
    function conditionsInLaterSessionsAreIncluded(testCase)
        [model, options, response] = testCase.fixture;
        model.datafile = {model.datafile, model.datafile};
        timingA = model.timing; timingB = timingA; timingB.names = {'B'};
        model.timing = {timingA, timingB};
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(out.names, {'A','B'});
        testCase.verifyEqual(out.data.Y{2}, response-response(1), 'AbsTol', 1e-12);
    end
    function perSessionChannelSelection(testCase)
        [model, options] = testCase.fixture;
        model.datafile = {model.datafile, model.datafile};
        model.timing = {model.timing, model.timing};
        model.channel = {1, 1};
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(out.data.sr, {10,10});
    end
    function emptyConditionRejected(testCase)
        [model, options] = testCase.fixture;
        model.timing.onsets = {[]};
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
        testCase.verifyFalse(isfile(model.modelfile));
    end
    function allMissingRejected(testCase)
        [model, options] = testCase.fixture;
        testCase.replaceData(model.datafile, @(y) NaN(size(y)));
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function infinityRejected(testCase)
        [model, options] = testCase.fixture;
        testCase.replaceData(model.datafile, @(y) y+Inf);
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function constantNormalizationRejected(testCase)
        [model, options] = testCase.fixture;
        model.norm = 1;
        testCase.replaceData(model.datafile, @(y) ones(size(y)));
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function missingEpochsAreUsed(testCase)
        [model, options, response] = testCase.fixture;
        input = load(model.datafile);
        input.data{1}.data(101:150) = 100*response;
        save(model.datafile, '-struct', 'input');
        model.missing = [10 15]; % missing epochs are half-open [onset, offset)
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(out.data.Y{1}, response-response(1), 'AbsTol', 1e-10);
    end
    function fitRuntimeErrorIsMarkedFailed(testCase)
        [model, options] = testCase.fixture;
        model.if = struct('fhandle', @(p) [1 2]*[3 4], 'args', 1, 'lb', 0, 'ub', 2);   % input function throws
        [sts, out] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:tam_fit_error');
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(out.fit.status, 'failed');
        testCase.verifyTrue(isnan(out.fit.exitflag(1)));
        testCase.verifyTrue(all(isnan(out.fit.Y{1})));
    end
    function remainingNaNsAreExcludedFromFit(testCase)
        [model, options] = testCase.fixture;
        input = load(model.datafile);
        input.data{1}.data([110 210 310]) = NaN;
        save(model.datafile, '-struct', 'input');
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyTrue(isnan(out.data.Y{1}(10)));
        testCase.verifyTrue(all(isfinite(out.fit.Y{1})));
        testCase.verifyTrue(isfinite(out.fit.rss{1}));
    end
    function zeroPeakNormalizationRejected(testCase)
        [model, options] = testCase.fixture;
        model.norm_max = 1;
        testCase.replaceData(model.datafile, @(y) zeros(size(y)));
        [sts, ~] = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:invalid_input');
        testCase.verifyEqual(sts, -1);
    end
    function peakNormalizationScalesDispersion(testCase)
        [model, options, response] = testCase.fixture;
        input = load(model.datafile);
        input.data{1}.data(101:150) = response;
        input.data{1}.data(201:250) = 2*response;
        input.data{1}.data(301:350) = 3*response;
        save(model.datafile, '-struct', 'input');
        [~, raw] = pspm_tam(model, options);
        model.norm_max = 1;
        [sts, normalized] = pspm_tam(model, options);
        peak = max(raw.data.Y{1});
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(normalized.data.std{1}, raw.data.std{1}/peak, 'AbsTol', 1e-12);
        testCase.verifyEqual(normalized.data.sem{1}, raw.data.sem{1}/peak, 'AbsTol', 1e-12);
    end
    function columnFunctionOutput(testCase)
        [model, options] = testCase.fixture;
        model.bf = struct('fhandle', @(p) pspm_bf_ldrf_gm(p).', 'args', [.2 2.4 .29 .77]);
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifySize(out.fit.Y{1}, [50 1]);
        testCase.verifyTrue(isfinite(out.fit.rss{1}));
    end
    function nonintegerResamplingUsesUniformTime(testCase)
        [model, options] = testCase.fixture;
        model.filter.down = 7;
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(diff(out.data.X{1}), ones(34,1)/7, 'AbsTol', 1e-12);
    end
    function warningConfigurationPreserved(testCase)
        [model, options] = testCase.fixture;
        warning('off', 'MATLAB:nearlySingularMatrix');
        before = warning;
        pspm_tam(model, options);
        testCase.verifyEqual(warning, before);
    end
    function constrictionDefaultIsUsable(testCase)
        [model, options] = testCase.fixture;
        model.modelspec = 'constriction';
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyTrue(all(isfinite(out.fit.Y{1})));
    end
    function fractionalGammaOffsetHasConsistentLength(testCase, gammaFunction)
        [y, x] = gammaFunction([.1 5 .25 2.4 .29 .77]);
        testCase.verifySize(y, [1 50]);
        testCase.verifySize(x, [1 50]);
        testCase.verifyTrue(all(isfinite(y)));
    end
    function gammaMatchesPaperEquation(testCase, gammaFunction)
        [y, ~] = gammaFunction([.01 5 .2 2.4 .29 .77]);
        u = (.01:.01:4.8);
        expected = [zeros(1,20), .77*u.^(2.4-1).*exp(-u/.29)/(gamma(2.4)*.29^2.4)];
        testCase.verifyEqual(y, expected, 'AbsTol', 1e-12);
    end
    function knownConvolutionAndSaveReload(testCase)
        [model, options] = testCase.fixture;
        p = [0 3 .1 .05];
        response = conv(pspm_bf_ldrf_gm([.1 5 p]), pspm_bf_ldrf_gm([.1 5 .2 2.4 .29 .77]));
        response = response(1:50).';
        input = load(model.datafile);
        for start = [101 201 301], input.data{1}.data(start:start+49) = response; end
        save(model.datafile, '-struct', 'input');
        model.if = struct('fhandle','pspm_bf_ldrf_gm','args',p,'lb',p,'ub',p);
        [sts, out] = pspm_tam(model, options);
        testCase.verifyEqual(sts, 1);
        testCase.verifyEqual(out.fit.Y{1}, response, 'AbsTol', 1e-12);
        testCase.verifyEqual(out.fit.args{1}, p, 'AbsTol', 1e-12);
        [loadSts, loaded, type] = pspm_load1(model.modelfile, 'all');
        testCase.verifyEqual(loadSts, 1); testCase.verifyEqual(type, 'tam');
        testCase.verifyEqual(loaded.fit, out.fit);
    end
    function recoverAmplitudeFromIndependentLeastSquares(testCase)
        [model, options] = testCase.fixture;
        u = (.1:.1:5);
        input = u.^2.*exp(-u/.1)/(gamma(3)*.1^3);
        v = (.1:.1:4.8);
        basis = [0 0 .77*v.^1.4.*exp(-v/.29)/(gamma(2.4)*.29^2.4)];
        q = conv(input,basis).';
        target = .05*q(1:50);
        file = load(model.datafile);
        for start = [101 201 301], file.data{1}.data(start:start+49) = target; end
        save(model.datafile, '-struct', 'file');
        model.if = struct('fhandle',@(p) p(end)*input,'args',.03,'lb',0,'ub',1);
        expected = (q(1:50)'*target)/(q'*q);
        [sts, out] = pspm_tam(model,options);
        testCase.verifyEqual(sts,1);
        testCase.verifyEqual(out.fit.args{1},expected,'AbsTol',1e-6);
        testCase.verifyGreaterThan(out.fit.exitflag(1),0);
        testCase.verifyEqual(out.fit.rss{1},sum(([target;zeros(49,1)]-q*expected).^2),'AbsTol',1e-8);
    end
    function failedOptimizationIsSavedAndMarked(testCase)
        [model, options] = testCase.fixture;
        model.window = 10;
        testCase.replaceData(model.datafile,@(y) zeros(size(y)));
        model.if = struct('fhandle',@pspm_tam_test.rosenbrockInput, ...
            'args',repmat([-1.2 1],1,20),'lb',-Inf(1,40),'ub',Inf(1,40));
        model.bf = struct('fhandle',@(p) [1 zeros(1,round(p(2)/p(1))-1)],'args',[]);
        [sts, out] = testCase.verifyWarning(@() pspm_tam(model,options),'ID:fmincon');
        testCase.verifyEqual(sts, 1);                          % result file is written
        testCase.verifyTrue(isfile(model.modelfile));
        testCase.verifyEqual(out.fit.status, 'failed');        % but marked as failed
        testCase.verifyFalse(out.fit.converged(1));
        testCase.verifyLessThanOrEqual(out.fit.exitflag(1), 0);
        testCase.verifyTrue(all(isnan(out.fit.Y{1})));           % no fake fit values
        testCase.verifyTrue(all(isnan(out.fit.args{1})));
        saved = load(model.modelfile);                          % status survives saving
        testCase.verifyEqual(saved.tam.fit.status, 'failed');
    end
    function mixedSampleRatesAgreeAfterResampling(testCase)
        [model, options] = testCase.fixture;
        file = load(model.datafile);
        file.data{1}.data = repelem(file.data{1}.data,2);
        file.data{1}.header.sr = 20;
        secondfile=fullfile(testCase.workdir,'second.mat'); save(secondfile,'-struct','file');
        model.datafile={secondfile,model.datafile};
        model.timing={model.timing,model.timing};
        [sts,out]=pspm_tam(model,options);
        testCase.verifyEqual(sts,1);
        testCase.verifyEqual(out.input.sr,{20 10});
        testCase.verifyEqual(out.data.sr,{10 10});
        testCase.verifySize(out.data.Y{1},[50 1]);
    end
    function baselineBeyondSampleWindowRejected(testCase)
        [model, options] = testCase.fixture;
        model.timeunits='samples'; model.window=50; model.baseline=5;
        [sts,~]=testCase.verifyWarning(@() pspm_tam(model,options),'ID:invalid_input');
        testCase.verifyEqual(sts,-1);
    end
    function partialLastTrialUsesObservedValues(testCase)
        [model, options] = testCase.fixture;
        model.timing.onsets={[38]};
        [sts,out]=pspm_tam(model,options);
        testCase.verifyEqual(sts,1);
        testCase.verifyTrue(all(isnan(out.data.Y{1}(21:end))));
        testCase.verifyTrue(isfinite(out.fit.rss{1}));
    end
    function repeatFitsAreDeterministic(testCase)
        [model,options]=testCase.fixture;
        [~,first]=pspm_tam(model,options); [~,second]=pspm_tam(model,options);
        testCase.verifyEqual(first.fit,second.fit);
    end
    function segmentSemUsesObservedTrialCount(testCase)
        timing=struct('names',{{'A'}},'onsets',{{[0 2 4]}});
        [sts,out]=pspm_extract_segments('data',[1;3;NaN;NaN;2;4],1,timing,struct('length',2));
        testCase.verifyEqual(sts,1);
        testCase.verifyEqual(out.segments{1}.sem,[.5 .5],'AbsTol',1e-12);
    end
    function tamSemUsesObservedTrialCount(testCase)
        [model,options,response]=testCase.fixture;
        input=load(model.datafile);
        input.data{1}.data(301:350)=3*response;
        save(model.datafile,'-struct','input');
        model.missing=[20 25];
        [sts,out]=pspm_tam(model,options);
        testCase.verifyEqual(sts,1);
        testCase.verifyEqual(out.data.sem{1},response,'AbsTol',1e-12);
    end
    function wrongModalityRejected(testCase)
        [model,options]=testCase.fixture;
        input=load(model.datafile);input.data{1}.header.chantype='scr';
        save(model.datafile,'-struct','input'); model.channel=1;
        [sts,~]=testCase.verifyWarning(@() pspm_tam(model,options),'ID:unexpected_channeltype');
        testCase.verifyEqual(sts,-1);
        testCase.verifyFalse(isfile(model.modelfile));
    end
    function failedFitsAreSummarizedInWarning(testCase)
        [model, options] = testCase.fixture;
        model.if = struct('fhandle', @(p) [1 2]*[3 4], 'args', 1, 'lb', 0, 'ub', 2);   % fit cannot succeed
        sts = testCase.verifyWarning(@() pspm_tam(model, options), 'ID:tam_fits_failed');
        testCase.verifyEqual(sts, 1);                    % result is still saved
    end
    function wrongMarkerChannelRejected(testCase)
        [model,options]=testCase.fixture;
        model.timeunits='markers'; model.timing.onsets={1:3}; options.marker_chan=1;
        [sts,~]=testCase.verifyWarning(@() pspm_tam(model,options),'ID:unexpected_channeltype');
        testCase.verifyEqual(sts,-1);
        testCase.verifyFalse(isfile(model.modelfile));
    end
end

%% [REGRESSION] Static helper (input function that makes fmincon fail; must stay public)
methods (Static)
    function y=rosenbrockInput(p)
        x=p(3:end);
        y=[10*(x(2:end)-x(1:end-1).^2),1-x(1:end-1)];
        y=[y zeros(1,round(p(2)/p(1))-numel(y))];
    end
end

%% [REGRESSION] Private helpers (fixture, replaceData)
methods (Access = private)
    function [model, options, response] = fixture(testCase)
        sr = 10; t = (0:49)'/sr;
        response = exp(-((t-2).^2)/(2*.5^2));
        data = {struct('header',struct('chantype','pupil','sr',sr,'units','mm'), 'data',zeros(400,1)), ...
            struct('header',struct('chantype','marker','sr',1,'units','events'), 'data',[10;20;30])};
        for start = [101 201 301], data{1}.data(start:start+49) = response; end
        infos = struct('duration',40,'durationinfo','seconds','source',struct());
        filename = fullfile(testCase.workdir, 'input.mat'); save(filename,'data','infos');
        model = struct('datafile',filename,'modelfile',fullfile(testCase.workdir,'model.mat'), ...
            'timing',struct('names',{{'A'}},'onsets',{{[10 20 30]}}), ...
            'window',5,'timeunits','seconds','norm',0);
        model.filter = struct('lpfreq','none','lporder',1,'hpfreq','none', ...
            'hporder',1,'down','none','direction','bi');
        options = struct('overwrite',1);
    end
    function replaceData(~, filename, f)
        input = load(filename); input.data{1}.data = f(input.data{1}.data);
        save(filename, '-struct', 'input');
    end
end

%% ========================================================================
%% [REGRESSION] END
%% ========================================================================

end
