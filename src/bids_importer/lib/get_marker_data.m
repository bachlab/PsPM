function marker_data = get_marker_data( ...
    events_json_filepath, events_tsv_filepath, noColumnField, ...
    require_stimulus_presentation)

% Preserve strict validation for existing three-argument callers.
if nargin < 4
    require_stimulus_presentation = true;
end

has_headings = true;
marker_data.header = struct();

col_types = {'double', 'double', 'char', 'char', 'char'};
    
% Get the marker json
marker_json = extract_json_as_struct(events_json_filepath);

if require_stimulus_presentation
    sts = check_stimulus_presentation_fields(marker_json);
    if sts < 1
        marker_data = [];
        return;
    end
end

if isfield(marker_json, 'Columns') && ~isempty(marker_json.Columns)
    headings = marker_json.Columns;
elseif noColumnField
    headings = fieldnames(marker_json).';
else
    headings = [];
end

% Get marker tsv data
marker_tsv_data_table = read_data_from_tsv( ...
    events_tsv_filepath, ...
    has_headings, ...
    headings, ...
    col_types ...
);

% Test tsv table

if ~istable(marker_tsv_data_table)
    warning('ID:invalid_events', 'Could not read events table from %s.', events_tsv_filepath);
    marker_data = [];
    return;
end

vars = marker_tsv_data_table.Properties.VariableNames;
if ~ismember('event_type', vars) && ismember('trial_type', vars)
    marker_tsv_data_table.event_type = marker_tsv_data_table.trial_type;
end

required_columns = {'onset', 'event_type'};

if ~all(ismember(required_columns,  marker_tsv_data_table.Properties.VariableNames))
    warning(['ID:invalid_events', 'Required columns: onset and event_type or trial_type.'], events_tsv_filepath);
    marker_data = [];
    return;
end

if isempty(marker_tsv_data_table) || height(marker_tsv_data_table) == 0
    warning('ID:empty_events', 'Events table contains no event rows: %s', events_tsv_filepath);
    marker_data = [];
    return;
end




% --------- markerinfo from  tsv ---------
marker_data.data = marker_tsv_data_table.onset;
names = marker_tsv_data_table.event_type;
marker_data.markerinfo.name  = names;
[~,~,idxnames] = unique(names,'stable');
marker_data.markerinfo.value = idxnames;

% Imports task_names if available
if any(ismember(marker_tsv_data_table.Properties.VariableNames, {'task_name'}))
    marker_data.markerinfo.task_name = marker_tsv_data_table.task_name;
end


% --------- marker header ---------
marker_data.header.chantype = 'marker';
marker_data.header.units = 'events';
marker_data.header.sr = 1; % allways 1 
marker_data.header.StartTime = 0;
end