function [idxPathways, namesPathways] = getDefaultSubsystems(project, referenceModel)
% Retrieves reaction indices associated with the default metabolic pathways
% used for comparative analyses and visualization in TackleMMe.
%
% The function automatically identifies the most appropriate subsystem
% naming convention by comparing the subsystem annotations of the reference
% model with predefined nomenclature-specific signatures.
%
% The original TackleMMe selection criteria are preserved for Recon models
% to ensure backward compatibility with previous analyses.
%
% USAGE:
%
%    [idxPathways, namesPathways] = getDefaultSubsystems(project, referenceModel)
%
% INPUTS:
%    project:           TackleMMe project structure containing the metabolic
%                       models. The following field is required:
%
%                         * .models.(referenceModel).model.subSystems -
%                           Subsystem annotations of the reference model.
%
%    referenceModel:    Name of the reference model stored in project.models
%                       (character vector or string).
%
% OUTPUTS:
%    idxPathways:       1 x 12 cell array containing the reaction indices
%                       associated with each default metabolic pathway
%                       in the reference model.
%
%    namesPathways:     1 x 12 string array containing the standardized
%                       pathway names used for visualization.
%
% EXAMPLE:
%
%    [idxPathways, namesPathways] = getDefaultSubsystems(project, referenceModel);
%
%    % Retrieve the reaction IDs associated with glycolysis/gluconeogenesis
%    glycolysisRxns = project.models.(referenceModel).model.rxns(idxPathways{1});
%
% NOTES:
%
%    - Supported nomenclatures include Recon, Human-GEM and HMR2-based
%      models such as iHepatocytes2322.
%    - Nomenclature detection relies exclusively on subsystem annotations.
%    - The original Recon selection criteria are preserved.
%    - Each unique subsystem name contributes once to the detection score.
%    - Recon is used as the default nomenclature when detection is
%      inconclusive.
%    - The original subsystem annotations are not modified.
%    - Differences in subsystem granularity between reconstructions may
%      result in different biological coverage of the same pathway.
%
% See also functionalComparison, samplingComparison, visualizeFluxsum,
%          getNetworkActivity


    %% Extract subsystem annotations from the reference model

    subs = project.models.(referenceModel).model.subSystems;


    %% Detect subsystem naming convention

    % Define characteristic subsystem names for Recon models.
    % Preserve original capitalization and spacing because these
    % differences can help distinguish between nomenclatures.

    reconSignature = [
        "Glycolysis/gluconeogenesis"
        "Citric acid cycle"
        "Exchange/demand reaction"
        "Nucleotide interconversion"
        "Glutamate metabolism"
        "Fatty acid synthesis"
    ];

    % Define characteristic subsystem names for Human-GEM and HMR2-based
    % models, including iHepatocytes2322.
    %
    % These model families share several subsystem naming conventions
    % and can therefore be handled using a common selection strategy.

    humanSignature = [
        "Glycolysis / Gluconeogenesis"
        "Tricarboxylic acid cycle and glyoxylate/dicarboxylate metabolism"
        "Exchange/demand reactions"
        "Exchange reactions"
        "Nucleotide metabolism"
        "Alanine, aspartate and glutamate metabolism"
        "Fatty acid biosynthesis (even-chain)"
        "Fatty acid biosynthesis (odd-chain)"
    ];

    % Extract unique subsystem names for nomenclature detection.
    % Handle both standard and nested cell arrays.

    if iscell(subs)

        subsystemLabels = cell(size(subs));

        for i = 1:numel(subs)
            value = string(subs{i});
            subsystemLabels{i} = value(:);
        end

        uniqueSubs = unique(vertcat(subsystemLabels{:}));

    else

        uniqueSubs = unique(string(subs));

    end

    % Count the number of matching subsystem names for each nomenclature,
    % independently of the number of reactions assigned to each subsystem.

    scoreRecon = sum(ismember(reconSignature, uniqueSubs));
    scoreHuman = sum(ismember(humanSignature, uniqueSubs));

    % Select the nomenclature with the highest matching score.
    % Prioritize Recon in case of equal scores to preserve backward
    % compatibility with the original implementation.

    useRecon = scoreRecon >= scoreHuman;


    %% Identify reactions associated with default metabolic pathways

    if useRecon

        %% Recon nomenclature

        % Preserve the original TackleMMe selection criteria exactly.
        % No normalization, alternative names or additional subsystem
        % categories are introduced in this branch.

        gly = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                           "Glycolysis/gluconeogenesis"));

        tca = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                           "Citric acid cycle"));

        PPP = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                           "Pentose phosphate pathway"));

        ex = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                          "Exchange/demand reaction"));

        pyr = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                           "Pyruvate metabolism"));

        purine = find(contains(string(project.models.(referenceModel).model.subSystems), ...
                               "Purine "));

        pyrimidine = find(contains(string(project.models.(referenceModel).model.subSystems), ...
                                   "Pyrimidine "));

        nuc = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                           "Nucleotide interconversion"));

        glut = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                            "Glutamate metabolism"));

        ureaCycle = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                                 "Urea cycle"));

        proline = find(matches(string(project.models.(referenceModel).model.subSystems), ...
                               "Arginine and proline metabolism"));


        % Identify amino acid metabolism subsystems.
        % Retained from the original implementation although AA is
        % currently not included in the output.

        subs = string(project.models.(referenceModel).model.subSystems);

        mask = contains(lower(subs), ...
            ["alanine", "glycine", "valine", "leucine", "isoleucine", ...
             "serine", "threonine", "cysteine", "methionine", ...
             "aspartate", "asparagine", "glutamate", "glutamine", ...
             "arginine", "proline", "histidine", "phenylalanine", ...
             "tyrosine", "tryptophan"]);

        AA = find(mask);


        % Preserve the original grouping of lipid-related subsystems.

        lipidSubsystems = [
            "Fatty acid oxidation"
            "Fatty acid synthesis"
            "Glycerophospholipid metabolism"
            "Sphingolipid metabolism"
            "Cholesterol metabolism"
        ];

        mask = ismember(subs, lipidSubsystems);
        lipids = find(mask);


    else

        %% Human-GEM and HMR2 nomenclature

        % Handle different subsystem storage formats, including
        % multiple subsystem annotations per reaction.

        if ischar(subs)
            subs = cellstr(subs);
        end

        subs = subs(:);

        % Preserve the original reaction indices.

        rxn = (1:numel(subs))';

        if iscell(subs)

            labels = cell(size(subs));

            for i = 1:numel(subs)
                value = string(subs{i});
                labels{i} = value(:);
            end

            % Repeat reaction indices for reactions assigned to
            % multiple subsystems.

            rxn = repelem(rxn, cellfun(@numel, labels));
            subs = string(vertcat(labels{:}));

        else

            subs = string(subs);

        end


        %% Normalize subsystem names

        % Normalize capitalization and whitespace to accommodate
        % minor differences between Human-GEM and HMR2 annotations.

        subs(ismissing(subs)) = "";
        subs = regexprep(lower(strip(subs)), '\s+', ' ');
        subs = regexprep(subs, '\s*/\s*', '/');


        %% Identify central carbon metabolism pathways

        % Glycolysis and gluconeogenesis

        mask = ismember(subs, [
            "glycolysis/gluconeogenesis"
            "glycolysis and gluconeogenesis"
            "glycolysis"
            "gluconeogenesis"
        ]);

        gly = unique(rxn(mask));


        % Citric acid cycle
        % Human-GEM combines the TCA cycle with glyoxylate and
        % dicarboxylate metabolism.

        mask = ismember(subs, [
            "citric acid cycle"
            "tricarboxylic acid cycle"
            "tca cycle"
            "citrate cycle (tca cycle)"
            "citric acid cycle (tca cycle)"
        ]);

        % Use the broader subsystem only when no specific TCA cycle
        % annotation has been identified.

        if ~any(mask)

            mask = ismember(subs, [
                "tricarboxylic acid cycle and glyoxylate/dicarboxylate metabolism"
                "tricarboxylic acid cycle and glyoxylate and dicarboxylate metabolism"
            ]);

        end

        tca = unique(rxn(mask));


        % Pentose phosphate pathway

        mask = ismember(subs, [
            "pentose phosphate pathway"
            "pentose phosphate shunt"
        ]);

        PPP = unique(rxn(mask));


        % Exchange and demand reactions

        mask = ismember(subs, [
            "exchange/demand reaction"
            "exchange/demand reactions"
            "exchange reactions"
            "exchange reaction"
            "demand reactions"
        ]);

        ex = unique(rxn(mask));


        % Pyruvate metabolism

        mask = matches(subs, "pyruvate metabolism");

        pyr = unique(rxn(mask));


        %% Identify nucleotide metabolism pathways

        % Purine metabolism
        % Include all purine-related subsystem categories.

        mask = contains(subs, "purine ");

        purine = unique(rxn(mask));


        % Pyrimidine metabolism
        % Include all pyrimidine-related subsystem categories.

        mask = contains(subs, "pyrimidine ");

        pyrimidine = unique(rxn(mask));


        % Nucleotide interconversion
        % Use nucleotide metabolism as a fallback when a dedicated
        % nucleotide interconversion subsystem is unavailable.

        mask = matches(subs, "nucleotide interconversion");

        if ~any(mask)
            mask = matches(subs, "nucleotide metabolism");
        end

        nuc = unique(rxn(mask));


        %% Identify amino acid metabolism pathways

        % Glutamate metabolism
        % Some reconstructions combine glutamate metabolism with
        % alanine and aspartate metabolism.

        mask = matches(subs, "glutamate metabolism");

        if ~any(mask)

            mask = ismember(subs, [
                "alanine, aspartate and glutamate metabolism"
                "alanine, aspartate, and glutamate metabolism"
                "glutamine and glutamate metabolism"
            ]);

        end

        glut = unique(rxn(mask));


        % Urea cycle

        mask = matches(subs, "urea cycle");

        ureaCycle = unique(rxn(mask));


        % Arginine and proline metabolism

        mask = ismember(subs, [
            "arginine and proline metabolism"
            "arginine metabolism"
            "proline metabolism"
        ]);

        proline = unique(rxn(mask));


        %% Identify lipid metabolism pathways

        % Account for additional fatty acid biosynthesis and oxidation
        % subcategories found in Human-GEM and HMR2-based models.
        %
        % These reconstructions may distinguish fatty acid pathways
        % according to chain length, saturation status or subcellular
        % localization.

        lipidSubsystems = [
            "fatty acid oxidation"
            "fatty acid synthesis"
            "fatty acid biosynthesis"
            "glycerophospholipid metabolism"
            "sphingolipid metabolism"
            "cholesterol metabolism"
        ];

        mask = ismember(subs, lipidSubsystems) ...
            | startsWith(subs, "fatty acid biosynthesis (") ...
            | startsWith(subs, "fatty acid oxidation (") ...
            | (startsWith(subs, "beta oxidation of ") ...
            & contains(subs, "fatty acid"));

        lipids = unique(rxn(mask));

    end


    %% Assemble outputs

    % Preserve the original output structure, pathway names and ordering
    % to maintain compatibility with downstream TackleMMe functions.

    idxPathways = {gly, tca, PPP, ex, pyr, purine, pyrimidine, ...
                   nuc, glut, ureaCycle, proline, lipids};

    namesPathways = ["Glycolysis/gluconeogenesis", ...
                     "Citric acid cycle", ...
                     "Pentose phosphate pathway", ...
                     "Exchange/demand reaction", ...
                     "Pyruvate metabolism", ...
                     "Purine metabolism", ...
                     "Pyrimidine metabolism", ...
                     "Nucleotide interconversion", ...
                     "Glutamate metabolism", ...
                     "Urea cycle", ...
                     "Arginine and proline metabolism", ...
                     "Lipid metabolism"];

end