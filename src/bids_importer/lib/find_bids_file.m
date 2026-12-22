function [data_file, json_file] = find_bids_file( ...
    ses_path, suffix, task_id, run_id, filters)
% FIND_BIDS_FILE  Locate a BIDS file using flexible entity filters.
%
%   [data_file, json_file] = find_bids_file( ...
%       ses_path, suffix, task_id, run_id, filters)
%
%   Inputs:
%       ses_path   - session directory
%       suffix     - file suffix to search (e.g. 'events.tsv.gz')
%       task_id    - task label (optional)
%       run_id     - run label (optional)
%       filters    - additional BIDS entity filters (optional)
%                    string or cell array of strings
%
%   Returns:
%       data_file  - matched file path
%       json_file  - corresponding JSON file (if applicable)

    % Handle optional inputs safely
    if nargin < 3 || isempty(task_id)
        task_id = '';
    end

    if nargin < 4 || isempty(run_id)
        run_id = '';
    end

    if nargin < 5 || isempty(filters)
        filters = {};
    end

    % Ensure filters is a cell array
    if ischar(filters) || isstring(filters)
        filters = {char(filters)};
    end

    % Find candidate files
    all_files = FindFiles(ses_path, suffix).files;

    % FindFiles returns char for a single hit, cellstr otherwise
    if ischar(all_files) || isstring(all_files)
        all_files = cellstr(all_files);
    end
    
    if isempty(all_files)
        all_files = {};
    end

    % BIDS entities (key-value) must match completely; free words (no '-')
    % such as 'eye' stay substring filters.
    entities = {};

    if ~isempty(task_id)
        entities{end+1} = sprintf('task-%s', task_id);
    end

    if ~isempty(run_id)
        entities{end+1} = sprintf('run-%s', run_id);
    end

    plain = {};

    for f = 1:numel(filters)
        if contains(filters{f}, '-')
            entities{end+1} = char(filters{f}); %#ok<AGROW>
        else
            plain{end+1} = char(filters{f}); %#ok<AGROW>
        end
    end

    % Keep only files whose NAME (not path) contains every entity completely
    keep = true(1, numel(all_files));
    for i = 1:numel(all_files)
        [~, name, ext] = fileparts(all_files{i});
        base = [name ext];
        for e = 1:numel(entities)
            pat = ['(^|_)' regexptranslate('escape', entities{e}) '_'];
            if isempty(regexp(base, pat, 'once'))
                keep(i) = false;
                break
            end
        end
    end
    all_files = all_files(keep);

    % Locate file
    data_file = [];
    if ~isempty(all_files)
        data_file = get_file_from_substring(plain, all_files, 'none');
    end

    % Same file in beh/ and physio/ (e.g. events.tsv): prefer beh/.
    % Other multiple matches (e.g. two eye recordings) stay a cell array.   
    if iscell(data_file)
        in_beh = contains(data_file, [filesep 'beh' filesep]);
        if sum(in_beh) == 1
            data_file = data_file{in_beh};
        end
    end

    % Find corresponding JSON
    if ~isempty(data_file)
        json_file = regexprep(data_file, '\.tsv(\.gz)?$', '.json');
        return;
    end

    % No match found
    data_file = '';
    json_file = '';
end
