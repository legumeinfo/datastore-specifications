#!/usr/bin/env bash
# functions meant to be sourced, not executed.

# identity function for genome file (make no changes)
# Usage: transform_genome < $genome_orig > $WORK_DIR/$TO/$STRAIN.fasta
transform_genome() {
  awk '{ print }' 
}

# identity function for gff file (make no changes)
# Usage: transform_gff < $annot_orig > $WORK_DIR/$TO/$STRAIN.mod.gff3
transform_gff() {
  awk '{ print }'
}
