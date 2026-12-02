
  cat $FROM/$STRAIN.gff3 |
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
    sort_gff.pl > $TO/tmp.mod.gff3

