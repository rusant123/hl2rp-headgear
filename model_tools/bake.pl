use strict; use warnings;
my ($name,$dump,$outdir,$mdlpath)=@ARGV;
sub slurp{open my $f,'<:raw',$_[0] or die $_[0];local $/;<$f>}
sub spew{open my $f,'>:raw',$_[0] or die $_[0];print $f $_[1];close $f}
my $M=slurp("$name.mdl");my $V=slurp("$name.vvd");my $T=slurp("$name.dx90.vtx");
sub gi{unpack 'l',substr(${$_[0]},$_[1],4)} sub pi{substr(${$_[0]},$_[1],4)=pack 'l',$_[2]}
sub gz{unpack 'Z*',substr(${$_[0]},$_[1],256)}
sub al{${$_[0]}.="\0" x (-length(${$_[0]}) % ($_[1]||4))}
# --- дамп
my(%X,@part,@S,$cur);my %drop=map{$_=>1}qw(sp_hero_ghost_nightwar_mask head_hero_ghost head_shared_eyelashes head_admiral_eye_r head_admiral_eye_l);
my %nvg=map{$_=>1}qw(parts_nvg_mount_b offhand_vm_nvgquad_black offhand_vm_nvgquad_glass nvgquad_light_legal);
my %hel=map{$_=>1}qw(sp_hero_ghost_nightwar_helmet parts_headset_ghost_b buckle_master_urban usmc_headset domino_battery_pack helmet_strobe_01 seal_team_v3_nvg_battery_a seal_team_v3_helmet_strobe_a seal_team_v3_u_headset_black duct_tape_pieces_a);
open my $D,'<',$dump or die;my %seen;
while(<$D>){s/\s+$//;my @f=split / /;
 if($f[0] eq 'M'){my($m)=$f[2]=~m{([^/]+)$};my $k="$f[1]|$m";$seen{$k}++;
  my $want=($nvg{$m}||$hel{$m})&&!$drop{$m};
  # тело идёт в каждой выгрузке следом: берём только первый такой материал, а пряжку только у шлема
  $want=0 if $seen{$k}>1||($m eq 'buckle_master_urban'&&$f[1] ne 'Helmet');
  $cur=$want?{g=>$f[1],m=>$m,v=>[],nvg=>$nvg{$m}?1:0}:undef;push @part,$cur if $cur}
 elsif($f[0] eq 'X'){$X{$f[1]}=[@f[2..13]]}
 elsif($f[0] eq 'S'){push @{$S[$f[1] eq 'ring'?0:1]},[@f[3..11]]}
 elsif(($f[0] eq 'H'||$f[0] eq 'T')&&$cur){push @{$cur->{v}},[@f]}}
for(@part){my @a=(1e9,-1e9)x3;for my $v(@{$_->{v}}){for my $k(0..2){my $x=$v->[$k+1];$a[2*$k]=$x if $x<$a[2*$k];$a[2*$k+1]=$x if $x>$a[2*$k+1]}}printf "%-7s %-34s %6d %s [%s]\n",$_->{g},$_->{m},scalar @{$_->{v}},$_->{v}[0][0],join ' ',map{sprintf '%.1f',$_}@a}
# --- поза привязки головы
my($nb,$ob)=(gi(\$M,156),gi(\$M,160));my $hb;for(0..$nb-1){my $o=$ob+216*$_;$hb=$_ if gz(\$M,$o+gi(\$M,$o)) eq 'ValveBiped.Bip01_Head1'}die unless defined $hb;
my @p=unpack 'f12',substr($M,$ob+216*$hb+96,48);
my @B=($p[0],$p[4],$p[8],0,$p[1],$p[5],$p[9],0,$p[2],$p[6],$p[10],0);$B[3+4*$_]=-($B[4*$_]*$p[3]+$B[4*$_+1]*$p[7]+$B[4*$_+2]*$p[11]) for 0..2;
sub mp{my($m,$x,$y,$z,$w)=@_;map{$m->[4*$_]*$x+$m->[4*$_+1]*$y+$m->[4*$_+2]*$z+$w*$m->[4*$_+3]}0..2}
sub nz{my $l=sqrt($_[0]**2+$_[1]**2+$_[2]**2)||1;map{$_/$l}@_}
# --- сборка варианта: материал -> вершины/индексы
sub add{my($mesh,$p,$n,$t,$w,$u,$v)=@_;my $k=join ',',(map{sprintf '%.4f',$_}@$p),(map{sprintf '%.2f',$_}@$n),sprintf('%.5f,%.5f,%d',$u,$v,$w);
 my $i=$mesh->{h}{$k};if(!defined $i){$i=$mesh->{h}{$k}=scalar @{$mesh->{v}};push @{$mesh->{v}},[$p,$n,$t,$w,$u,$v]}push @{$mesh->{i}},$i}
sub variant{my($id,$low,$helmet)=@_;my(%m,@o);
 for my $q(@part){next if $ENV{STRAP}||(!$q->{nvg}&&!$helmet);
  my $mesh=$m{"$q->{g}$q->{m}"}||=do{my $x={m=>$q->{m},v=>[],i=>[],h=>{}};push @o,$x;$x};
  for my $v(@{$q->{v}}){my $x=$X{"$id${low}_".($v->[0] eq 'T'?'tube':'head')}or die $id;
   add($mesh,[mp(\@B,mp($x,@$v[1..3],1),1)],[nz(mp(\@B,mp($x,@$v[4..6],0),0))],[nz(mp(\@B,mp($x,@$v[7..9],0),0))],$v->[10],$v->[11],$v->[12])}}
 if(!$helmet){my $x={m=>'hg_strap',v=>[],i=>[],h=>{}};push @o,$x;
  for my $r(@S){for my $i(0..$#$r-1){my @c;for my $j($i,$i+1){my $s=$r->[$j];my @n=nz(mp(\@B,@$s[6..8],0));my @a=mp(\@B,@$s[0..2],1);my @b=mp(\@B,@$s[3..5],1);
     my @tt=nz(map{$r->[$i+1][$_]-$r->[$i][$_]}0..2);my @t=mp(\@B,@tt,0);push @c,[[@a],[@n],[@t],1,$j,1],[[@b],[@n],[@t],1,$j,0]}
    add($x,@{$c[$_]}) for 0,1,3,0,3,2}}}
 @o}
my @var=(['nvg_up.smd','nvg',0,0],['nvg_down.smd','nvg',1,0],['helmet_nvg_up.smd','nvg_helmet',0,1],['helmet_nvg_down.smd','nvg_helmet',1,1]);
# --- материалы
my($nt,$ot,$nr,$nf,$os,$nc,$oc)=map{gi(\$M,$_)}204,208,220,224,228,212,216;
my @cd=map{gz(\$M,gi(\$M,$oc+4*$_))}0..$nc-1;my @new;my %ti;
@var=grep{$_->[0]=~/$ENV{ONLY}/}@var if $ENV{ONLY};
my @built=map{[$_->[0],variant(@$_[1..3])]}@var;
for my $b(@built){for my $m(@$b[1..$#$b]){$ti{$m->{m}}//=do{push @new,$m->{m};$nt+$#new}}}
al(\$M,16);my $tb=length $M;my $tex='';
for my $i(0..$nt-1){my $o=$ot+64*$i;my $e=substr($M,$o,64);substr($e,0,4)=pack 'l',$o+gi(\$M,$o)-($tb+64*$i);$tex.=$e}
my $str='';my $sb=$tb+64*($nt+@new);
for my $i(0..$#new){my $e=substr($M,$ot,64);substr($e,0,4)=pack 'l',$sb+length($str)-($tb+64*($nt+$i));$tex.=$e;$str.="$new[$i]\0"}
$M.=$tex.$str;al(\$M);pi(\$M,204,$nt+@new);pi(\$M,208,$tb);
my $sk=length $M;for my $f(0..$nf-1){$M.=substr($M,$os+2*$nr*$f,2*$nr).pack('v*',map{$nt+$_}0..$#new)}al(\$M);pi(\$M,220,$nr+@new);pi(\$M,228,$sk);
my @cda=map{gi(\$M,$oc+4*$_)}0..$nc-1;for('models\\bread\\nwghost\\head\\','models\\bread\\nwghost\\body\\','models\\hgtest\\'){push @cda,length $M;$M.="$_\0"}al(\$M);my $co=length $M;$M.=pack 'l*',@cda;pi(\$M,212,scalar @cda);pi(\$M,216,$co);
# --- MDL: список моделей Headgear переносим в конец и дополняем
my($nbp,$obp)=(gi(\$M,232),gi(\$M,236));my $bp;for(0..$nbp-1){my $q=$obp+16*$_;$bp=$_ if gz(\$M,$q+gi(\$M,$q))=~/^headgear$/i}die 'no headgear' unless defined $bp;
my $q=$obp+16*$bp;my $n0=gi(\$M,$q+4);my $ma=$q+gi(\$M,$q+12);my $n1=$n0+@built;al(\$M,16);my $nm=length $M;$M.="\0" x (148*$n1);
my $tmpl;
for my $i(0..$n0-1){my($a,$b)=($ma+148*$i,$nm+148*$i);my $e=substr($M,$a,148);
 for(76,96,104){my $v=unpack 'l',substr($e,$_,4);substr($e,$_,4)=pack 'l',$v+$a-$b if $v}
 substr($M,$b,148)=$e;my $c=gi(\$M,$a+72);for my $j(0..$c-1){my $h=$a+gi(\$M,$a+76)+116*$j;$tmpl//=substr($M,$h,116);pi(\$M,$h+4,$b-$h)}}
my $vall=gi(\$V,16);my $vc=$vall;my($vo,$to)=(gi(\$V,56),gi(\$V,60));die 'fixups' if gi(\$V,48);die 'lods' if gi(\$V,12)!=1;
my $vd=substr($V,$vo,48*$vc);my $td=substr($V,$to,16*$vc);
my $mid=-1;for my $i(0..$nbp-1){my $x=$obp+16*$i;for my $k(0..gi(\$M,$x+4)-1){my $a=$x+gi(\$M,$x+12)+148*$k;for my $j(0..gi(\$M,$a+72)-1){my $d=gi(\$M,$a+gi(\$M,$a+76)+116*$j+32);$mid=$d if $d>$mid}}}print "last meshid $mid\n";
# вершины идут строго в порядке групп: новые встают перед следующей группой
my $cut=$vall;for my $i($bp+1..$nbp-1){my $x=$obp+16*$i;my $f=gi(\$M,$x+gi(\$M,$x+12)+84)/48;$cut=$f if $f<$cut}
my($vtail,$ttail)=(substr($vd,48*$cut),substr($td,16*$cut));$vd=substr($vd,0,48*$cut);$td=substr($td,0,16*$cut);$vc=$cut;
# --- VTX
my $tbp=gi(\$T,32)+8*$bp;my $tma=$tbp+gi(\$T,$tbp+4);die 'vtx' unless gi(\$T,$tbp)==$n0;al(\$T);my $tnm=length $T;$T.="\0" x (8*$n1);
for my $i(0..$n0-1){my $a=$tma+8*$i;substr($T,$tnm+8*$i,8)=pack 'll',gi(\$T,$a),gi(\$T,$a+4)+$a-($tnm+8*$i)}
for my $i(0..$#built){my($nm2,@me)=@{$built[$i]};my $b=$nm+148*($n0+$i);my $tot=0;$tot+=@{$_->{v}} for @me;
 al(\$M);my $mo=length $M;
 my $r=0;for my $m(@me){for(@{$m->{v}}){my $l=0;$l+=$_**2 for @{$_->[0]};$r=$l if $l>$r}}
 my $e=pack('a64 l f l l l l l',$nm2,0,sqrt $r,scalar @me,$mo-$b,$tot,48*$vc,16*$vc);$e.="\0" x (148-length $e);substr($M,$b,148)=$e;
 # vtx: модель -> lod -> сетки
 al(\$T);my $lod=length $T;substr($T,$tnm+8*($n0+$i),8)=pack 'll',1,$lod-($tnm+8*($n0+$i));$T.=pack('l l f',scalar @me,12,0);my $mh=length $T;$T.="\0" x (9*@me);al(\$T);
 my $off=0;
 for my $j(0..$#me){my $m=$me[$j];my @v=@{$m->{v}};my $c=@v;my $h=$mo+116*$j;my @ce=(0,0,0);for my $x(@v){$ce[$_]+=$x->[0][$_]/$c for 0..2}
  my $g=$tmpl;substr($g,0,16)=pack 'l4',$ti{$m->{m}}-$nt+$nr,$b-$h,$c,$off;substr($g,16,8)=pack 'll',0,0;substr($g,32,4)=pack "l",++$mid;substr($g,36,12)=pack 'f3',@ce;substr($g,52,32)=pack 'l8',($c)x8;$M.=$g;$off+=$c;
  for(@v){$vd.=pack 'f3 C4 f3 f3 f2',1,0,0,$hb,0,0,1,@{$_->[0]},@{$_->[1]},$_->[4],$_->[5];$td.=pack 'f4',@{$_->[2]},$_->[3]}
  my $ic=@{$m->{i}};my $sg=length $T;substr($T,$mh+9*$j,9)=pack 'l l C',1,$sg-($mh+9*$j),0;
  my $st=$sg+25;my $bs=$st+27;my $ve=$bs+8;my $in=$ve+9*$c;$in++ if $in%2;
  my $buf=pack('l6 C',$c,$ve-$sg,$ic,$in-$sg,1,$st-$sg,2).pack('l4 v C l l',$ic,0,$c,0,1,1,1,$bs-$st).pack('l l',0,$hb);
  $buf.=pack 'C4 v C3',0,1,2,1,$_,0,0,0 for 0..$c-1;$buf.="\0" x ($in-$sg-length $buf);$buf.=pack 'v*',@{$m->{i}};$T.=$buf;al(\$T);
 }
 $vc+=$tot;printf "%s: meshes %d verts %d\n",$nm2,scalar @me,$tot}
my $ins=$vc-$cut;for my $i($bp+1..$nbp-1){my $x=$obp+16*$i;for my $k(0..gi(\$M,$x+4)-1){my $a=$x+gi(\$M,$x+12)+148*$k;pi(\$M,$a+84,gi(\$M,$a+84)+48*$ins);pi(\$M,$a+88,gi(\$M,$a+88)+16*$ins)}}
$vd.=$vtail;$td.=$ttail;$vc=$vall+$ins;
pi(\$M,$q+4,$n1);pi(\$M,$q+12,$nm-$q);
for my $i($bp+1..$nbp-1){my $x=$obp+16*$i;my $y=$x-16;pi(\$M,$x+8,gi(\$M,$y+8)*gi(\$M,$y+4))}
pi(\$T,$tbp,$n1);pi(\$T,$tbp+4,$tnm-$tbp);
substr($M,12,64)=pack 'a64',$mdlpath;al(\$M);pi(\$M,76,length $M);
my $hd=substr($V,0,64);substr($hd,16,32)=pack 'l8',($vc)x8;my $pad=(-48*$vc)%16;substr($hd,60,4)=pack 'l',64+48*$vc+$pad;$V=$hd.$vd.("\0" x $pad).$td;
spew("$outdir/male_14.mdl",$M);spew("$outdir/male_14.vvd",$V);spew("$outdir/male_14.dx90.vtx",$T);spew("$outdir/male_14.phy",slurp("$name.phy"));
printf "total verts %d; mdl %d vvd %d vtx %d\n",$vc,length $M,length $V,length $T;
