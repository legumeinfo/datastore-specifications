#!/usr/bin/env bash

set -o errexit -o errtrace -o nounset -o pipefail -o posix

trap 'echo ${0##*/}:${LINENO} ERROR executing command: ${BASH_COMMAND}' ERR

# to help assign a heredoc value to a variable. The internal line return is intentional.
define(){ o=; while IFS=$'\n' read -r a; do o="$o$a"'
'; done; eval "$1=\$o"; }

define HELP_DOC <<'EOS'
NAME
  ds_exec_chef.sh  -- Coordinate the preparation of genomic data collections for the 
    SoyBase/LegumeInfo/PeanutBase datastore. The script takes variables from a yaml-format config file, 
    and calls the script ds_souschef.pl to parepare a set of files in two collections of genomic data:
    one collection of gene annotations (sequence files and GFF-format coordinates and information) 
    and associated metadata, and another collection containing a genome assembly and associated metadata.

SYNOPSIS
  ds_exec_chef.sh -c CONFIG -g GENOME -a ANNOT

  Required:
           -c  - path to the ds_souschef config file, in yaml format
           -g  - name of the original genome file (uncompressed)
           -a  - name of the original annotation/gff file (uncompressed)
  Options: -h  - help

AUTHOR
    Steven Cannon <steven.cannon@usda.gov>
EOS

#echo "THIS SCRIPT IS A WORK IN PROGRESS. IT IS NOT YET READY FOR PRODUCTION!" && exit 1

if [ "$#" -eq 0 ]; then
  echo >&2 "$HELP_DOC" && exit 0;
fi

# Command-line interpreter
config="null"
genome_orig="null"
annot_orig="null"
xform_helper="ds_souschef_helpers/identity.sh"

while getopts "c:a:g:x:h" opt
do
  case $opt in
    c) config=$OPTARG; echo "config: $config" ;;
    g) genome_orig=$OPTARG; echo "genome_orig: $genome_orig" ;;
    a) annot_orig=$OPTARG; echo "annot_orig: $annot_orig" ;;
    x) xform_helper=$OPTARG; echo "xform_helper: $xform_helper" ;;
    h) echo >&2 "$HELP_DOC" && exit 0 ;;
    *) echo >&2 echo "$HELP_DOC" && exit 1 ;;
  esac
done

if [[ "$config" == "null" ]]; then
  printf "\nPlease provide the path to the config file\n" >&2
  exit 1;
fi

if [[ "$genome_orig" == "null" ]]; then
  printf "\nPlease provide the name of the original genome assembly, in the directory \"original\"\n" >&2
  exit 1;
fi

if [[ "$annot_orig" == "null" ]]; then
  printf "\nPlease provide the name of the original annotation file, in the directory \"original\"\n" >&2
  exit 1;
fi

# Locate the helper relative to this script, not the current directory
script_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)

if [[ -f "$xform_helper" ]]; then
  source "$script_dir/$xform_helper"
else
  printf "\nThe provided file with helper functions doesn't exist. The provided path was: \"$xform_helper\"\n" >&2
  exit 1;
fi

cat_or_zcat() {
  case ${1} in
    *.gz) gzip -dc "$@" ;;
       *) cat "$@" ;;
  esac
}

# Add shell variables from config file, using yq to read yaml file
yaml_vars=$(yq -o=shell "${config}")

source <(printf '%s\n' "$yaml_vars")

# Extract the variable names and print their values using indirect expansion
while IFS='=' read -r var_name _; do
  # Skip empty lines or comments 
  [[ -z "$var_name" || "$var_name" == \#* ]] && continue

  # ${!var_name} dynamically retrieve the value of the variable named in $var_name
  # Skip the from_to-* mappings for now
#  printf '%s=%s\n' "$var_name" "${!var_name}" 
done <<< "$yaml_vars"


# Variables for this job
# Standard paths
PRIVATE="/project/legume_project/datastore/private" # Set this to the Data Store private root directory, i.e. ...data/private
FROM="original"
TO="derived"

# From the ds_souschef_config
WORK_DIR="$directories_work_dir"
STRAIN="$collection_info_coll_genotype"
GENUS="$collection_info_genus"
SP="$collection_info_species"
GENSP=$collection_info_scientific_name_abbrev
GNM="$collection_info_gnm_ver"
ANN="$collection_info_ann_ver"
GENOME="$prefixes_from_genome_prefix"
ANNOTATION="$prefixes_from_annot_prefix"
GKEY="$collection_info_genome_key"
AKEY="$collection_info_annot_key"


#ANN_TRANSFORM="$X"
#GNM_TRANSFORM="$Y"

echo "Keys: $GKEY $AKEY"
# $PAN_GROUP
echo "Work path: $WORK_DIR"

# Make and cd into a work directory
mkdir -p $WORK_DIR
mkdir -p $FROM $TO

echo "PWD: $PWD"

# Check for the existence of the genome and annotation files
if [[ -f "$genome_orig" ]]; then
  echo "The genome file $genome_orig exists and will be processed."
else 
  echo "The expected genome file does not exist at $genome_orig"
fi

if [[ -f "$annot_orig" ]]; then
  echo "The genome file $annot_orig exists and will be processed."
else 
  echo "The expected genome file does not exist at $annot_orig"
fi


# Copy the fasta file to the derived directory, transforming it if necessary with the helper function
require_file $genome_orig
transform_genome < $genome_orig > $WORK_DIR/$TO/$STRAIN.fasta

# Copy the GFF to the derived directory, transforming it if necessary with the helper function
transform_gff < $annot_orig > $WORK_DIR/$TO/$STRAIN.mod.gff3

# Use gffread to derive protein, CDS, and transcript files; then separate GFF into coding and noncoding
# based on list of protein-coding genes.
  
gffread -g $WORK_DIR/$TO/$STRAIN.fasta \
        -w $WORK_DIR/$TO/$STRAIN.transcript.fna \
        -x $WORK_DIR/$TO/$STRAIN.CDS.fna \
        -y $WORK_DIR/$TO/$STRAIN.protein.faa \
           $WORK_DIR/$TO/$STRAIN.mod.gff3

# Derive bed file
cat $WORK_DIR/$TO/$STRAIN.mod.gff3 | gff_to_bed7_mRNA.awk | sort -k1,1 -k2n,2n > $WORK_DIR/$TO/$STRAIN.mod.bed

# Derive primary/longest CDS, transcript, and protein sequences
cat $WORK_DIR/$TO/$STRAIN.CDS.fna | longest_variant_from_fasta.sh > $WORK_DIR/$TO/$STRAIN.CDS_primary.fna
cat $WORK_DIR/$TO/$STRAIN.protein.faa | longest_variant_from_fasta.sh > $WORK_DIR/$TO/$STRAIN.protein_primary.faa
cat $WORK_DIR/$TO/$STRAIN.transcript.fna | longest_variant_from_fasta.sh > $WORK_DIR/$TO/$STRAIN.transcript_primary.fna

# Compress the files

for file in $WORK_DIR/$TO/*gff3 $WORK_DIR/$TO/*f?a $WORK_DIR/$TO/*bed $WORK_DIR/$TO/*fasta; do
  bgzip -l9 $file &
done
wait

rm $WORK_DIR/$TO/*fai

# Split gff into coding and noncoding genes

# Run ds_souschef.pl with the config above
ds_souschef.pl -config "$script_dir/$config"


