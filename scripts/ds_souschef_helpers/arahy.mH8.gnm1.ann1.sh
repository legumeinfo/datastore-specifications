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
  perl -ne '
      @line= split("\t", $_);
      if ($line[2] =~ /gene/) {
        $line[8] =~ s/ID=(.+);/ID=$1;Name=$1/;
        $new_line_g=join("\t",  @line);
        print "$new_line_g"
      }
      elsif ($line[2] =~ /mRNA/) {
        $line[8] =~ s/ID=(.+);(Parent=.+);Function.+/ID=$1;$2;Name=$1/;
        $new_line_m=join("\t",  @line);
        print "$new_line_m"
      }
      else {
        $line[8] =~ s/ID=.+\.(\S+);Parent=(.+);/ID=$2.$1;Parent=$2;Name=$2.$1/;
        $new_line=join("\t",  @line);
        print "$new_line"}' |
    sort_gff.pl
}

# Return nonzero on failure so the caller can react
require_file() {
  [[ -r $1 ]] || { echo "error: cannot read $1" >&2; return 1; }
}

