# Objective: prepare assembly for Data Store. File-prep started 2026-07-02
# run on ceres.scinet.usda.gov
# W.Huang

# See the document here for detailed (general) instructions:
#   https://github.com/legumeinfo/datastore-specifications/tree/main/PROTOCOLS

# Data from https://data.4tu.nl/datasets/1ba67d64-ddee-4925-8faa-f084c78a3419


cat << DONT_RUN_ME
This file contains notes for creating genome and annotation collections for the Data Store. Read them critically,
revise for your particular job, and copy-paste in an interactive terminal session. The file has a suffix ".sh"
only to get syntax highlighting in an editor (e.g. vim). It should not be executied as a shell script.
DONT_RUN_ME
echo; exit 1;

<< REFERENCE
Revisiting the genome assembly of Lupinus species reveals differential diploidization after a shared whole-genome duplication. Liying Yang, Yanju Shuai, Weiran Li, Junping Gao, Jianduo Zhang, Haomin Lyu, Songyi Ji, Mingli Chen; G3 Genes|Genomes|Genetics, jkag171, https://doi.org/10.1093/g3journal/jkag171
REFERENCE

# NOTE: utility scripts are at /project/legume_project/datastore/datastore-specifications/scripts/
# If not added already to the PATH, do:
    PATH=/project/legume_project/datastore/datastore-specifications/scripts:$PATH 

# Variables for this job
  PRIVATE=/project/legume_project/datastore/private  # Set this to the Data Store private root directory, i.e. ...data/private
  STRAIN=98460
  GENUS=Lupinus
  SP=cosentinii
  GENSP=Lupco
  GNM=gnm2
  ANN=ann1  
  GENOME=LupinusCosentinii.genome.fa
  CONFIGDIR=/project/legume_project/datastore/datastore-specifications/scripts/ds_souschef_configs
  FROM=original
  TO=derived
# NOTE: Get the keys with register_key.pl below !
  GKEY=1N71
  AKEY=DSCY

# Register new keys at peanutbase-stage:/project/legume_project/datastore/datastore-registry
# NOTE: Remember to fetch and pull before generating new keys.
  cd /project/legume_project/datastore/datastore-registry
  ./register_key.pl -v "$GENUS $SP genomes $STRAIN.$GNM"
  ./register_key.pl -v "$GENUS $SP annotations $STRAIN.$GNM.$ANN"
# NOTE: Remember to add, commit, and push the updated ds_registry.tsv  

# Make and cd into a work directory
  mkdir -p $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN
  cd $PRIVTE/$GENUS/$SP/$STRAIN.$GNM.$ANN

#
mkdir -p $TO $FROM

# Get the genome assembly and annotations
#  download data from 
curl -O "https://doi.org/10.6084/m9.figshare.32032728"


# Uncompress and move files into an easily accessible "from" directory
  
mv * $FROM
# Prepare the data here:
  cd $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN


# Check the files.
# The assembly does not have  the sequence wrapped lines with a width of 80 to permit subsequent indexing.
module load miniconda 
source activate /project/legume_project/datastore/conda-envs/ds-curate
# These downloaded files look pretty standard; no need to keep separate sets in original/ and derived/

# Parent ID of exon/cds in gff do not match to their corresponding mRNA ID 
#use fix_gff.py script to fix the gff 

cd $FROM
python fix_gff.py #output LupinusCosentinii.final.corrected.gff

fix_cds.gff.py LupinusCosentinii.final.corrected.gff LupinusCosentinii.final.cds.corrected.gff
mv LupinusCosentinii.final.cds.corrected.gff derived/    

# use gffread

  gffread -g LupinusCosentinii.genome.fa \
      -w LupinusCosentinii.finaltranscript.fa \
      LupinusCosentinii.final.cds.corrected.gff

#
mv LupinusCosentinii.final.cds.corrected.gff ../$TO
mv LupinusCosentinii.finaltranscript.fa ../$TO
# change file 
cd $TO
perl -pi -e 's/ CDS.+//' LupinusCosentinii.finaltranscript.fa

cd $PRIVATE/$GENUS/$SP/$STRAIN.$GNM.$ANN

bash# 1. Load the pre-installed Miniconda module on Ceres
module load miniconda

# 2. Create a clean environment for AGAT using the Bioconda channel
conda create -n agat_env -c bioconda agat -y

# 3. Activate your new environment
source activate agat_env

# 4. Run your GFF correction script
# changed gene ID, so it is not ideal
agat_convert_sp_gxf2gxf.pl -g input.gff3 -o corrected.gff3


# Derive bed file
  cat $TO/LupinusCosentinii.final.corrected.gff | gff_to_bed7_mRNA.awk | sort -k1,1 -k2n,2n > LupinusCosentinii.final.bed

# Compress the files
  for file in *gff *f?a *bed *.fasta; do 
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


