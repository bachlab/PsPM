classdef pspm_sf_test < matlab.unittest.TestCase
  % ● Description
  %   Unit tests for pspm_sf and pspm_sf_mp.
  %   Every test creates its own 100 s data file (SCR + marker channel).
  %   Fast methods (scl, auc, mp) are used wherever possible.
  % ● Authorship
  %   (C) 2022 Teddy, rewritten 2026

  properties
    datafile
    modelfile
    sr
    marker_times
  end

  methods (TestMethodSetup)
    function create_data(this)
      global settings
      if isempty(settings), pspm_init; end
      this.datafile = [tempname, '.mat'];
      this.modelfile = [tempname, '.mat'];
      channels = {struct('chantype', 'scr'), struct('chantype', 'marker')};
      pspm_testdata_gen(channels, 100, this.datafile);
      [~, ~, data] = pspm_load_data(this.datafile);
      this.sr = data{1}.header.sr;
      this.marker_times = data{2}.data(:);
      this.addTeardown(@() pspm_sf_test.delete_file(this.datafile));
      this.addTeardown(@() pspm_sf_test.delete_file(this.modelfile));
    end
  end

  methods (Static)
    function delete_file(fn)
      if exist(fn, 'file'), delete(fn); end
    end
  end

  methods
    function sf = run_sf(this, method, timeunits, timing, missing)
      % Run pspm_sf on the test file and check that it succeeded.
      model = struct('datafile', this.datafile, 'modelfile', this.modelfile, 'timeunits', timeunits);
      model.method = method;
      model.timing = {timing};
      if nargin > 4, model.missing = {missing}; end
      options = struct('dispwin', 0, 'overwrite', 1);
      [sts, sf] = pspm_sf(model, options);
      this.verifyEqual(sts, 1);
    end

    function scr = get_scr(this, seconds)
      % First seconds of the SCR channel, for calling pspm_sf_mp directly.
      [~, ~, data] = pspm_load_data(this.datafile);
      scr = data{1}.data(1:round(seconds * this.sr));
    end
  end

  methods (Test)
    %% pspm_sf
    function invalid_input(this)
      this.verifyWarning(@() pspm_sf(), 'ID:invalid_input');
      model = struct('datafile', this.datafile, 'modelfile', this.modelfile, 'timeunits', 'minutes', 'timing', {{[10 20]}});
      this.verifyWarning(@() pspm_sf(model), 'ID:invalid_input');
    end

    function seconds_windows_are_one_based(this)
      % Time t corresponds to sample round(t * sr) + 1, for raw (scl) and filtered (auc) data.
      sf = this.run_sf({'scl', 'auc'}, 'seconds', [10 20]);
      for k = 1:2
        expected = [10 20] * sf.model{k}(1).sr + 1;
        this.verifyEqual(sf.model{k}(1).samples, expected);
      end
      this.verifyTrue(all(isfinite(sf.stats)));
    end

    function samples_give_same_result_as_seconds(this)
      in_seconds = this.run_sf({'scl', 'auc'}, 'seconds', [10 20; 30 60]);
      in_samples = this.run_sf({'scl', 'auc'}, 'samples', [10 20; 30 60] * this.sr + 1);
      this.verifyEqual(in_samples.stats, in_seconds.stats);
      for k = 1:2
        this.verifyEqual(in_samples.model{k}(2).samples, in_seconds.model{k}(2).samples);
      end
    end

    function markers_use_marker_times(this)
      sf = this.run_sf({'scl'}, 'markers', [2 5]);
      expected = round(this.marker_times([2 5])' * this.sr) + 1;
      this.verifyEqual(sf.model{1}(1).samples, expected);
    end

    function whole_uses_all_data(this)
      sf = this.run_sf({'scl'}, 'whole', []);
      this.verifyEqual(size(sf.stats), [1 1]);
      this.verifyEqual(sf.model{1}(1).samples, [1 numel(sf.data{1})]);
    end

    function epoch_outside_file_gives_nan(this)
      % The data file is 100 s long, so the second epoch is invalid.
      sf = this.run_sf({'scl', 'auc'}, 'seconds', [10 20; 90 120]);
      this.verifyTrue(all(isfinite(sf.stats(1, :))));
      this.verifyTrue(all(isnan(sf.stats(2, :))));
    end

    function too_short_epoch_gives_nan(this)
      sf = this.run_sf({'scl'}, 'seconds', [10 20; 30 30.01]);
      this.verifyTrue(isfinite(sf.stats(1)));
      this.verifyTrue(isnan(sf.stats(2)));
    end

    function second_missing_epoch_is_used(this)
      % Only the second missing epoch (3 s) is longer than options.missingthresh (2 s).
      % DCM must see it and skip the estimation; before the fix only the first epoch was used.
      sf = this.run_sf({'dcm'}, 'seconds', [10 25], [12 12.5; 18 21]);
      this.verifyTrue(isnan(sf.stats));
      this.verifySubstring(sf.model{1}(1).inv.warning, 'more than');
    end

    function mp_gives_result_in_sf(this)
      % pspm_sf_mp did not return sts = 1 before, so its result was lost.
      sf = this.run_sf({'mp'}, 'seconds', [10 30]);
      this.verifyTrue(isfinite(sf.stats));
      this.verifyNotEmpty(sf.model{1}(1).inv);
    end
    function nonexistent_marker_gives_nan(this)
        % Epoch 2 ends at a marker number that does not exist.
        sf = this.run_sf({'scl'}, 'markers', [2 5; 2 numel(this.marker_times) + 1]);
        this.verifyTrue(isfinite(sf.stats(1)));
        this.verifyTrue(isnan(sf.stats(2)));
    end

    function invalid_timing_returns_error(this)
        % Timing file does not exist: no success status and no model file.
        model = struct('datafile', this.datafile, 'modelfile', this.modelfile, 'timeunits', 'seconds');
        model.method = {'scl'};
        model.timing = {[tempname, '.mat']};
        ws = warning('off', 'all'); this.addTeardown(@() warning(ws));
        [sts, sf] = pspm_sf(model, struct('dispwin', 0, 'overwrite', 1));
        this.verifyEqual(sts, -1);
        this.verifyEmpty(sf);
        this.verifyFalse(exist(this.modelfile, 'file') == 2);
    end

    function early_return_assigns_outputs(this)
        % Invalid input with both outputs requested must not crash.
        model = struct('datafile', this.datafile, 'modelfile', this.modelfile, 'timeunits', 'minutes');
        model.method = {'scl'};
        model.timing = {[10 20]};
        ws = warning('off', 'all'); this.addTeardown(@() warning(ws));
        [sts, sf] = pspm_sf(model, struct('dispwin', 0));
        this.verifyEqual(sts, -1);
        this.verifyEmpty(sf);
    end


    %% pspm_sf_mp
    function mp_uses_default_theta(this)
      model = struct('scr', this.get_scr(20), 'sr', this.sr);
      [sts, out] = pspm_sf_mp(model, struct('dispwin', 0));
      this.verifyEqual(sts, 1);
      this.verifyEqual(out.theta, pspm_sf_theta);
    end

    function mp_uses_custom_theta(this)
      model = struct('scr', this.get_scr(20), 'sr', this.sr);
      theta = pspm_sf_theta;
      theta(2) = 5;
      [sts, out] = pspm_sf_mp(model, struct('dispwin', 0, 'theta', theta));
      this.verifyEqual(sts, 1);
      this.verifyEqual(out.theta, theta);
    end

    function mp_rejects_invalid_theta(this)
      model = struct('scr', this.get_scr(20), 'sr', this.sr);
      this.verifyWarning(@() pspm_sf_mp(model, struct('dispwin', 0, 'theta', [1 2 3])), 'ID:invalid_input');
      this.verifyWarning(@() pspm_sf_mp(model, struct('dispwin', 0, 'theta', [1 2 3 4 NaN])), 'ID:invalid_input');
    end


    function mp_rejects_unstable_euler(this)
        % Default theta at 1 Hz: the Euler step makes the response grow without bound.
        scr = this.get_scr(60);
        scr = scr(1:round(this.sr):end);
        this.verifyWarning(@() pspm_sf_mp(struct('scr', scr, 'sr', 1), struct('dispwin', 0)), 'ID:invalid_input');
        % Unstable custom coefficients at the normal sampling rate
        theta = pspm_sf_theta;
        theta(1:3) = [1 100 1];
        model = struct('scr', this.get_scr(20), 'sr', this.sr);
        this.verifyWarning(@() pspm_sf_mp(model, struct('dispwin', 0, 'theta', theta)), 'ID:invalid_input');
    end

    function mp_constant_signal_gives_no_sf(this)
        [sts, out] = pspm_sf_mp(struct('scr', ones(200, 1), 'sr', 10), struct('dispwin', 0));
        this.verifyEqual(sts, 1);
        this.verifyEqual(out.n, 0);
        this.verifyEqual(out.f, 0);
    end

    function mp_dictionary_has_no_nan(this)
        model = struct('scr', this.get_scr(20), 'sr', this.sr);
        [sts, out] = pspm_sf_mp(model, struct('dispwin', 0, 'diagnostics', 1));
        this.verifyEqual(sts, 1);
        this.verifyFalse(any(isnan(out.D.D(:))));
    end
    %% pspm_sf_scl and pspm_sf_auc
    function scl_auc_ignore_missing_samples(this)
        % Samples 4-5 are an artefact marked as missing.
        miss = [0 0 0 1 1 0 0 0]';
        [sts, scl] = pspm_sf_scl(struct('scr', [2 2 2 50 50 2 2 2]', 'sr', 10, 'missing_data', miss));
        this.verifyEqual(sts, 1);
        this.verifyEqual(scl, 2);
        [sts, auc] = pspm_sf_auc(struct('scr', [1 2 3 -40 -40 3 2 1]', 'sr', 10, 'missing_data', miss));
        this.verifyEqual(sts, 1);
        this.verifyEqual(auc, mean([0 1 2 2 1 0]));
    end

    function scl_auc_ignore_nan(this)
        [~, scl] = pspm_sf_scl(struct('scr', [2 NaN 4]', 'sr', 10));
        this.verifyEqual(scl, 3);
        [~, auc] = pspm_sf_auc(struct('scr', [1 NaN 3]', 'sr', 10));
        this.verifyEqual(auc, 1);
    end

    function auc_integer_data(this)
        % int8: 100 - (-100) would saturate at 127
        [~, auc] = pspm_sf_auc(struct('scr', int8([100 -100 0])', 'sr', 10));
        this.verifyEqual(auc, mean([200 0 100]));
    end

    function scl_auc_all_missing_return_error(this)
        model = struct('scr', [1 2 3]', 'sr', 10, 'missing_data', [1 1 1]');
        this.verifyWarning(@() pspm_sf_scl(model), 'ID:invalid_input');
        this.verifyWarning(@() pspm_sf_auc(model), 'ID:invalid_input');
    end

    function sf_scl_uses_missing_epoch(this)
        % Through pspm_sf: missing epoch 15-20 s inside the analysis window 10-30 s.
        sf = this.run_sf({'scl'}, 'seconds', [10 30], [15 20]);
        [~, ~, data] = pspm_load_data(this.datafile);
        y = data{1}.data;
        win = (10 * this.sr + 1):(30 * this.sr + 1);
        miss = (15 * this.sr + 1):(20 * this.sr + 1);
        this.verifyEqual(sf.stats, mean(y(setdiff(win, miss))), 'AbsTol', 1e-12);
    end
  end
end
