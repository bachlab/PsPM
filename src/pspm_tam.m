function [sts, tam] = pspm_tam(model, options)
% ● Description
%   TAM stands for Trial Average Model and allows to fit models on trial-averaged data.
%   pspm_tam starts by extracting and averaging signal segments of length `model.window`
%   from each data file individually, then averages these mean segments and finally fits
%   an LTI model.
% ● Arguments
%   ┌───────model
%   ├──.modelfile:  a file name for the model output
%   ├───.datafile:  a file name (single session) OR
%   │               a cell array of file names
%   ├─────.timing:  a multiple condition file name (single session) OR
%   │               a cell array of multiple condition file names OR
%   │               a struct (single session) with fields .names, .onsets,
%   │               and (optional) duration OR
%   │               a cell array of struct OR
%   │               a struct with fields 'markerinfos', 'markervalues',
%   │               'names' OR
%   │               a cell array of struct
%   ├──.timeunits:  a char array equal to 'seconds', 'samples' or 'markers'
%   ├─────.window:  a scalar in model.timeunits as unit that specifies
%   │               over which time window (starting with the events specified
%   │               in model.timing) the model should be evaluated.
%   │               For model.timeunits == 'markers', the unit of the window
%   │               should be specified in 'seconds'.
%   ├──.modelspec:  [optional] 'dilation' (default); specify the model to be used.
%   │               See pspm_init, defaults.tam() which modelspecs are possible
%   │               with glm.
%   ├───.modality:  [optional] specify the data modality to be processed. By
%   │               default, this is determined automatically from "modelspec"
%   ├─────────.bf:  [optional] basis function/basis set with required subfields (see below)
%   ├─────────.if:  [optional, struct] input function (function which will be fitted)
%   ├────.channel:  [optional] pupil channel selection.
%   │               Specify a channel number or channel type for all sessions,
%   │               or a cell array with one entry per session.
%   │               A single-entry cell array applies to all sessions.
%   │               Examples: 2, 'pupil', {2}, {2, 4}, {'pupil', 4}.
%   │               DEFAULT: 'pupil', using PsPM's pupil channel selection.
%   ├───────.norm:  [optional] allows to specify whether data should be zscored or not 
%   │               per-session! (!!!!!!))!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!)
%   │               DEFAULT: 1
%   ├─────.filter:  [optional] filter settings; modality specific default
%   ├───.baseline:  [optional] allows to specify a baseline in 'seconds' which is
%   │               applied to the data before fitting the model. It has to
%   │               be positive and smaller than model.window. If no baseline
%   │               specified, data will be baselined wrt. the first data-point.
%   │               DEFAULT: 0
%   ├.std_exp_cond: [optional] allows to specify the standard experimental condition
%   │               as a string or an index in timing.names.
%   │               if specified this experimental condition will be
%   │               subtracted from all the other conditions.
%   │               DEFAULT: 'none'
%   └───.norm_max:  [optional] set the first peak at 1 before model fitting.
%                   DEFAULT: 0 (not normalize)
%   ┌────model.bf
%   ├────.fhandle:  function handle or string
%   └───────.args:  arguments; the first two arguments (time resolution and duration)
%                   will be added by pspm_pupil_model.
%                   DEFAULT: specified by the modality
%   ┌────model.if
%   ├────.fhandle:  function handle or string
%   ├────────.arg:  initial arguments, numeric array
%   ├─────────.lb:  lower bounds, numeric array of the same size as .arg
%   └─────────.ub:  upper bounds, numeric array of the same size as .arg
%   ┌─────options
%   ├.marker_chan:  [optional] marker channel selection; used only when
%   │               model.timeunits is 'markers'.
%   │               Specify a channel number or 'marker' for all sessions,
%   │               or a cell array with one entry per session.
%   │               A single-entry cell array applies to all sessions.
%   │               Examples: 3, {3}, {3, 5}, {'marker', 5}.
%   │               DEFAULT: 'marker' (first marker channel in each file).
%   └──.overwrite:  (optional) overwrite existing model output;
%                   [logical] (0 or 1)
%                   Define whether to overwrite existing output files or not.
%                   Default value: determined by pspm_overwrite.
% ● Outputs
%   * sts: sts = 1 indicates successful saving, including partial or failed fits.
%          Check tam.fit.converged and tam.fit.status for optimization success.
%   * tam: a structure 'tam' which is also written to file
% ● References
%   [1] Model development:
%       Korn CW & Bach DR (2016). A solid frame for the window on cognition:
%       Modelling event-related pupil responses. Journal of Vision, 16:28,
%       1-6. https://doi.org/10.1167/16.3.28
%   [2] Model application:
%       Abivardi A, Korn CW, Rojkov I, Gerster S, Hurlemann R, Bach DR
%       (2023). Acceleration of inferred neural responses to oddball
%       targets in an individual with bilateral amygdala lesion compared to
%       healthy controls. Scientific Reports, 13, 41357.
%       https://doi.org/10.1038/s41598-023-41357-1
% ● History
%   Introduced In PsPM 4.2
%   Written in 2020 by Ivan Rojkov (University of Zurich)
%   Maintained in 2022 by Teddy
%   Maintained in 2026 by Bernhard A. von Raußendorf
% ● Developer
%   The fitting process is a residual least square minimisation where the
%   predicted value is calculated as following:
%     Y_predicted = input_function (*) basis_function
%   with (*) represents a convolution. Only parameters of the input
%   function are optimised.
%   ---
%   TIMING - multiple condition file(s) or struct variable(s):
%    The structure is equivalent to SPM2/5/8/12 (www.fil.ion.ucl.ac.uk/spm),
%    such that SPM files can be used.
%    The file contains the following variables:
%    - names: a cell array of string for the names of the experimental
%      conditions
%    - onsets: a cell array of number vectors for the onsets of events for
%      each experimental condition, expressed in seconds, marker numbers, or
%      samples, as specified in timeunits
%    - durations (optional, default 0): a cell array of vectors for the
%      duration of each event. You need to use 'seconds' or 'samples' as time
%      units
%    e.g. produce a simple multiple condition file by typing
%      names = {'condition a', 'condition b'};
%      onsets = {[1 2 3], [4 5 6]};
%      save('testfilcircle_degreee', 'names', 'onsets');


%% Initialise
global settings
if isempty(settings)
  pspm_init;
end
tam = struct();
sts = -1;

% %% tmp filter check for testing
% 
% if isfield(model, 'filter')
%     disp('Filter passed from batch:')
%     disp(model.filter)
% else
%     disp('Using default TAM filter:')
%     global settings
%     disp(settings.tam(strcmpi({settings.tam.modelspec}, model.modelspec)).filter)
% end

%% 2 Check input
% 2.1 check missing input --
if nargin < 1; errmsg = 'Nothing to do.'; warning('ID:invalid_input', errmsg); return
elseif nargin < 2; options = struct(); end

% 2.2 check model and options
[model, options] = pspm_check_model(model, options, 'tam');
if model.invalid || options.invalid
    return
end

%% Load timing definitions
[timing_sts, multi] = pspm_get_timing('onsets', model.timing, model.timeunits);

if timing_sts < 1 || isempty(multi)
    warning('ID:invalid_input', 'TAM requires valid timing definitions.');  return;
end

timing = num2cell(multi);

%% Standard experimental condition
std_exp_cond = [];

if ~(ischar(model.std_exp_cond) && strcmpi(model.std_exp_cond, 'none'))
    if ischar(model.std_exp_cond)
        std_exp_cond.ind = find(strcmpi( model.std_exp_cond, timing{1}.names), 1);
    else
        std_exp_cond.ind = model.std_exp_cond;
    end
    std_exp_cond.name = timing{1}.names{std_exp_cond.ind};
end

%% Loading files

fprintf('Computing Trial Average Model: %s \n', model.modelfile);

n_exp_cond = numel(timing{1}.names);      % number of experimental conditions
n_file = numel(model.datafile);           % number of files

% Loading data and sr
fprintf('Getting data .');
selected_channels = cell(1, n_file);

for iFile = 1:n_file
    % Select the pupil channel for this session.
    if iscell(model.channel)
        if numel(model.channel) == 1
            channel = model.channel{1};
        else
            channel = model.channel{iFile};
        end
    else
        channel = model.channel;
    end

    selected_channels{iFile} = channel;

    [lsts, data, ~, ~, channeltype_sts] = pspm_load_channel( model.datafile{iFile}, channel, model.modality);
    if lsts < 1, warning('ID:load_data_fail', 'Problem encountered while loading data.'); return; end
    if channeltype_sts < 1;     return;     end
    % Filling up the data and the sampling rates
    y{iFile} = data.data(:);
    sr(iFile) = data.header.sr;

    % Check for an invalid sampling rate.
    if ~isreal(sr(iFile)) || ~isfinite(sr(iFile)) || sr(iFile) <= 0; warning('ID:invalid_input', 'Sampling rate must be positive, finite, and real.'); return; end

    % Check for invalid signal values; NaN is allowed for missing data.
    if ~isreal(y{iFile}) || any(isinf(y{iFile})); warning('ID:invalid_input', 'TAM requires real signal values without Inf.');  return; end

    fprintf('.');

    % Mark excluded epochs as missing before further processing.
    if ~isempty(model.missing{iFile})
        [missing_sts, missing_epochs] = pspm_get_timing('missing', model.missing{iFile}, 'seconds');
        if missing_sts < 1; return; end

        missing_mask = pspm_epochs2logical(missing_epochs, numel(y{iFile}), sr(iFile));
        y{iFile}(missing_mask ~= 0) = NaN;
    end

    % Check that observed signal values remain after exclusions.
    observed_values = y{iFile}(~isnan(y{iFile}));
    if isempty(observed_values);  warning('ID:invalid_input', 'TAM requires at least one observed signal value per session.'); return;  end
    if model.norm && std(observed_values) == 0; warning('ID:invalid_input', 'Z-scoring requires nonzero signal variance.');    return;  end


end

% Old sampling rate
oldsr = sr;

% Check that the baseline lies inside each session's window in seconds.
if strcmp(model.timeunits, 'samples')
    window_seconds = model.window ./ oldsr;
else
    window_seconds = model.window;
end
if any(model.baseline >= window_seconds) % Reject a baseline outside the window in any session.
    warning('ID:invalid_input', 'Baseline must be smaller than the window duration in seconds.');
    return;
end

% Check for inconsistent window durations across sessions.
if any(abs(window_seconds - window_seconds(1)) > 1e-10)
    warning('ID:invalid_input', 'Sessions must have the same window duration in seconds.');
    return;
end

% Convert one-based sample onsets to seconds for each session.
if strcmp(model.timeunits, 'samples')
    for k = 1:n_file
        timing{k}.onsets = cellfun( @(onsets) (onsets - 1) / oldsr(k), timing{k}.onsets, 'UniformOutput', false);
    end
end


% Checking if the sampling rate is the same for all samples.
if n_file > 1 && any(diff(sr) ~= 0)    % not any(diff(sr) > 0) 
  if (ischar(model.filter.down) && strcmpi(model.filter.down, 'none'))  || ...    % if filter.down is none         
     (isnumeric(model.filter.down) && model.filter.down > min(sr))                % if filter.down is less than the minimal sr
    
      model.filter.down = min(sr);
    fprintf('\nSampling rate differs between sessions. Data will be downsampled.\n') % when and where?
  end
else
  fprintf('\n');
end

%%  Zscoring the data ->  will be done by pspm_extract_segments persession!!! check again?
% if model.norm
%   fprintf('Zscoring ...\n')
%   n_file = numel(model.datafile);
%   for iFile = 1:n_file
%     % NANZSCORE found in src/ext/VBA/stats&plots
%     [y{iFile},~,~] = nanzscore(y{iFile}); %nannorm??? -> nanzscore??
%   end
% end

%%  Extracting segments
fprintf('Extracting segments ...\n')

% temporary structure which is deleted after extracting segments
extrsgopt.timeunits = model.timeunits;
extrsgopt.length = model.window;       % segments of 'model.window' time unit long

% Use seconds for sample onsets that have already been converted.
if strcmp(model.timeunits, 'samples')
    extrsgopt.timeunits = 'seconds'; 
end

extrsgopt.plot = 0;                    % do not plot mean value and std
extrsgopt.norm = model.norm;

for k=1:n_file
  % Pass the converted window duration for this session.
  if strcmp(model.timeunits, 'samples')
     extrsgopt.length = window_seconds(k);
  end
  
  if strcmpi(model.timeunits, 'markers')
      if ~isfield(options, 'marker_chan')
          options.marker_chan = 'marker';
      end
      if iscell(options.marker_chan)
          if numel(options.marker_chan) ~= 1 && numel(options.marker_chan) ~= n_file
              warning('ID:invalid_input', 'Specify one marker channel or one per session.'); return;
          end
          if numel(options.marker_chan) == 1
              marker_chan = options.marker_chan{1};
          else
              marker_chan = options.marker_chan{k};
          end
      else
          marker_chan = options.marker_chan;
      end

      % Check that the selected channel contains marker events.
      [marker_sts, markers, ~, ~, marker_type_sts] = pspm_load_channel(model.datafile{k}, marker_chan, 'marker');
      if marker_sts < 1 || marker_type_sts < 1; return; end
    
      % Convert marker indices to timestamps in seconds.
      file_timing = timing{k};
        
      for iCond = 1:numel(file_timing.onsets)
        indices = file_timing.onsets{iCond};
        
        if any(indices < 1 | indices > numel(markers.data))
           warning('ID:invalid_input', 'Marker index is outside the available marker events.');  return;
        end
        
        file_timing.onsets{iCond} = markers.data(indices);
      end
        
      % Extract from the already loaded and masked pupil signal.
      fileopt = extrsgopt;
      fileopt.timeunits = 'seconds';

      [lsts, s] = pspm_extract_segments('data', y{k}, sr(k), file_timing, fileopt);
  else
      [lsts, s] = pspm_extract_segments('data', y{k}, sr(k), timing{k}, extrsgopt); % does it get znormed proparly?
  end

  % Check that every onset lies inside the recording of this session.
  if strcmpi(model.timeunits, 'markers')
      check_timing = file_timing;       % marker onsets already converted to seconds
  else
      check_timing = timing{k};         % seconds (sample onsets were converted above)
  end
  session_duration = numel(y{k}) / sr(k);
  if any(cellfun(@(x) any(x < 0 | x >= session_duration), check_timing.onsets))
      warning('ID:invalid_input', 'Event onsets must lie inside the recording (session %d).', k);   return;
  end

  if lsts<1, warning('ID:error_extract_segments','An error occured in pspm_extract_segments.'); return; end


  condition_names = timing{1}.names; % all conditions need to be in the first timing file 
  % maybe we should find all uniqe conditions in all timing files  !!!!
  for i=1:n_exp_cond

    cond_ind = find(strcmpi(condition_names{i}, timing{k}.names), 1); % condition index
    if isempty(cond_ind); segm{k,i} = []; continue; end  % Skip conditions not found in this session.
    if isempty(s.segments{cond_ind}.data);  segm{k,i} = []; continue; end % Skip conditions without extracted trials.

    tmp_data.mean = s.segments{cond_ind}.mean;  % why not eg 50x1 
    tmp_data.std = s.segments{cond_ind}.std;    % why not eg 50x1
    tmp_data.sem = s.segments{cond_ind}.sem;    % why not eg 50x1
    tmp_data.t = s.segments{cond_ind}.t;        % 
    % a cell array of struct and of size (n_file x n_exp_cond) where each
    % line correspond to a given file and each column to an
    % experimental condition
    segm{k,i} = tmp_data;
    clear tmp_data
  end

end
clear extrsg tmp_data s lsts

% Check that every condition has trials in at least one session.
sessions_per_condition = sum(~cellfun(@isempty, segm), 1);
if any(sessions_per_condition == 0); warning('ID:invalid_input', 'Each condition requires trials in at least one session.'); return; end

%% Downsample the data
% if a filter was specified or if the data differ in sr

fprintf('Filtering ...\n') % maybe only if there is a filtering?


fields = {'mean', 'std', 'sem'};
for i = 1:n_exp_cond
    for k = 1:n_file

        if isempty(segm{k,i}); continue; end % e.g. missing condition!

        model.filter.sr = sr(k); % adds the corresponding sr to the filer
        
        for f = 1:numel(fields)
            field = fields{f};
            [lsts, segm{k,i}.(field), new_sr(k)] = pspm_prepdata(segm{k,i}.(field), model.filter);
            if lsts < 1; warning('ID:error_prepdata', 'An error occured in pspm_prepdata.');  return; end
        end
        
        % Rebuild the time axis from the effective sample rate.
        segm{k,i}.t = (1:numel(segm{k,i}.mean))' / new_sr(k);
    end
end

% Check for missing or invalid effective sampling rates.
if ~exist('new_sr', 'var') || numel(new_sr) ~= n_file ||  ~isreal(new_sr) || any(~isfinite(new_sr)) || any(new_sr <= 0)
    warning('ID:invalid_input', 'Each session must provide trials and a valid effective sampling rate.');
    return;
end


% Check for inconsistent effective sample rates across sessions.
if any(abs(new_sr - new_sr(1)) > 1e-10)
    warning('ID:invalid_input', 'Sessions must have a common effective sample rate.');
    return;
end
sr = new_sr; 

% % changing the sampling rate
% if isnumeric(model.filter.down)
%     sr = model.filter.down * ones(size(new_sr)); % needs to be tested why not the values of prepdata?
% end

clear new_sr

%% Determining mean values
fprintf('Preparing for fitting ...\n')

baseline_index = floor(sr(1)*model.baseline)+1;


if ~isempty(std_exp_cond) % oddball in paper
  
  valid_sessions = ~cellfun( @isempty, segm(:,std_exp_cond.ind));
  tmp_data = [segm{valid_sessions,std_exp_cond.ind}];
 
  % tmp_data = [segm{:,std_exp_cond.ind}];

  std_exp_cond.data = mean([tmp_data.mean],2, 'omitnan');
  std_exp_cond.std =  mean([tmp_data.std],2, 'omitnan');
  std_exp_cond.sem =  mean([tmp_data.sem],2, 'omitnan');
end

for i=1:n_exp_cond
  
  valid_sessions = ~cellfun(@isempty, segm(:,i));

  % tmp_data = [segm{:,i}];
  tmp_data = [segm{valid_sessions,i}];

  tmp_data_new.data = mean([tmp_data.mean],2, 'omitnan');
  tmp_data_new.std = mean([tmp_data.std],2, 'omitnan');
  tmp_data_new.sem = mean([tmp_data.sem],2, 'omitnan');
  tmp_data_new.t = mean([tmp_data.t],2, 'omitnan');

  % Subtracting the standard experimental condition % oddball in paper
  if ~isempty(std_exp_cond) && i~=std_exp_cond.ind 
    tmp_data_new.data = tmp_data_new.data - std_exp_cond.data;
    tmp_data_new.std = tmp_data_new.std + std_exp_cond.std;      % the error adds up
    tmp_data_new.sem = tmp_data_new.sem + std_exp_cond.sem;      % the error adds up
  end

  % Baselining data
  if baseline_index > numel(tmp_data_new.data) || ~isfinite(tmp_data_new.data(baseline_index))
      warning('ID:invalid_input', 'Baseline sample must be observed and inside the extracted window.'); return;
  end
  tmp_data_new.data = tmp_data_new.data - tmp_data_new.data(baseline_index);

  % % Dividing by the max value
  % if model.norm_max 
  %   [tmp_max,tmp_max_ind] = max(tmp_data_new.data); % this does not give us FIRST PEAK but the highest value !!!
  %   % maybe add     if tmp_max == 0 
  %   tmp_data_new.data = tmp_data_new.data/tmp_max;
  %   tmp_data_new.std = tmp_data_new.std + tmp_data_new.std(tmp_max_ind); % the error adds up . why not /abs(tmp_max)
  %   tmp_data_new.sem = tmp_data_new.sem + tmp_data_new.sem(tmp_max_ind); % the error adds up . why not /abs(tmp_max)
  % end
  % Normalize the curve and dispersion by the positive maximum.
  if model.norm_max
      tmp_max = max(tmp_data_new.data, [], 'omitnan');

      if ~isfinite(tmp_max) || tmp_max <= 0; warning('ID:invalid_input', 'Peak normalization requires a finite positive maximum.'); return; end

      tmp_data_new.data = tmp_data_new.data / tmp_max;
      tmp_data_new.std = tmp_data_new.std / abs(tmp_max);   %   tmp_data_new.std = tmp_data_new.std + tmp_data_new.std(tmp_max_ind); % the error adds up . why not /abs(tmp_max)
      tmp_data_new.sem = tmp_data_new.sem / abs(tmp_max);   %   tmp_data_new.sem = tmp_data_new.sem + tmp_data_new.sem(tmp_max_ind); % the error adds up . why not /abs(tmp_max)

  end

  mean_data{1,i} = tmp_data_new;

  clear tmp_data tmp_data_new tmp_max tmp_max_ind
end

%% Fitting the model
fprintf('Fitting ...\n')

for i=1:n_exp_cond
  raw_y = mean_data{1,i}.data;

  % Use the effective sample rate to define the fitting time grid.
  td = 1 / sr(1); % seconds per sample
  n = numel(raw_y) * td; % length of the window in seconds


  % Extending the size of the data vector in order to do the fitting,
  % because if size(raw_y)=[n 1], the convolution would produce a vector of
  % size [2*n-1 1] so we have to extend the size of the data vector.
  conv_y = [ raw_y ; zeros(size(raw_y,1)-1,size(raw_y,2))];

  % Predicted signal (LTI model)
  % Return the predicted signal as a column vector.
  predicted_y = @(x) reshape( conv( model.if.fhandle([td, n, x]), model.bf.fhandle([td, n, model.bf.args])), [], 1);
  
  % Residual Sum Square (RSS) calculation (basically error btw conv_y and predicted_y)
  % Compare only positions with observed data. To not generate NaN answer
  observed = ~isnan(conv_y);
  select_observed = @(values) values(observed);

  % RSS = @(x) norm(conv_y - predicted_y(x), 2)^2;
  RSS = @(x) norm( select_observed(conv_y) - select_observed(predicted_y(x)), 2)^2;


  % Suppress optimizer progress output without changing warning settings.
  optimizer_options = optimset('Display', 'off'); % could be added to the options ?

  try
      [fitted{1,i}.optargs, fitted{1,i}.fval, fsts, fmincon_output] = ...
          fmincon(RSS, model.if.args, [], [], [], [], model.if.lb, model.if.ub, [], optimizer_options);
  catch fit_error
      % A runtime error (e.g. in the input function) is treated as a failed fit.
      warning('ID:tam_fit_error', 'Fit for condition "%s" raised an error: %s', condition_names{i}, fit_error.message); % lb ub for opt. why not Nelder–Mead / fminsearch.!!?? like in the paper?
      fitted{1,i}.optargs = NaN(size(model.if.args));
      fitted{1,i}.fval = NaN;
      fsts = NaN;                                          % no exitflag
      fmincon_output = struct('message', fit_error.message);
  end

  % Record the optimization outcome for this condition.
  fitted{1,i}.exitflag = fsts;
  fitted{1,i}.output = fmincon_output;
  fitted{1,i}.converged = fsts > 0 && isfinite(fitted{1,i}.fval);

  if fsts == 0 % check all the flags again 
    warning('ID:fmincon',['During the fitting process, ''fmincon'' exceeded', ...
      ' the number of iterations or the number of function evaluations.', ...
      ' Try to change the initial arguments and bounds to improve the fitting.'])
  elseif fsts == -1
    warning('ID:fmincon',['During the fitting process, ''fmincon''', ...
      ' was terminated by an output function or a plot.']);
    fprintf('Here is the output of fmincon:\n');
    disp(fmincon_output);
  elseif fsts == -2
    warning('ID:fmincon',['During the fitting process, ''fmincon''', ...
      ' hasn''t found any feasible point.']);
    fprintf('Here is the output of fmincon:\n');
    disp(fmincon_output);
  end

  % Mark failed fits and continue with the next condition.
  if ~fitted{1,i}.converged
    fitted{1,i}.data = NaN(size(raw_y));
    fitted{1,i}.optargs = NaN(size(model.if.args));
    fitted{1,i}.fval = NaN;
    
    % Select the reason why this fit was rejected.
    if fsts > 0
        failure_message = 'Objective value was not finite.';
    else
        failure_message = fitted{1,i}.output.message;
    end

    warning('ID:fmincon', ['Fit for condition "%s" failed (exitflag %d).\n' '%s\nContinuing with the next condition.'], ...
        condition_names{i}, fitted{1,i}.exitflag, failure_message);

    continue;
  end

  
  % Calculating the predicted signal that will be included in the output structure
  fitted{1,i}.data = predicted_y(fitted{1,i}.optargs);
  % Cutting away tail
  tmp_y = mean_data{1,i}.data;
  fitted{1,i}.data(size(tmp_y,1)+1:end) = [];

end

%% Saving model
fprintf('Saving model ...\n');

% Collecting input model information
tam.modelfile     = model.modelfile;
tam.input         = model;
tam.input.options = options;
tam.input.sr      = num2cell(oldsr(:).');
tam.bf            = model.bf;
tam.if            = model.if;

% Check if filtered
no_lp = ischar(model.filter.lpfreq) && strcmpi(model.filter.lpfreq, 'none');
no_hp = ischar(model.filter.hpfreq) && strcmpi(model.filter.hpfreq, 'none');
no_down = ischar(model.filter.down) && strcmpi(model.filter.down, 'none');
filtered = ~(no_lp && no_hp && no_down);

% Collecting fitting data
tmp_mean = [mean_data{1,:}];
tam.data.Y        = {tmp_mean.data}; % measured data
tam.data.X        = {tmp_mean.t};
tam.data.std      = {tmp_mean.std};
tam.data.sem      = {tmp_mean.sem};
tam.data.sr       = num2cell(sr(:).');
tam.data.filtered = filtered;
tam.data.normd  = model.norm;
tam.data.norm     = model.norm;

if ~isempty(std_exp_cond) % oddball form paper
  tam.data.std_exp_cond.name  = std_exp_cond.name;
  tam.data.std_exp_cond.ind   = std_exp_cond.ind;
else
  tam.data.std_exp_cond       = 'none';
end

% Collecting fits
tmp_fitted = [fitted{1,:}];
tam.fit.Y         = {tmp_fitted.data};
tam.fit.X         = {tmp_mean.t};
tam.fit.rss       = {tmp_fitted.fval};  
tam.fit.args      = {tmp_fitted.optargs};
tam.fit.sr        = num2cell(sr(:).');

% Store optimization diagnostics for each condition. % really needed?
% e.g. tam.names
% {'standard', 'oddball', 'target'}
tam.fit.converged = [tmp_fitted.converged];
tam.fit.exitflag = [tmp_fitted.exitflag];
tam.fit.output = {tmp_fitted.output};

% Summarize fit success across conditions.
if all(tam.fit.converged)
    tam.fit.status = 'complete';
elseif any(tam.fit.converged)
    tam.fit.status = 'partial';
else
    tam.fit.status = 'failed';
end


tam.infos.duration     =  window_seconds(1);
tam.infos.durationinfo = 'duration in seconds';

tam.timing        = model.timing;

tam.modeltype     = 'tam';
tam.modality      = model.modality;

tam.names         = timing{1}.names(:).';



% Saving structure
savedata = struct('tam', tam);
[sts, ~ , ~ ] = pspm_load1(model.modelfile, 'save', savedata, options);
if sts == -1
  warning('ID:invalid_input', 'call of pspm_load1 failed');
  return;
end
%% User output
sts = 1;

fprintf('\nTAM finished: %d/%d fits successful. Status: %s.\n', sum(tam.fit.converged), numel(tam.fit.converged), tam.fit.status);

for c = 1:numel(tam.names)
    if tam.fit.converged(c)
        fprintf('  %s: OK (exitflag %d, RSS %.6g)\n', tam.names{c}, tam.fit.exitflag(c), tam.fit.rss{c});
    else
        fprintf('  %s: FAILED (exitflag %d)\n', tam.names{c}, tam.fit.exitflag(c));
        if tam.fit.exitflag(c) > 0
            fprintf('    Objective value was not finite.\n');
        else
            fprintf('    %s\n', strtrim(tam.fit.output{c}.message));
        end
    end
end
% 
failed_names = tam.names(~tam.fit.converged);
if ~isempty(failed_names)
    warning('ID:tam_fits_failed', '%d of %d TAM fits failed (%s). Check tam.fit.status and tam.fit.output.', ...
        numel(failed_names), numel(tam.names), strjoin(failed_names(:)', ', '));
end

fprintf('Results saved to: %s\n', tam.modelfile);
return;
