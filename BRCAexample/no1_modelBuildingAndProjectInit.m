%% Main script n°1: Model Building & Project Initialization
% This script is showing how to build context-specific models using rFastcormics and how to integrate them in a TackleMMe project format suitable 
% for the rest of the analysis pipeline (singleModelAnalysis + modelsComparison).
% rFastcormics scripts are available from the CobraToolbox or from the
% following github repository: https://github.com/sysbiolux/rFASTCORMICS/tree/master/rFASTCORMICS%20for%20RNA-seq%20data/rFASTCORMICS_v2
% BRCA dataset used in this example was retrieved from TCGA using loadTCGAdata.R
% RPMI medium has been downloaded from https://github.com/sysbiolux/MetabolicMediaLibrary/tree/main/media

%% INITIALIZING THE ENVIRONNEMENT
initCobraToolbox();
changeCobraSolver('gurobi');
feature astheightlimit 2000;

%% DEFINE DATA FOLDER AND ADD IT TO THE PATH

dataPath = "/Users/leonie.thomas/Documents/fastcore_workflow_with_vanille/data/";


%% LOADING EXAMPLE WORKSPACE

brca_matrix = readtable(dataPath + "tcga_brca_fpkm_matrix.csv", 'ReadRowNames', true, 'VariableNamingRule', 'preserve');
samples_metadata = readtable(dataPath + "tcga_brca_fpkm_samples_metadata.csv", 'ReadRowNames', true, 'VariableNamingRule', 'preserve');
gene_metadata = readtable(dataPath + "tcga_brca_fpkm_gene_metadata.csv", 'ReadRowNames', true, 'VariableNamingRule', 'preserve');
origModel = load(dataPath + "Recon3D.mat").model;
dico = load(dataPath + "dico.mat").dico;
medium = readtable(dataPath + "RPMI1640.tsv", 'FileType', 'text', 'Delimiter', '\t');
% in case any of these lines throw an error, ensure that the download was
% succesful and check whether the issue can be resolved by pulling again
% from the git repository/downloading the files again from zenodo

%% RENAMING DICO COLUMNS 
dico.Properties.VariableNames{1} = 'geneIdsInModel';
dico.Properties.VariableNames{2} = 'geneIdsInData';

% Bonus: extra column with geneNames (for pipeline figures)
dico.geneNames = dico.geneIdsInData;

%% DISCRETIZATION

brcaMatrixArray = table2array(brca_matrix); % transform table to array
sampleNames = samples_metadata.barcode'; % sample names
discretized = discretizeFPKM(brcaMatrixArray, sampleNames);


%% GET DISCRETIZED MATRICES PER CONDITION

samples_metadata.sample_definition_stage_sample_type = samples_metadata.ajcc_pathologic_stage;
samples_metadata.sample_definition_stage_sample_type(find(contains(samples_metadata.sample_type, "Solid Tissue Normal"))) = {'Normal Tissue'};

groupDefinitions = struct('Control',   {{'Normal Tissue'}}, ...
                          'StageI',    {{'Stage I', 'Stage IB', 'Stage IA'}}, ...
                          'StageII',   {{'Stage II', 'Stage IIA', 'Stage IIB'}}, ...
                          'StageIII',  {{'Stage III', 'Stage IIIC', 'Stage IIIB', 'Stage IIIA'}}, ...
                          'StageIV',   {{'Stage IV'}});

dataForrFastcormicsPipeline = preprocessMetaDataForPipeline(samples_metadata, discretized, brcaMatrixArray, ...
                                                            'sample_definition_stage_sample_type', ...
                                                            groupDefinitions);

%%  CHECKING CONSISTENCY OF THE ORIGINAL MODEL
consistentRxnsBool = fastcc(origModel, 1e-4, 1);

consistentModel = removeRxns(origModel, origModel.rxns(setdiff(1:numel(origModel.rxns), consistentRxnsBool))); % create a consistent model based on the vector A
fastcc(consistentModel, 1e-4, 1);

%% CONSTRAINING MODEL BOUNDS USING MEDIUM CONCENTRATIONS & MANUALLY SET CONSTRAINTS

biomassRxn = 'biomass_reaction';

% metabolites we know the cell must or must not be able to consume
manuallySetBoundaries = struct();
manuallySetBoundaries.closedImports = {'EX_h2o2[e]', 'EX_o2s[e]', 'EX_oh1[e]', 'EX_ppi[e]'};
manuallySetBoundaries.closedExports = {'sink_band[c]', 'EX_o2s[e]', 'EX_oh1[e]'};
manuallySetBoundaries.unconstrainedImports = {'EX_o2[e]', 'EX_h2o[e]', 'EX_co2[e]', 'EX_h[e]'};
manuallySetBoundaries.unconstrainedExports = {}; 

%
medium.Concentration_uM = medium.Concentration_M*1e6;
mediumConstrainedModel = changeRxnBounds(consistentModel, medium.ExRxns_Recon3D, -medium.Concentration_uM, 'l');
% Adding specific constraints
mediumConstrainedModel = changeRxnBounds(mediumConstrainedModel, manuallySetBoundaries.closedImports , 0, 'l'); % closing uptakes
mediumConstrainedModel = changeRxnBounds(mediumConstrainedModel, manuallySetBoundaries.closedExports, 0, 'u'); % closing exports
% Checking model consistency
consistentRxnsBoolAfterMedium = fastcc(mediumConstrainedModel, 1e-4, 1);
consistentMediumConstrainedModel = removeRxns(mediumConstrainedModel, mediumConstrainedModel.rxns(setdiff(1:numel(mediumConstrainedModel.rxns), ...
    consistentRxnsBoolAfterMedium)));

consistentMediumConstrainedModel = changeObjective(consistentMediumConstrainedModel, biomassRxn);

%% SETTINGS
rownames = gene_metadata.gene_name; % gene_names, needed for rFastcormics
consensusProportion = 0.75;
epsilon = 1e-4;
optionalSettings = {};
optionalSettings.medium = medium.Mets_Recon3D; % the rest will be closed
optionalSettings.notMediumConstrained = manuallySetBoundaries.unconstrainedImports; % stay opened
optionalSettings.func = {biomassRxn, 'biomass_maintenance', 'DM_atp_c_'}; % force the inclusion in the model
adaptiveScalingFlag = 0;
fillingMediumFlag = 1;

%% RUNNING rFASTCORMICS
% Extra documentation for rFASTCORMICS can be found here: https://github.com/sysbiolux/rFASTCORMICS/tree/master/rFASTCORMICS%20for%20RNA-seq%20data/rFASTCORMICS_v2

modelsToBuild = fieldnames(dataForrFastcormicsPipeline);

for i = 1:numel(modelsToBuild)
    g = modelsToBuild{i};
    refModelname = 'consistentMediumConstrainedModel';
    refModel = evalin('base', refModelname);

    [results.(g).model, results.(g).retainedRxns, ...
     results.(g).idxCoreReactions, results.(g).paramsForPipeline] = rFastcormicsPipeline(refModel, dataForrFastcormicsPipeline.(g).discretizedData, rownames, dico, biomassRxn, ...
                                                                                         consensusProportion, epsilon, optionalSettings, fillingMediumFlag, adaptiveScalingFlag);

    results.(g).paramsForPipeline.modelName = g;
    results.(g).paramsForPipeline.mediumComposition = medium;
    results.(g).paramsForPipeline.referenceModel = refModelname;
    results.(g).paramsForPipeline.expressionData = dataForrFastcormicsPipeline.(g).expressionData;
    results.(g).paramsForPipeline.manuallySetBoundaries = manuallySetBoundaries;
    results.(g).paramsForPipeline.sampleMetadata = dataForrFastcormicsPipeline.(g).sampleMetadata;
    results.(g).paramsForPipeline.sampleLabeling = dataForrFastcormicsPipeline.(g).sampleLabeling;
end

%% CREATE A PROJECT
paramsForPipeline = struct2cell(structfun(@(x) x.paramsForPipeline, results, "UniformOutput", false))';
BRCAProject = createProject(paramsForPipeline);

%% ADD A MODEL TO AN EXISTING PROJECT
% can be done with any model, here we add the consistentMediumConstrainedModel since we need it later to use it as a reference model to compare all the models to it
paramsConsistentMediumConstrainedModel = struct();
paramsConsistentMediumConstrainedModel.modelName = "consistentMediumConstrainedModel";
paramsConsistentMediumConstrainedModel.contextSpecificModel = consistentMediumConstrainedModel;
paramsConsistentMediumConstrainedModel.dico = dico;
paramsConsistentMediumConstrainedModel.mediumComposition = medium;
BRCAProject = addModelsToProject(BRCAProject, {paramsConsistentMediumConstrainedModel});

save(dataPath + "20261211_BRCAdownsampledProjectNo1.mat", 'BRCAProject')
save(dataPath + "20261211_BRCAdownsampledworkspaceTutoNo1.mat", '-v7.3')