function project = singleModelAnalysis(project, parameterTable, modelList, analyses, saveCheckpoint, resumeFromCheckpoint,checkpointFileName)
% Runs analyses on one or multiple models and stores results.
%
% This function performs one or several analyses on each model in the
% provided list and stores the results under a timestamped analysis ID
% in the project structure. A checkpoint system is available to resume
% after a crash.
%
% Arguments:
%   project (struct): Project structure created by createProject.
%   parameterTable (table): Parameter table defining analysis settings.
%       See the Single Model Analysis page for details.
%   modelList (cell): Names of the models to analyze. If empty, all
%       models in the project are used.
%   analyses (cell): List of analyses to perform. If empty, all
%       available analyses are run. Valid keys: FBA, FVA, sampling,
%       loopless, kld, singleGeneDeletion, doubleGeneDeletion.
%   saveCheckpoint (logical): Whether to save a checkpoint after each
%       model. Default: true.
%   resumeFromCheckpoint (logical): Whether to resume from the last
%       saved checkpoint. Default: false.
%   resumeFromCheckpoint (string): Specify the checkpoint file name you
%       want to resume from. Default: empty string.
%
% Returns:
%   project (struct): The input project with an analysis field added
%       to each analyzed model.
%
% Examples:
%   ```matlab
%   % Run all analyses on all models
%   project = singleModelAnalysis(project, parameterTable);
%
%   % Run FBA and sampling on specific models
%   project = singleModelAnalysis(project, parameterTable, ...
%       {"model1", "model2"}, {"FBA", "sampling"});
%
%   % Resume after a crash
%   project = singleModelAnalysis(project, parameterTable, ...
%       resumeFromCheckpoint = true);
%   ```
%
% Note:
%   When loopless is requested without sampling, a samplingToUse
%   parameter must be provided in the parameter table, referencing a
%   previous sampling analysis ID. The IDs must be listed in the same
%   order as the models in modelList.
%
% Warning:
%   Unimplemented analyses requested in the analyses list are skipped
%   with a console warning.
%
arguments
    project struct
    parameterTable table
    modelList {mustBeText} = {}
    analyses cell {mustBeVectorOrEmpty} = {}
    saveCheckpoint logical = true
    resumeFromCheckpoint logical = false
    checkpointFileName string =""
end

%% Check the structure of project
modelList = checkStructureForSingleModelAnalysis(project, modelList); % get valid models

%% Check format of parameter table
checkParamTableFormat(parameterTable)

%% Check that given analysis are part of the list
validAnalyses = {'FBA', 'FVA', 'sampling', 'loopless', 'kld', 'singleGeneDeletion', 'doubleGeneDeletion'};

if isempty(analyses) || (ischar(analyses) && isempty(analyses))
    toPerform = validAnalyses;
else
    isImplemented = ismember(analyses, validAnalyses);
    if ~all(isImplemented)
        notImplemented = analyses(~isImplemented);
        fprintf('The following analyses are not implemented and will not be performed:');
        for i = 1:length(notImplemented)
            fprintf(' - %s', notImplemented{i});
        end
    end
    toPerform = analyses(isImplemented);
end

% check that the loopless ID given are valid analysisIDs 
% check that the given analysis IDs for the loopless are actually
% available in the corresponding models 
if any("loopless" == analyses) && ~any("sampling" == analyses)
    % check that we have as many samplingIDs given as models
    analysisIDSampling = parameterTable.Value{parameterTable.Parameter == "samplingToUse" & parameterTable.Analysis == "loopless"};
    analysisID = split(string(analysisIDSampling),"/");
    assert(length(analysisID) == length(modelList));
    % check that the sampling analysisIDs are in the same order as the
    % models
    for m = 1:numel(modelList)
        mod = string(modelList(m));
        anaID = analysisID(m);
        if isfield(project.models.(mod),"analysis")
            if ~ismember(anaID, fieldnames(project.models.(mod).analysis))
                error("The analysisID (%s) for model %s can not be found! Check again the analysis IDs (samplingToUse parameter) you specified in the defaultParametersAnalysis.csv. The analysisIDs should be in the same order as their corresponding models are given in the modelList.",...
                      anaID,mod)
            end
        end
    end
end

% Checkpoint: optionally resume from last saved model
checkpointFile = checkpointFileName;
startIdx = 1;

if resumeFromCheckpoint && exist(checkpointFile, 'file')
    loaded = load(checkpointFile);
    % check that the checkpoint loaded entails the same models!
    loadedModelNames = fieldnames(loaded.project.models);
    projectModelNames = fieldnames(project.models);
    for modelCount=1:loaded.i
        if ~strcmp(loadedModelNames{modelCount}, projectModelNames{modelCount})
            error('The project in the loaded checkpoint and the current project you are working on are not the same. Choose a different checkpoint file to load.')
        else
            loadedmodel = loaded.project.models.(loadedModelNames{modelCount}).model;
            projectmodel = project.models.(loadedModelNames{modelCount}).model;
            if ~isequal(projectmodel.rxns, loadedmodel.rxns)
                error('The models in the loaded checkpoint have the same name but not the same rxns inside. Choose a different checkpoint file to load.')
            end
        end

    end
    %
    project = loaded.project;
    startIdx = loaded.i + 1;
    if startIdx <= numel(modelList)
        fprintf('Checkpoint loaded — resuming at model %d/%d (%s)\n', ...
                startIdx, numel(modelList), modelList{startIdx});
    end
end

%% Run analysis
for i = startIdx:numel(modelList)
    name = modelList{i};
    fprintf('Analysis running for model %s (%d/%d)\n', name, i, numel(modelList));

    if ~isfield(project.models.(name), 'analysis')
        project.models.(name).analysis = struct();
    end

    % Analysis id
    id = ['analysis_' char(datetime("now", "Format", "yyyyMMdd_HHmm"))];
    project.models.(name).analysis.(id) = struct();
    
    % select analysisID used for sampling in case loopless is run 
    if any("loopless" == analyses) & ~any("sampling" == analyses)
        parameterTable.Value{parameterTable.Parameter == "samplingToUse" & parameterTable.Analysis == "loopless"} = analysisID(i);
    else % if the sampling is run in the same analysis run, that sampling will be automatically used for the loopless sampling
        parameterTable.Value{parameterTable.Parameter == "samplingToUse" & parameterTable.Analysis == "loopless"} = id;
    end
    % Store the settings
    project.models.(name).analysis.(id).parameters = parameterTable;

    % Checkpoint: try/catch to save state before crash propagates
    try
        project = performAnalysis(project, parameterTable, name, toPerform, id);
    catch ME
        fprintf('Error on model %s : %s', name, ME.message);
        fprintf('Stack:');
        for s = 1:numel(ME.stack)
            fprintf('  %s (line %d)', ME.stack(s).name, ME.stack(s).line);
        end
        fprintf('Last valid checkpoint: model %d (%s).\n', i-1, modelList{i-1});
        fprintf('Partial project returned. Relaunch with resumeFromCheckpoint=true to resume.\n');
        return;
    end

    % Checkpoint: save after each successful model
    newCheckPointFileName = strcat(string(datetime('now', 'Format','yyyyMMddHHmm')), "_checkpoint.mat");
    if saveCheckpoint
        save(cnewCheckPointFileName, 'project', 'i', '-v7.3');
        fprintf('Checkpoint saved (model %d/%d)\n', i, numel(modelList));
    end
    % End checkpoint save

end

%% Checkpoint: clean up if all models completed
if saveCheckpoint && exist(newCheckPointFileName, 'file')
    delete(newCheckPointFileName);
    fprintf('All models analyzed — checkpoint deleted.');
end

end