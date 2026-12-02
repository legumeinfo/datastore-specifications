#!/usr/bin/env bash
# helper functions; meant to be sourced, not executed.

# Rename chromosomes in a FASTA: reads $1, writes to stdout
# Usage: transform_genome < $genome_orig > $WORK_DIR/$TO/$STRAIN.fasta
transform_genome() {
  #local in_fa=$1
  # Change chromosome names from A01..A10,B01..B10 to Chr01..Chr20
  sed -e 's/^>A/>Chr/' | sed -e 's/^>B0/>Chr1/' | sed 's/>B10/>Chr20/'
}

# Modify a GFF: filter and/or rewrite. Reads stdin, writes stdout
# Usage: transform_gff < $annot_orig > $WORK_DIR/$TO/$STRAIN.mod.gff3
transform_gff() {
  #local in_fa=$1
  simplify_genbank_gff.sh | 
    perl -ne '
      @line= split("\t", $_);
      if ($line[2] =~ /mRNA/) {
        $line[8] =~ s/ID=(.+)\.mRNA;(Parent=.+);Name=.+/ID=$1.1;$2;Name=$1.1/;
        $new_line_m=join("\t",  @line);
        print "$new_line_m"
      }
      elsif ($line[2] =~ /exon/ && $line[1] =~ /./) {
        $line[8] =~ s/ID=exon-(.+)\.mRNA\.(.+);Parent=.+/ID=$1.1.$2;Parent=$1.1;Name=$1.1.$2/;
        $new_line_e1=join("\t",  @line);
        print "$new_line_e1"
      }
      elsif ($line[2] =~ /CDS/ && $line[1] =~ /./) {
        $line[8] =~ s/ID=(cds)\.(.+)\.mRNA-(.+);Parent=.+/ID=$2.1.$1$3;Parent=$2.1;Name=$2.1.$1$3/;
        $new_line_d1=join("\t",  @line);
        print "$new_line_d1"
      }
      elsif ($line[2] =~ /UTR/) {
        $line[8] =~ s/ID=(.+)\.mRNA\.(.+);Parent=.+/ID=$1.1.$2;Parent=$1.1;Name=$1.1.$2/;
        $new_line_u=join("\t",  @line);
        print "$new_line_u"
      }
      else {
        $new_line =join("\t",  @line);
        print "$new_line"
      }' |
    perl -pe 's/exon-//gc; s/\.mRNA/.1/; s/\.(cds\d+)-1/.1.$1/g' |
      sed -e 's/^A/Chr/' | sed -e 's/^B0/Chr1/' | sed 's/B10/Chr20/' |
    sort_gff.pl
}

# Return nonzero on failure so the caller can react
require_file() {
  [[ -r $1 ]] || { echo "error: cannot read $1" >&2; return 1; }
}

