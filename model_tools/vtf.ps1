param($In,$Out)
Add-Type -AssemblyName System.Drawing
$src=[Drawing.Image]::FromFile($In);$n=64;$mips=@();for($s=$n;$s -ge 1;$s=[int][math]::Floor($s/2)){$b=New-Object Drawing.Bitmap $s,$s;$g=[Drawing.Graphics]::FromImage($b);$g.InterpolationMode='HighQualityBicubic';$g.DrawImage($src,0,0,$s,$s);$g.Dispose()
$d=New-Object byte[] ($s*$s*4);for($y=0;$y -lt $s;$y++){for($x=0;$x -lt $s;$x++){$c=$b.GetPixel($x,$y);$i=($y*$s+$x)*4;$d[$i]=$c.B;$d[$i+1]=$c.G;$d[$i+2]=$c.R;$d[$i+3]=255}};$mips+=,$d;if($s -eq 1){break}}
$ms=New-Object IO.MemoryStream;$w=New-Object IO.BinaryWriter $ms
$w.Write([byte[]](0x56,0x54,0x46,0));$w.Write([int]7);$w.Write([int]2);$w.Write([int]80);$w.Write([int16]$n);$w.Write([int16]$n);$w.Write([int]0);$w.Write([int16]1);$w.Write([int16]0);$w.Write([int]0)
$w.Write([single]0.3);$w.Write([single]0.3);$w.Write([single]0.3);$w.Write([int]0);$w.Write([single]1);$w.Write([int]12);$w.Write([byte]$mips.Count);$w.Write([int]-1);$w.Write([byte]0);$w.Write([byte]0);$w.Write([int16]1)
while($ms.Length -lt 80){$w.Write([byte]0)}
for($i=$mips.Count-1;$i -ge 0;$i--){$w.Write($mips[$i])}
[IO.File]::WriteAllBytes($Out,$ms.ToArray());"vtf $($ms.Length)"
