function [sts, data, infos] = get_physio_eye_data(candidate_paths, subject_id, session_id, task_id, run_id)
sts = -1;
data = {};
infos = struct();
infos.source = struct();
physioevents_imported = false;

%% Process eye data
[ests, eye_data_cell] = get_eyetrack_data( ...
    candidate_paths, ...
    task_id, ...
    run_id ...
);

if ests < 1 || isempty(eye_data_cell)
    sts = -1;
    return
end

num_eyes = length(eye_data_cell);

%% Build eye channels
eye_channels = build_pspm_eye_channels(eye_data_cell);

if isempty(eye_channels)
    warning('ID:no_valid_eye_channels', ...
        'No valid eye-tracking channels could be created.');
    sts = -1;
    return;
end

% checks if header.ranges exists
[rsts , eye_channels] = check_gaze_range_fields(eye_channels);
if rsts < 1
    paths = strjoin(cellstr(string(candidate_paths)), '\n');
    warning('ID:missing_gaze_range', ['Required GazeRange fields are missing for %s, ses-%s.\n' 'Please check the eye-tracking JSON file(s) in:\n%s'], subject_id, session_id, paths );
end
% Stop if gaze-range validation removed every eye channel
if isempty(eye_channels)
    warning('ID:no_valid_eye_channels', ['No valid eye-tracking channels remain after '  'gaze-range validation.']);
    sts = -1;
    data = {};
    return;
end


data = eye_channels;

% Verify StartTime in every generated eye channel
has_valid_start_time = cellfun( @(channel) isfield(channel, 'header') && ...
               isfield(channel.header, 'StartTime') && ...
               isnumeric(channel.header.StartTime) && ...
               isscalar(channel.header.StartTime) && ...
               isfinite(channel.header.StartTime), ...
                data );

if isempty(data) || ~all(has_valid_start_time)
    warning('ID:missing_eye_start_time',  ['One or more eye-tracking channels have no valid StartTime.\n' 'Eye-tracking data will not be imported.']);
    data = {};
    sts = -1;
    return;
end

% Verify that all generated eye channels use the same StartTime
start_times = cellfun(@(channel)  double(channel.header.StartTime), data);
start_time_tolerance = max(     1e-9,   10 * eps(max(abs(start_times)))    );

if any(abs(start_times - start_times(1)) > start_time_tolerance)
    warning('ID:inconsistent_eye_start_time',  ['Eye-tracking channels have different StartTime values.\n'   'Eye-tracking data will not be imported.']);
    data = {};
    sts = -1;
    return;
end

startTimeRef = start_times(1);

%% Physioevents search dirs
[events_tsv_filepaths, ~] = find_physioevents_pair( ...
    candidate_paths, task_id, run_id);

% One recording can have its own physioevents pair for each eye. Keep
% JSON/TSV pairing by filename stem, never by independently sorted lists.
event_pairs = resolve_physioevent_pairs(events_tsv_filepaths, eye_data_cell);
event_source_files = {};

for pair_index = 1:numel(event_pairs)
    pair = event_pairs(pair_index);
    events_tsv_filepath = pair.tsv;
    events_json_filepath = pair.json;

    if ~isfile(events_json_filepath) || ~isfile(events_tsv_filepath)
        warning('PsPM:MissingEyeEventPair', ...
            'Incomplete physioevents pair:\n%s\n%s', ...
            events_json_filepath, events_tsv_filepath);
        continue;
    end

    fprintf('PEVs:\t%s\n', events_tsv_filepath);
    data_events = get_physio_events_data(events_json_filepath, events_tsv_filepath, false, pair.sr, pair.ref);

    if isempty(data_events)
        continue;
    end

    for i = 1:numel(data_events)
        data_events{i}.header.StartTime = startTimeRef;
        % Preserve association with the eye described by the recording's
        % metadata; recording-eye1 does not necessarily mean the left eye.
        channel = data_events{i}.header.chantype;
        if ismember(channel, {'blink_c', 'saccade_c'})
            channel(end) = pair.side;
            data_events{i}.header.chantype = channel;
        end
    end
    existing_types = cellfun(@(channel) char(channel.header.chantype), ...
        data, 'UniformOutput', false);
    incoming_types = cellfun(@(channel) char(channel.header.chantype), ...
        data_events, 'UniformOutput', false);
    if any(ismember(string(incoming_types), string(existing_types)))
        error('PsPM:DuplicateEyeEventChannel', ...
            ['Physioevents files resolve to duplicate channel types. ' ...
             'Check the recorded-eye metadata for:\n%s'], ...
            events_tsv_filepath);
    end
    data = [data(:).', data_events(:).'];
    event_source_files{end + 1, 1} = { ...
        events_json_filepath, events_tsv_filepath}; %#ok<AGROW>
    physioevents_imported = true;
end

if ~physioevents_imported
    parts = {subject_id};
    
    if ~isempty(session_id)
        parts{end+1} = sprintf('ses-%s', session_id);
    end
    
    if ~isempty(task_id)
        parts{end+1} = sprintf('task-%s', task_id);
    end
    
    if exist('run_id','var') && ~isempty(run_id)
        parts{end+1} = sprintf('run-%s', run_id);
    end
    
    msg = strjoin(parts, ', ');
    
    warning('No physioevents found for %s.', msg);
end

%% Build infos.source.file
file_paths = {};

for i = 1:numel(eye_data_cell)
    if isfield(eye_data_cell{i}, 'source') && isfield(eye_data_cell{i}.source, 'file')
        
        sf = eye_data_cell{i}.source.file;
        if iscell(sf)
            % Keep JSON and TSV together as one source pair
            file_paths{end+1,1} = cellfun( @char, sf(:).', 'UniformOutput', false );
        else
            file_paths{end+1,1} = {char(sf)};
        end
    end
end


if physioevents_imported
    file_paths = [file_paths; event_source_files];
end

infos.source.file = file_paths;

% add eyesObserved
if num_eyes == 2
    infos.source.eyesObserved = 'lr'; 
elseif num_eyes == 1  
    infos.source.eyesObserved = data{1}.header.chantype(end); 
end

infos.source.best_eye = eye_with_smaller_nan_ratio(data, infos.source.eyesObserved);
infos.source.type = 'BIDS (json/tsv)' ;

sts = 1;
end


function data = get_physio_events_data(events_json_filepath, events_tsv_filepath, noColumnField, sr_recording, ref_recording)
%GET_PHYSIO_EVENTS_DATA Read BIDS physio/events data and build binary PsPM channels.
%
% Reads events metadata from JSON and sample/event rows from TSV/TSV.GZ.
% Creates binary channels for:
%   - blink
%   - saccade
% Fixation rows may be present in the source, but are not emitted as PsPM
% channels: fixation_l/fixation_r are not supported by the target installation.
% Raw files and the imported pair's source provenance remain unchanged.
%
% Output:
%   data{s,1}.data            binary vector
%   data{s,1}.header.chantype e.g. 'blink_c'
%   data{s,1}.header.units    event label
%   data{s,1}.header.sr       sampling rate (RECCFG, physioevents.json, or the associated eye recording)
%   data{s,1}.header.StartTime

    data = {};
    sr = [];               % determined below; no silent fallback
    if nargin < 4; sr_recording  = [];   end
    if nargin < 5; ref_recording = [];   end

    has_headings = false;
    col_types = {'double', 'double', 'char', 'char', 'char'}; % should 4 and 5 not be double?

    % Read JSON metadata
    event_json = extract_json_as_struct(events_json_filepath);

    if noColumnField 
        headings = fieldnames(event_json).';
    elseif isfield(event_json, 'Columns')
        headings = event_json.Columns;
    else
        headings = [];
    end

    % Read TSV / TSV.GZ
    marker_tsv_data_table = read_data_from_tsv( ...
        events_tsv_filepath, ...
        has_headings, ... % true
        headings.', ...
        col_types ...
    );

    if ~istable(marker_tsv_data_table)
        warning('Could not read physio events table from %s', events_tsv_filepath);
        data = {};
        return
    end

    required_vars = {'onset', 'duration'};
    if ~all(ismember(required_vars, marker_tsv_data_table.Properties.VariableNames))
        warning('Physio events table is missing required columns in %s', events_tsv_filepath);
        data = {};
        return
    end
    
    has_event_type = ismember('event_type', marker_tsv_data_table.Properties.VariableNames);
    has_trial_type = ismember('trial_type', marker_tsv_data_table.Properties.VariableNames);


    if ~has_event_type && has_trial_type
        marker_tsv_data_table.Properties.VariableNames{ strcmp(marker_tsv_data_table.Properties.VariableNames, 'trial_type') } = 'event_type';
    elseif ~has_event_type && ~has_trial_type
        warning('Physio events table must contain either "event_type" or "trial_type" in %s', events_tsv_filepath);
        data = {};
        return
    end

    event_type = string(marker_tsv_data_table.event_type);
    if ~ismember('message', marker_tsv_data_table.Properties.VariableNames)
        marker_tsv_data_table.message = repmat({''}, height(marker_tsv_data_table), 1);
    end

    % Checks if it is a proper physio eye event data
    event_type = lower(strtrim(string(marker_tsv_data_table.event_type)));
    supported_events = ["blink", "saccade"];
    has_supported_event = any(ismember(event_type, supported_events));
    if ~has_supported_event
        warning('ID:no_physio_events', ['No blink or saccade events were found in:\n%s'],events_tsv_filepath);
        data = {};
        return
    end

    % Sampling rate:
    % 1. sampling rate of the associated eye recording (BIDS: onsets lie on its time line),
    % 2. RECCFG message (EyeLink tracker setting), if the recording has none,
    % 3. SamplingFrequency in physioevents.json (not BIDS, kept for older files).
    
    if ~isempty(sr_recording); sr = sr_recording; end

    indices_reccfg = find(contains(string(marker_tsv_data_table.message), 'RECCFG'), 1);

    if isempty(sr) && ~isempty(indices_reccfg) 
        reccfg = split(string(marker_tsv_data_table.message(indices_reccfg)));
        if numel(reccfg) >= 3
            sr_candidate = str2double(reccfg{3});
            if ~isnan(sr_candidate) && sr_candidate > 0
                sr = sr_candidate;
            end
        end
    end
    if isempty(sr) && isfield(event_json, 'SamplingFrequency')
        sr_candidate = event_json.SamplingFrequency;
        if isnumeric(sr_candidate) && isscalar(sr_candidate) && sr_candidate > 0
            sr = sr_candidate;
        end
    end

    if isempty(sr)
        warning('ID:no_physio_events_sr', ...
            ['No sampling rate found for physio events in:\n%s\n' ...
             'Physio events are not imported.'], events_tsv_filepath);
        data = {};
        return
    end

    % Remove header/config rows if present
    idx_header = strcmp(event_type, 'n/a') &  ~strcmp(string(marker_tsv_data_table.message), 'CS');
    
    idx_data = ~idx_header;

    onsets = marker_tsv_data_table.onset(idx_data);        % unit given by OnsetSource
    duration = marker_tsv_data_table.duration(idx_data);   % in s (BIDS)

    % Convert onsets to seconds from the first sample of the recording
    [onsets, sts_o] = onsets_to_seconds(onsets, event_json, ref_recording, sr_recording, events_tsv_filepath);
    if sts_o < 1;  data = {}; return; end

    event_type = event_type(idx_data);

    if isempty(onsets)
        warning('No usable physio events found in %s', events_tsv_filepath);
        data = {};
        return
    end
    
    supported_signals = ["blink", "saccade"];
    supported_channels = ["blink_c", "saccade_c"];

    present_mask = ismember(supported_signals,  unique(event_type) );

    signal_names = supported_signals(present_mask);
    channel_names = supported_channels(present_mask);

    % Determine output length in samples
    end_times = onsets + duration;
    n_samples = max(1, ceil(max(end_times) * sr));

    for s = 1:numel(signal_names)
        signal_name = signal_names(s);
        channel_name = channel_names(s);
        
        idx_signal = event_type == signal_name;

        data_signal = zeros(n_samples, 1);

        if any(idx_signal)
            starts_sec = onsets(idx_signal);
            ends_sec   = onsets(idx_signal) + duration(idx_signal);

            starts_idx = max(1, pspm_time2index(starts_sec, sr, n_samples));
            ends_idx   = pspm_time2index(ends_sec, sr, n_samples, 1);

            for i = 1:numel(starts_idx)
                if ends_idx(i) >= starts_idx(i)
                    data_signal(starts_idx(i):ends_idx(i)) = 1;
                end
            end
        end

        data{s,1}.data = data_signal;
        data{s,1}.header = struct();
        data{s,1}.header.chantype = char(channel_name);
        data{s,1}.header.units = char(signal_name);
        data{s,1}.header.sr = sr;
        data{s,1}.header.StartTime = 0; % Correct time will be added later -> startTimeRef
    end
end


% adapted from in pspm_get_viewpoint and pspm_get_smi
function best_eye = eye_with_smaller_nan_ratio(data, eyes_observed)
    
    if isscalar(eyes_observed)
      best_eye = lower(eyes_observed);
    else

      eye_L_max_nan_ratio = 0;
      eye_R_max_nan_ratio = 0;

      n = numel(data);

      for i = 1:n

          chantype = data{i}.header.chantype;
          eye_side = lower(chantype(end));

          nan_count = sum(isnan(data{i}.data));

          if eye_side == 'l'
              eye_L_max_nan_ratio = max(eye_L_max_nan_ratio, nan_count);

          elseif eye_side == 'r'
              eye_R_max_nan_ratio = max(eye_R_max_nan_ratio, nan_count);
          end
      end

      if eye_L_max_nan_ratio > eye_R_max_nan_ratio
        best_eye = 'r'; 
      else
        best_eye = 'l'; % if equal set 'l'
      end
    end
end

function [sts, data] = check_gaze_range_fields(data)
%CHECK_GAZE_RANGE_FIELDS Remove gaze channels without header.range.
%
% Outputs:
%   sts         1 if all gaze channels are valid, otherwise -1.
%   data        Input channel list with invalid gaze channels removed.

sts = 1;
missing_idx = [];

for i = 1:numel(data)
    if ~isfield(data{i}, 'header') || ~isfield(data{i}.header, 'chantype')
        continue
    end

    channel_name = string(data{i}.header.chantype);

    is_gaze_channel  = startsWith(channel_name, "gaze_");
    is_range_missing = ~isfield(data{i}.header, 'range') || isempty(data{i}.header.range);

    if is_gaze_channel && is_range_missing
        missing_idx(end + 1) = i; %#ok<AGROW>
    end
end

if ~isempty(missing_idx)
    sts = -1;

    % Remove all invalid channels at once
    data(missing_idx) = [];
end
end

function pairs = resolve_physioevent_pairs(tsv_paths, eye_entries)
%RESOLVE_PHYSIOEVENT_PAIRS Associate event files with imported eye metadata.
% The existing finder returns all task/run matches. A recording-specific
% pair must correspond to exactly one imported entry.signal. The existing
% normalize_eye_entries function determines laterality from its metadata.
% A lone legacy pair without a recording entity remains supported.

pairs = struct('tsv', {}, 'json', {}, 'side', {}, 'sr', {}, 'ref', {});
paths = string(tsv_paths);
paths = paths(:);
paths = paths(~ismissing(paths) & strlength(paths) > 0);
paths = unique(paths, 'stable');
if isempty(paths)
    return;
end

recordings = strings(numel(paths), 1);
for i = 1:numel(paths)
    [~, filename, ~] = fileparts(char(paths(i)));
    token = regexp(filename, '(?:^|_)recording-([^_]+)(?:_|$)', ...
        'tokens', 'once');
    if ~isempty(token)
        recordings(i) = string(token{1});
    end
end

if any(strlength(recordings) == 0) && numel(paths) > 1
    error('PsPM:AmbiguousEyeEvents', ...
        ['Multiple physioevents files include a file without a recording ' ...
         'entity. Cannot assign these files to eyes unambiguously.']);
end
if numel(unique(recordings)) ~= numel(recordings)
    error('PsPM:AmbiguousEyeEvents', ...
        'Multiple physioevents pairs match the same recording:\n%s', ...
        char(strjoin(paths, newline)));
end

signals = strings(numel(eye_entries), 1);
for i = 1:numel(eye_entries)
    if isfield(eye_entries{i}, 'signal')
        signal = string(eye_entries{i}.signal);
        if isscalar(signal) && ~ismissing(signal)
            signals(i) = signal;
        end
    end
end

for i = 1:numel(paths)
    recording = recordings(i);
    if strlength(recording) > 0
        matching = find(signals == recording);
        if isempty(matching)
            warning('PsPM:UnmatchedEyeEvents', ...
                ['No imported eye recording matches recording-%s; ' ...
                 'skipping physioevents file:\n%s'], ...
                char(recording), char(paths(i)));
            continue;
        end
        if numel(matching) > 1
            error('PsPM:AmbiguousEyeEvents', ...
                'Multiple imported eye entries match recording-%s.', ...
                char(recording));
        end
        entries = eye_entries(matching);
    else
        % Legacy shared events may describe both eyes. Keep the common
        % suffix when both are present, as in the original importer.
        entries = eye_entries;
    end

    eyes = normalize_eye_entries(entries);
    has_right = ~isempty(eyes.r);
    has_left = ~isempty(eyes.l);
    if has_right && has_left
        side = 'c';
    elseif has_right
        side = 'r';
    elseif has_left
        side = 'l';
    else
        error('PsPM:MissingEyeEventSide', ...
            'Cannot resolve the recorded eye for physioevents file:\n%s', ...
            char(paths(i)));
    end

    % Sampling rate of the associated eye recording(s). BIDS: physioevents
    % onsets refer to the time line of the corresponding *_physio file.
    rates = [];
    for k = 1:numel(entries)
        if isfield(entries{k}, 'meta') && isfield(entries{k}.meta, 'SamplingFrequency')
            rates(end + 1) = double(entries{k}.meta.SamplingFrequency); %#ok<AGROW>
        end
    end
    rates = unique(rates(isfinite(rates) & rates > 0));
    if isscalar(rates)
        pair.sr = rates;
    else
        pair.sr = [];
    end
    pair.ref = entries{1};

    pair.tsv = char(paths(i));
    pair.json = regexprep(pair.tsv, '\.tsv(\.gz)?$', '.json');
    pair.side = side;
    pairs(end + 1) = pair; %#ok<AGROW>
end
end

function [onsets, sts] = onsets_to_seconds(onsets, event_json, ref_recording, sr_recording, events_tsv_filepath)
%ONSETS_TO_SECONDS Convert physioevents onsets to seconds from the first
% sample of the associated recording, following BIDS OnsetSource:
%   "n/a"        -> onsets are 0-based row indices of the *_physio file
%   column name  -> onsets are values of that column of the *_physio file
% Without OnsetSource (not BIDS conform) onsets stay in seconds.

sts = -1;
if ~isfield(event_json, 'OnsetSource') || isempty(event_json.OnsetSource)
    sts = 1;
    return
end
src = char(event_json.OnsetSource);

% Row indices
if strcmpi(src, 'n/a')
    if isempty(sr_recording)
        warning('ID:no_physio_events_sr', ...
            ['OnsetSource is "n/a" (row indices) in:\n%s\n' ...
            'but the sampling rate of the recording is unknown. ' ...
            'Physio events are not imported.'], events_tsv_filepath);
        sts = -1;
        return
    end
    onsets = onsets / sr_recording;
     sts = 1;
    return
end

% Column of the recording
if isempty(ref_recording) || ~isfield(ref_recording, 'table') || ...
        ~istable(ref_recording.table) || ...
        ~ismember(src, ref_recording.table.Properties.VariableNames)
    warning('ID:unknown_onset_source', ...
        ['OnsetSource "%s" in:\n%s\nis not a column of the recording; ' ...
        'onsets are read as seconds.'], src, events_tsv_filepath);
    sts = 1;
    return
end
t = ref_recording.table.(src);
t0 = t(find(isfinite(t), 1));

factor = 1;
if isfield(ref_recording.meta, src) && isstruct(ref_recording.meta.(src)) && ...
        isfield(ref_recording.meta.(src), 'Units')
    switch lower(char(ref_recording.meta.(src).Units))
        case {'s', 'sec', 'second', 'seconds'}
            factor = 1;
        case {'ms', 'millisecond', 'milliseconds'}
            factor = 1e-3;
        case {'us', [char(181) 's'], 'microsecond', 'microseconds'}
            factor = 1e-6;
        otherwise
            warning('ID:unknown_onset_units', ...
                'Unknown Units "%s" of column "%s"; onsets are read as seconds.', ...
                char(ref_recording.meta.(src).Units), src);
    end
end
onsets = (onsets - t0) * factor;
sts = 1;
end