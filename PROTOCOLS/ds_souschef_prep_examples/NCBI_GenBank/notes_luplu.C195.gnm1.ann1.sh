# Objective: prepare assembly for Data Store. File-prep started 2026-06-29
# run on ceres.scinet.usda.gov
# W.Huang

# See the document here for detailed (general) instructions:
#   https://github.com/legumeinfo/datastore-specifications/tree/main/PROTOCOLS

# Data from https://www.ncbi.nlm.nih.gov/datasets/genome/GCA_964186695.1/
#RefSeq assembly  GCA_964186695.1, assembly JIC_Psat_v1.3

cat << DONT_RUN_ME
This file contains notes for creating genome and annotation collections for the Data Store. Read them critically,
revise for your particular job, and copy-paste in an interactive terminal session. The file has a suffix ".sh"
only to get syntax highlighting in an editor (e.g. vim). It should not be executied as a shell script.
DONT_RUN_ME
echo; exit 1;

<< REFERENCE
Martinez-Hernandez JE, Salvo-Garrido H, Levicoy D, Caligari PDS, Rupayán A, Moyano T, Carrasco M, Hernandez S, Armijo-Godoy G, Westermeyer F, Larama G. Genomic structure of yellow lupin (Lupinus luteus): genome organization, evolution, gene family expansion, metabolites and protein synthesis. BMC Genomics. 2025 May 14;26(1):477. doi: 10.1186/s12864-025-11678-8. PMID: 40369454; PMCID: PMC12076967.
REFERENCE

# NOTE: utility scripts are at /project/legume_project/datastore/datastore-specifications/scripts/
# If not added already to the PATH, do:
    PATH=/project/legume_project/datastore/datastore-specifications/scripts:$PATH 

# Variables for this job
  PRIVATE=/project/legume_project/datastore/private  # Set this to the Data Store private root directory, i.e. ...data/private
  ACCN=GCA_964019355.1
  STRAIN=C195
  GENUS=Lupinus
  SP=luteus
  GENSP=Luplu
  GNM=gnm1
  ANN=ann1  
  GENOME=GCA_964019355.1_C195_Genome_genomic.fna
  CONFIGDIR=/project/legume_project/datastore/datastore-specifications/scripts/ds_souschef_configs
  FROM=$ACCN
  TO=derived

# NOTE: Get the keys with register_key.pl below !
  GKEY=280X 
  AKEY=2W7F

# Register new keys at peanutbase-stage:/project/legume_project/datastore/datastore-registry
# NOTE: Remember to fetch and pull before generating new keys.
  cd /project/legume_project/datastore/datastore-registry
  ./register_key.pl -v "$GENUS $SP genomes $STRAIN.$GNM"
  ./register_key.pl -v "$GENUS $SP annotations $STRAIN.$GNM.$ANN"
# NOTE: Remember to add, commit, and push the updated ds_registry.tsv  

# Make and cd into a work directory
  mkdir -p $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN
  cd $PRIVTE/$GENUS/$SP/$STRAIN.$GNM.$ANN

# Get the genome assembly and annotations
  curl -O https://api.ncbi.nlm.nih.gov/datasets/v2/genome/accession/GCA_002914805.1/download?include_annotation_type=GENOME_FASTA&include_annotation_type=GENOME_GFF&include_annotation_type=RNA_FASTA&include_annotation_type=CDS_FASTA&include_annotation_type=PROT_FASTA&include_annotation_type=SEQUENCE_REPORT&hydrated=FULLY_HYDRATED

# Uncompress and move files into an easily accessible "from" directory
  unzip download
  mv ncbi_dataset/data/* .
  mv assembly_data_report.jsonl dataset_catalog.json GC*/
  rm -rf ncbi_dataset/ download

# Prepare the data here:
  cd $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN

# Make a directory for derived files if needed
  mkdir -p $TO $FROM

# Check the files.
# The assembly has the sequence wrapped lines with a width of 80 to permit subsequent indexing.

# Swap the chromosome/seq IDs and the ACCN IDs in the assembly,
# to get a defline like this:
#   >Chr1 GWHCAYC00000001 Complete=T Crcular=F OriSeqID=Gm01 Len=59641292

  cat $FROM/$GENOME |
	  perl -pe 's/^>(\S+)\s+.+YL-(\d+),.+/>Chr$2 $1/; s/^>(\S+)\s+.+contig: (scaffold-\d+),.+/>$2 $1/' > $TO/$ACCN.modID.genome.fasta 
    
# Also in the molecule IDs in the gff. 
  grep ">"  $FROM/$GENOME |
    perl -pe 's/^>(\S+)\s+.+YL-(\d+),.+/$1 Chr$2/; s/^>(\S+)\s+.+contig: (scaffold-\d+),.+/$1 $2/' > $TO/$ACCN.initial_seqid_map.tsv

## genomic.gff has duplicated lines for type "exon"
# process
cat $FROM/genomic.gff |perl -pe 's/.+ID=id.+\n//' >$FROM/genomic.mod.gff 
# Simplify the GFF and replace GenBank's locus IDs with the base of the mRNA IDs.
# Also remove MT and Pltd records (which lack strand information so cause errors with gffread)
# NOTE: This step takes LONG time (perhaps 6-8 hours), so run it with nohup and in the background.

  cd $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN

  hash_into_gff_id.pl -gff $FROM/genomic.mod.gff -seqid_map $TO/$ACCN.initial_seqid_map.tsv |
    simplify_genbank_gff.sh | awk '$1!~/Pltd/ && $1!~/^MT/' > tmp.modID.simplified.gff 

# modified rename_gff_mRNA_IDs.pl to rename_gff_mRNA_IDs.modified.pl to be suitable for this gff and copy to the local directory

  nohup cat tmp.modID.simplified.gff |
    ./rename_gff_mRNA_IDs.modified.pl -x "lnc_RNA,pseudogene,region,tRNA,snoRNA,snRNA,rRNA" -out tmp.modID.simplified.renamed.gff \
      -rest tmp.modID.simplified.renamed.noncoding.gff 2> nohup_rename.errout 1> nohup_rename.out &
  wait

# Sort GFF 
  cat tmp.modID.simplified.renamed.gff | awk '$1!~/MT/ && $1!~/Pltd/' | sort_gff.pl > $TO/$ACCN.modID.genes_exons.gff3
  cat tmp.modID.simplified.renamed.noncoding.gff | awk '$1!~/MT/ && $1!~/Pltd/' | sort_gff.pl > $TO/$ACCN.modID.noncoding.gff3


# Remaining work in the work directory is in the "$TO" subdirectory
  cd $TO  
# to use gffread
ml miniconda
source activate /project/legume_project/datastore/conda-envs/ds-curate

# Extract CDS, mRNA, and protein sequence. 
  gffread -g $ACCN.modID.genome.fasta \
          -w $ACCN.modID.transcripts.fna -x $ACCN.modID.CDS.fna -y $ACCN.modID.protein.faa \
             $ACCN.modID.genes_exons.gff3

# Derive bed file
  cat $ACCN.modID.genes_exons.gff3 | gff_to_bed7_mRNA.awk | sort -k1,1 -k2n,2n > $ACCN.modID.bed

# Derive primary/longest CDS, transcript, and protein sequences
  cat $ACCN.modID.transcripts.fna | longest_variant_from_fasta.sh > $ACCN.modID.transcripts_primary.fna &
  cat $ACCN.modID.CDS.fna | longest_variant_from_fasta.sh > $ACCN.modID.CDS_primary.fna &
  cat $ACCN.modID.protein.faa | longest_variant_from_fasta.sh > $ACCN.modID.protein_primary.faa &
  wait

# Compress the files
  for file in *gff3 *f?a *bed *.fasta; do 
    bgzip -l9 $file &
  done 
  wait

  rm *fai

# cd back to the main work directory
  cd $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN

# Prepare the config for ds_souschef, in the datastore-specifications/scripts/ds_souschef_configs directory
  vim $CONFIGDIR/$GENSP.$STRAIN.$GNM.$ANN.yml

# Run ds_souschef.pl with the config above
  ds_souschef.pl -config $CONFIGDIR/$GENSP.$STRAIN.$GNM.$ANN.yml

# NOTE: Check the results for sanity.
# The fasta files (cds, transcript, protein) should all have prefixes (gensp.genotype.gnm#.ann#.)
  cd $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN

  echo "Testing for hashing correctness. Counts of UNDEFINED should be 0 in all files."
  grep -c UNDEFINED annotations/$STRAIN.$GNM.$ANN.$AKEY/*

# In the working directory, validate the READMEs and correct (upstream, in the ds_souschef yml) if necessary
# The UnicodeDecodeError means your YAML file contains non-UTF-8 characters,
#to fix use:
iconv -f ISO-8859-1 -t UTF-8 genomes/C195.gnm1.280X/README.C195.gnm1.280X.yml > genomes/C195.gnm1.280X/README.C195.gnm1.280X_fixed.yml
mv README.C195.gnm1.280X_fixed.yml README.C195.gnm1.280X.yml
iconv -f ISO-8859-1 -t UTF-8 annotations/C195.gnm1.ann1.2W7F/README.C195.gnm1.ann1.2W7F.yml >annotations/C195.gnm1.ann1.2W7F/README.C195.gnm1.ann1.2W7F_fixed.yml
mv README.C195.gnm1.ann1.2W7F_fixed.yml README.C195.gnm1.ann1.2W7F.yml

  validate.sh readme annotations/$STRAIN.$GNM.$ANN.$AKEY/README*
  validate.sh readme genomes/$STRAIN.$GNM.$GKEY/README*

# Compress and index
  compress_and_index.sh annotations/$STRAIN.$GNM.$ANN.$AKEY
  compress_and_index.sh genomes/$STRAIN.$GNM.$GKEY

# Calculate md5sum
  mdsum-folder.bash annotations/$STRAIN.$GNM.$ANN.$AKEY
  mdsum-folder.bash genomes/$STRAIN.$GNM.$GKEY

# Move to annex, for next steps by Andrew (AHRD and BUSCO)
  mkdir -p /project/legume_project/datastore/annex/$GENUS/$SP/annotations/
  mkdir -p /project/legume_project/datastore/annex/$GENUS/$SP/genomes/

  mv annotations/$STRAIN.$GNM.$ANN.$AKEY /project/legume_project/datastore/annex/$GENUS/$SP/annotations/
  mv genomes/$STRAIN.$GNM.$GKEY /project/legume_project/datastore/annex/$GENUS/$SP/genomes/

# Push the ds_souschef config to GitHub


