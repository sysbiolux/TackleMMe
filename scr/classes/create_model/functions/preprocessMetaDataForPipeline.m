function splitedIntoGroupsDataObject = preprocessMetaDataForPipeline(sampleMetadata, discretizedData, expressionData, columnName, groupDefinitions, sameSampleCountPerCondition)
% The preprocessing function preparse the discretized data as well as the
% expression data into their corresponding group to be plugged into the
% rFastcormicsPipeline function. 
% The prerequisists for the use of this function are that there is a
% sampleMetadata table that defines which samples are in which category. 
%
%
% USAGE:
%
%   splitedIntoGroupsDataObject = preprocessMetaDataForPipeline(sampleMetadatadiscretizedData, expressionData, columnName, groupDefinitions, sameSampleCountPerCondition)
%
% INPUTS:
%   sampleMetadata:        table with the (clinical/experimental) metadata
%                          of the samples that are in the discretizedData and expressionData
%                          object. Needs to have as many rows as the
%                          discretized and expresseionData has columns.
%                          
%                           % Example Metadata Table:
%                            -------------------------------------
%                            SampleID        | condition | stage     
%                            -------------------------------------
%                            Sample1         | healthy   | 0      
%                            Sample2         | healthy   | 0      
%                            Sample3         | disease1  | 1     
%                            Sample4         | disease1  | 1     
%                            Sample5         | disease2  | 2     
%                            Sample6         | disease2  | 2      
%                            -------------------------------------
%
%   discretizedData:       table - output of the discretizeFPKM function 
%   expresssionData:       table - input of the discretizeFPKM function 
%   columnName:            char - name of the column that defines the grouping of
%                          the samples. In the Example above it could be 
%                          either "condition"  or "stage" or "SampleID" .
%   groupDefinitions:      struct - defining which values will be included
%                          into which models.
%                          Example for the metadata table above: 
%
%                          groupDefinitions = struct('Control',   {{'healthy'}}, ...
%                                                    'diseased',   {{'disease1','disease2'}});
%
%                          or in case you are only interested in disease1:
%
%                          groupDefinitions = struct('Control',   {{'healthy'}}, ...
%                                                    'diseased',   {{'disease1'}});
% OPTIONAL INPUTS: 
%   sameSampleCountPerCondition:    numeric - 0 or 1 (default:1). 
%                                   Downsampling so that all groups entail
%                                   the same amount of samples -> 1
%                                   Leaving the number of samples per group
%                                   unbalanced -> 0
%
%
% OUTPUTS:
%   splitedIntoGroupsDataObject:    struct - entailing the data per model
%                                   to be build after using rFastcormicsPipeline function.
%
% EXAMPLE:
%
%   groupDefinitions = struct('Control',   {{'healthy'}},
%                             'diseased',   {{'disease1','disease2'}});
%
%   splitedIntoGroupsDataObject = preprocessMetaDataForPipeline(sampleMetadatadiscretizedData,
%                                                               expressionData, 'condition',
%                                                               groupDefinitions,0)
%
%   
% .. Authors:
%       - Leonie Thomas, 2026, University of Luxembourg

arguments
    sampleMetadata
    discretizedData
    expressionData
    columnName string
    groupDefinitions (1,1) struct 
    sameSampleCountPerCondition (1,1) double {mustBeMember(sameSampleCountPerCondition, [0 1])} = 1
end

    % Check dimensions
    if height(sampleMetadata) ~= size(discretizedData, 2)
        error('Metadata rows must match the number of discretized data columns.');
    end
    if height(sampleMetadata) ~= size(expressionData, 2)
        error('Metadata rows must match the number of expression data columns.');
    end
    % Check columnName exists in sampleMetadata
    if ~ismember(columnName, sampleMetadata.Properties.VariableNames)
        error('columnName must correspond to an existing column in sampleMetadata.');
    end
    
    % Check group definitions exist in the selected metadata column
    % Check group definitions exist in the selected metadata column
    metadataValues = string(sampleMetadata.(columnName));
    
    groupNames = fieldnames(groupDefinitions);
    for i = 1:numel(groupNames)
    
        groupValues = string(groupDefinitions.(groupNames{i}));
        missingValues = setdiff(groupValues, metadataValues);
    
        if ~isempty(missingValues)
            error('The following values in groupDefinitions.%s are missing from sampleMetadata.%s: %s. Please delete it or double check that the spelling is correct!', ...
                groupNames{i}, columnName, strjoin(missingValues, ', '));
        end
    
    end
    
    % Check sameSampleCountPerCondition
    if ~ismember(sameSampleCountPerCondition, [0 1])
        error('sameSampleCountPerCondition must be either 0 or 1.');
    end

    %%

    % Get sampleMetadata values
    sampleMetadataValues = lower(strtrim(string(sampleMetadata.(columnName))));

    % Get group names
    groupNames = fieldnames(groupDefinitions);

    % Loop through groups
    for i = 1:numel(groupNames)

        groupName = groupNames{i};

        % Values belonging to the current group
        groupValues = lower(strtrim(string(groupDefinitions.(groupName))));

        % Identify samples
        idx = find(ismember(sampleMetadataValues, groupValues));

        % Store results
        groupedData.(groupName).indices = idx;
        groupedData.(groupName).discretizedData = discretizedData(:, idx);
        groupedData.(groupName).expressionData = expressionData(:, idx);
        groupedData.(groupName).sampleMetadata = sampleMetadata(idx, :);
        groupedData.(groupName).modelName = groupName;
        groupedData.(groupName).sampleLabeling = columnName;

        % Add group label
        groupedData.(groupName).sampleMetadata.sample_labeling = ...
            repmat({groupName}, numel(idx), 1);

        % Print sample count
        fprintf('%-15s: %d samples\n', groupName, numel(idx));

    end

    if sameSampleCountPerCondition
        mincountSamples = min(structfun(@(x) length(x.indices), groupedData));
        fprintf('The smallest group entails %d samples.\n All other groups are randomly sampled to have the same amount of samples.', mincountSamples);
        for i = 1:numel(groupNames)
            groupName = groupNames{i};
            rng(42);  % Set reproducible random seed
            sizeData = size(groupedData.(groupName).discretizedData);
            fprintf('%s: downsampled from %d samples to %d samples. \n', groupName, sizeData(2), mincountSamples);
            idx = randperm(sizeData(2), mincountSamples);
            groupedData.(groupName).discretizedData = groupedData.(groupName).discretizedData(:, idx);
            groupedData.(groupName).expressionData = groupedData.(groupName).expressionData (:, idx);
            groupedData.(groupName).sampleMetadata = groupedData.(groupName).sampleMetadata(idx, :);
        end
    end

    splitedIntoGroupsDataObject = groupedData;

end
