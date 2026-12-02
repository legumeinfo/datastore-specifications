#!/usr/bin/env bash
# helper functions; meant to be sourced, not executed.

# identity function for genome file (make no changes)
# Usage: transform_genome < $genome_orig > $WORK_DIR/$TO/$STRAIN.fasta
transform_genome() {
  awk '{ print }'
}

# Modify a GFF: filter and/or rewrite. Reads stdin, writes stdout
# Usage: transform_gff < $annot_orig > $WORK_DIR/$TO/$STRAIN.mod.gff3
transform_gff() {
  perl -pe 's/(.+Name=.+);exon_num.+/$1/; s/^###\r?\n//' | sort_gff.pl
}

# Return nonzero on failure so the caller can react
require_file() {
  [[ -r $1 ]] || { echo "error: cannot read $1" >&2; return 1; }
}


