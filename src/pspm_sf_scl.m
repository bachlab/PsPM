function [sts, scl] = pspm_sf_scl(model, options)
% ● Description
%   pspm_sf_scl returns the mean skin conductance level for an epoch
% ● Format
%   [sts, scl] = pspm_sf_scl(model, options)
% ● Arguments
%   ┌────────model
%   ├─────────.scr : skin conductance epoch (maximum size depends on computing power,
%   │                a sensible size is 60 s at 10 Hz)
%   ├──────────.sr : [numeric] [unit: Hz] sampling rate.
%   └.missing_data : [Optional] missing epoch data, originally loaded as model.missing
%                    from pspm_sf, but calculated into .missing_data (created
%                    in pspm_sf and then transferred to pspm_sf_scl).
%                    1 = missing; missing and NaN samples are excluded.
%   * options: the options struct (not used)
% ● Outputs
%   * scl    : scl outputs
% ● History
%   Introduced In PsPM 3.0
%   Written in 2008-2015 by Dominik R Bach (Wellcome Trust Centre for Neuroimaging)
%   Maintained in 2022 by Teddy

% initialise
global settings
if isempty(settings)
  pspm_init;
end
sts = -1;
scl = [];

% check input arguments
if nargin < 1
  warning('No data specified'); return;
end
try model.scr; catch, warning('Input data is not defined.'); return; end

scr = double(model.scr(:)); 
valid = ~isnan(scr);         % only use samples that are not NaN

if isfield(model, 'missing_data') && ~isempty(model.missing_data)
  if numel(model.missing_data) ~= numel(scr); warning('ID:invalid_input', 'model.missing_data must have the same length as model.scr.'); return; end
  valid = valid & ~logical(model.missing_data(:));
end
if ~any(valid)
  warning('ID:invalid_input', 'No valid (non-missing) data in this epoch.'); return;
end

scl = mean(scr(valid));
sts = 1;

