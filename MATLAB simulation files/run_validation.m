function run_validation
% GROUP 18 | Reproducible supplemental validation for MATLAB R2026b.
% Run from the root of Group18_AI_MPPT_Submission:
%     bdclose('all'); run_validation
% The VERIFIED run_project.m and all original SLX/MAT files are untouched.
% This creates a temporary runner that retains the normal simulation traces,
% runs the supplemental checks, and removes temporary files after success.

root = fileparts(mfilename('fullpath'));
original = fullfile(root,'run_project.m');
checker = fullfile(root,'complete_missing_validation.m');
assert(isfile(original),'Missing original run_project.m in %s',root);
assert(isfile(checker),'Missing complete_missing_validation.m in %s',root);
assert(isfolder(fullfile(root,'Models')),'Missing Models folder');

src = fileread(original);
oldHeader = 'function run_project';
newHeader = 'function run_project_for_validation';
assert(startsWith(strtrim(src),oldHeader), ...
    'Unexpected run_project.m function header. Original file was not modified.');
src = regexprep(src,'^function\s+run_project\s*(\r?\n)', ...
    ['function run_project_for_validation' '$1'],'once');

% Original final runner deletes _temporary_traces before returning. In this
% short-lived copy ONLY, disable precisely that cleanup line.
cleanup = "if isfolder(traceDir), rmdir(traceDir,'s'); end";
assert(count(string(src),cleanup)==1, ...
    'Expected one trace cleanup line in original runner. No changes made.');
src = strrep(src,char(cleanup), ...
    '% Trace cleanup disabled ONLY in this temporary runner.');
assert(~strcmp(src,fileread(original)),'Temporary runner was not created.');

tempRunner = fullfile(root,'run_project_for_validation.m');
assert(~isfile(tempRunner), ...
    'Temporary runner already exists. Remove it only if no MATLAB run is in progress: %s',tempRunner);
fid=fopen(tempRunner,'w');
assert(fid>0,'Cannot write temporary runner: %s',tempRunner);
try
    fprintf(fid,'%s',src);
    fclose(fid);
catch ME
    fclose(fid);
    if isfile(tempRunner),delete(tempRunner);end
    rethrow(ME);
end
fileGuard=onCleanup(@() cleanupRunner(tempRunner)); %#ok<NASGU>

fprintf('\nGROUP 18 | REPRODUCIBLE VALIDATION\n');
fprintf('Original run_project.m preserved (temporary copy used).\n');
fprintf('Step 1/2: Regenerating the six physical simulations and trace data...\n');
rehash;
feval('run_project_for_validation');

outdir=fullfile(root,'Results');
tracedir=fullfile(outdir,'_temporary_traces');
controllers={'Fixed072','PO','ANN'};
profiles={'wind_steps','wind_gusts'};
for k=1:numel(profiles)
    for j=1:numel(controllers)
        f=fullfile(tracedir,[profiles{k} '_' controllers{j} '_trace.csv']);
        assert(isfile(f),'Expected simulation trace missing: %s',f);
    end
end
fprintf('Step 2/2: Running Cp verification and tracking-time analysis...\n');
complete_missing_validation;
required={'04_Cp_Curve_Validation.png','05_Tracking_Speed.png', ...
    'Tracking_Speed.csv','Cp_Curve_Data.csv','Cp_Validation.txt','Tracking_Method.txt'};
for k=1:numel(required)
    assert(isfile(fullfile(outdir,required{k})), ...
        'Required validation result missing: %s',required{k});
end
% Remove intermediate trace files after extracting all needed results.
if isfolder(tracedir),rmdir(tracedir,'s');end
fprintf('\nVALIDATION COMPLETE. Permanent outputs are in Results.\n');
fprintf('Original models, trained ANN, and run_project.m were not changed.\n');
end

function cleanupRunner(path)
% MATLAB may retain a function in memory even after its temporary file is
% removed; clear it when possible without disrupting original models.
try
    clear('run_project_for_validation');
catch
end
if isfile(path)
    try
        delete(path);
    catch
        warning('Temporary runner remains: %s. Delete it after MATLAB finishes.',path);
    end
end
end
