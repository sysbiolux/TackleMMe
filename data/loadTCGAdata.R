if (!require("BiocManager", quietly = TRUE))
  install.packages("BiocManager")

#BiocManager::install("TCGAbiolinks")

library(SummarizedExperiment)
library(tidyverse)
library(DESeq2)
library(TCGAbiolinks)

# getting clinical data for TCGA-BRCA cohort -------------------
project_name <- "TCGA-BRCA"
clinical_brca <- GDCquery_clinic(project_name)
table(clinical_brca$ajcc_pathologic_stage)

query <- GDCquery(
  project = "TCGA-BRCA",
  data.category = "Clinical",
  data.type = "Clinical Supplement",
  data.format = "BCR Biotab"
)

GDCdownload(query)
clinical_data <- GDCprepare(query)
brca_patient <- clinical_data$clinical_patient_brca

# Extract receptor-related variables
receptor_data <- brca_patient[, c(
  "bcr_patient_barcode",
  "er_status_by_ihc",
  "pr_status_by_ihc",
  "her2_status_by_ihc"
)]


# get gene expression data -----------

# build a query to get gene expression data for entire cohort
query_brca_all = GDCquery(
  project = project_name,
  data.category = "Transcriptome Profiling", # parameter enforced by GDCquery
  experimental.strategy = "RNA-Seq",
  workflow.type = "STAR - Counts",
  data.type = "Gene Expression Quantification",
  sample.type = c("Primary Tumor", "Solid Tissue Normal"),
  access = "open",
  data.format = "TSV")

output_brca <- getResults(query_brca_all)

# download data
GDCdownload(query_brca_all)
# get counts
tcga_brca_data <- GDCprepare(query_brca_all, summarizedExperiment = TRUE)
brca_matrix <- assay(tcga_brca_data, "fpkm_unstrand")

# extract gene and sample metadata from summarizedExperiment object
gene_metadata <- as.data.frame(rowData(tcga_brca_data))
coldata <- as.data.frame(colData(tcga_brca_data))

# remove list columns
coldata_clean <- coldata[, !sapply(coldata, is.list)]

write.csv(brca_matrix, "tcga_brca_fpkm_matrix.csv", row.names = TRUE)
write.csv(coldata_clean, "tcga_brca_fpkm_samples_metadata.csv", row.names = TRUE)
write.csv(gene_metadata, "tcga_brca_fpkm_gene_metadata.csv", row.names = TRUE)

brca_patient_receptor <- merge(receptor_data,coldata, by.x = "bcr_patient_barcode", by.y = "patient")

idx_basal_tnbc <- which(brca_patient_receptor$er_status_by_ihc == "Negative" & brca_patient_receptor$pr_status_by_ihc == "Negative" & brca_patient_receptor$her2_status_by_ihc == "Negative" & brca_patient_receptor$sample_type != "Solid Tissue Normal" & brca_patient_receptor$paper_BRCA_Subtype_PAM50 == "Basal" )
idx_basal_all <- which(brca_patient_receptor$sample_type != "Solid Tissue Normal" & brca_patient_receptor$paper_BRCA_Subtype_PAM50 == "Basal" )

print("Ratio of TNBC samples in the Basal subypte:")
length(idx_basal_tnbc)/length(idx_basal_all)





