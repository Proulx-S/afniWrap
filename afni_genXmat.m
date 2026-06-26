function [X,meta] = afni_genXmat(spec,verbose)
% afni_genXmat  Generate a 3dDeconvolve design matrix WITHOUT fitting any data.
%
%   [X,meta] = afni_genXmat(spec) builds a 3dDeconvolve command using the
%   "-nodata" option (no input volumes are read or written) and the "-x1D_stop"
%   option (3dDeconvolve writes the design matrix and stops before fitting).
%   The resulting .xmat.1D is read back into MATLAB and returned as X.
%
%   This is the ONLY AFNI call in the OLS deconvolution workflow: AFNI is used
%   solely to construct the design matrix (baseline polynomials + stimulus basis
%   regressors); the fitting and statistics are done natively in MATLAB
%   (see fitGlmOls / glmFtest / getTentResp in vfMRItools).
%
%   spec fields
%     .runFrames        [1xR] number of time frames in each run
%     .tr               scalar, data TR in seconds (sets the baseline time grid)
%     .polort           'A' (auto) or a non-negative integer            [default 'A']
%     .localTimes       logical, emit -local_times                      [default true]
%     .stimTimesSubtract scalar seconds for -stim_times_subtract, or []  [default []]
%     .trDecon          scalar seconds for -TR_times (TENT/TENTzero)    [default .tr]
%     .stim             struct array, one element per stimulus condition:
%                          .label  char, stimulus label
%                          .onset  [1xnEvent] event onset times (s), run-relative;
%                                  written once per run (constant across runs), OR
%                                  a {1xR} cell of per-run onset vectors
%                          .model  char, e.g. 'TENTzero(0,42,51)' or 'SPMG2(5)'
%
%   meta fields
%     .colLabels   {1xp} cell of column labels (from xmat header)
%     .colGroup    [1xp] group id per column: -1 = baseline, k = stimulus k
%     .baseCols    indices of baseline (polort) columns
%     .stimCols    {1xK} cell, column indices belonging to each stimulus
%     .runStart    [1xR] 0-based starting row of each run
%     .cmd         the 3dDeconvolve command (cell of lines)
%     .fXmat       path to the generated .xmat.1D file
%
%   AFNI is invoked through the global `src.afni` module-load string, exactly as
%   the rest of Seb's pipeline (see doIt.m environment setup).

    global src
    if ~exist('verbose','var') || isempty(verbose); verbose = false; end
    if ~isfield(spec,'polort')     || isempty(spec.polort);     spec.polort = 'A';      end
    if ~isfield(spec,'localTimes') || isempty(spec.localTimes); spec.localTimes = true; end
    if ~isfield(spec,'trDecon')    || isempty(spec.trDecon);    spec.trDecon = spec.tr; end
    if ~isfield(spec,'stimTimesSubtract'); spec.stimTimesSubtract = []; end

    R  = numel(spec.runFrames);
    NT = sum(spec.runFrames);
    runStart = [0 cumsum(spec.runFrames(1:end-1))];

    wd    = tempname; mkdir(wd);
    fXmat = fullfile(wd,'design.xmat.1D');

    % --- write one stimulus-times file per condition (rows = runs) ---
    K = numel(spec.stim);
    fStim = cell(1,K);
    for k = 1:K
        fStim{k} = fullfile(wd,sprintf('stim%d_times.1D',k));
        ons = spec.stim(k).onset;
        fid = fopen(fStim{k},'w');
        for r = 1:R
            if iscell(ons); v = ons{r}; else; v = ons; end
            fprintf(fid,'%.6f ',v); fprintf(fid,'\n');
        end
        fclose(fid);
    end

    % --- assemble 3dDeconvolve command ---
    if ischar(spec.polort); polortStr = spec.polort; else; polortStr = num2str(spec.polort); end
    cmd = {src.afni};
    cmd{end+1} = '3dDeconvolve -overwrite \';
    cmd{end+1} = ['-nodata ' num2str(NT) ' ' num2str(spec.tr,'%f') ' \'];
    if R>1
        cmd{end+1} = ['-concat ''1D: ' num2str(runStart) ''' \'];
    end
    cmd{end+1} = ['-polort ' polortStr ' \'];
    if spec.localTimes
        cmd{end+1} = '-local_times \';
    else
        cmd{end+1} = '-global_times \';
    end
    if ~isempty(spec.stimTimesSubtract)
        cmd{end+1} = ['-stim_times_subtract ' num2str(spec.stimTimesSubtract,'%f') ' \'];
    end
    cmd{end+1} = ['-num_stimts ' num2str(K) ' \'];
    cmd{end+1} = ['-TR_times ' num2str(spec.trDecon,'%f') ' \'];
    for k = 1:K
        cmd{end+1} = ['-stim_label ' num2str(k) ' ' spec.stim(k).label ' \'];
        cmd{end+1} = ['-stim_times ' num2str(k) ' ' fStim{k} ' ''' spec.stim(k).model ''' \'];
    end
    cmd{end+1} = ['-x1D ' fXmat ' \'];
    cmd{end+1} = '-x1D_stop';

    runSysCmd(cmd, fullfile(wd,'cmd-3dDeconvolve.txt'), verbose);

    % --- read matrix + header metadata back to MATLAB ---
    [X,meta] = readXmat(fXmat);
    meta.runStart = runStart;
    meta.cmd      = cmd;
    meta.fXmat    = fXmat;
end


function [X,meta] = readXmat(f)
% Parse an AFNI .xmat.1D file: numeric body + the header fields we need.
    txt   = string(fileread(f));
    lines = splitlines(txt);
    body  = lines(~startsWith(strip(lines),'#') & strlength(strip(lines))>0);
    X     = str2num(char(body)); %#ok<ST2NM>

    meta = struct();
    meta.colLabels = getHdrList(txt,'ColumnLabels',' ; ');
    grp            = getHdrList(txt,'ColumnGroups',',');
    % ColumnGroups looks like "18@-1,49@1" -> expand to per-column group ids
    colGroup = [];
    for i = 1:numel(grp)
        tok = sscanf(grp{i},'%d@%d');
        if numel(tok)==2
            colGroup = [colGroup repmat(tok(2),1,tok(1))]; %#ok<AGROW>
        else
            colGroup = [colGroup str2double(grp{i})]; %#ok<AGROW>
        end
    end
    meta.colGroup = colGroup;
    meta.baseCols = find(colGroup<0);
    stimIds = unique(colGroup(colGroup>0));
    meta.stimCols = arrayfun(@(k) find(colGroup==k), stimIds, 'UniformOutput', false);
end


function items = getHdrList(txt,key,delim)
% Extract a quoted header value (key = "....") and split on delim.
    pat = key + " = """ + "(?<v>[^""]*)" + """";
    tk  = regexp(txt, pat, 'names', 'once');
    if isempty(tk); items = {}; return; end
    items = strtrim(split(string(tk.v), delim));
    items = cellstr(items(:).');
end
