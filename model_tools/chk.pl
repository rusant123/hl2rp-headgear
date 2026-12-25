my($d,$n)=@ARGV;local $/;open F,'<:raw',"$d/male_14.mdl";$m=<F>;open F,'<:raw',"$d/male_14.vvd";$v=<F>;open F,'<:raw',"$d/male_14.dx90.vtx";$t=<F>;
sub A{unpack 'l',substr(${$_[0]},$_[1],4)}$q=A(\$m,236)+16*4;$p=A(\$t,32)+8*4;
for $i(5..A(\$m,$q+4)-1){$a=$q+A(\$m,$q+12)+148*$i;$x=$p+A(\$t,$p+4)+8*$i;$k=$x+A(\$t,$x+4);for $j(0..A(\$m,$a+72)-1){$h=$a+A(\$m,$a+76)+116*$j;$w=$k+A(\$t,$k+4)+9*$j;$g=$w+A(\$t,$w+4);
$f=A(\$m,$a+84)/48+A(\$m,$h+12);@ix=unpack 'v*',substr($t,$g+A(\$t,$g+12),2*A(\$t,$g+8));$max=0;for($z=0;$z<@ix;$z+=3){@P=map{my $o=unpack('v',substr($t,$g+A(\$t,$g+4)+9*$_+4,2));[unpack('f3',substr($v,64+48*($f+$o)+16,12))]}@ix[$z..$z+2];for([0,1],[1,2],[2,0]){my $l=0;for my $c(0..2){$l+=($P[$_->[0]][$c]-$P[$_->[1]][$c])**2}$max=$l if $l>$max}}
printf "m$i mesh$j id%d first%d tri%d maxedge %.2f\n",A(\$m,$h+32),$f,@ix/3,sqrt $max}}
