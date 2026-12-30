param([string]$dir)
Add-Type -AssemblyName System.Runtime.WindowsRuntime
[void][Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]
[void][Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]
[void][Windows.Graphics.Imaging.BitmapDecoder,Windows.Graphics,ContentType=WindowsRuntime]
$as=([System.WindowsRuntimeSystemExtensions].GetMethods()|?{$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'})[0]
function Wait-Op($op,$t){$k=$as.MakeGenericMethod($t).Invoke($null,@($op));$k.Wait();$k.Result}
$eng=[Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
New-Item -ItemType Directory -Force "$dir\win"|Out-Null
foreach($f in Get-ChildItem "$dir\*.jpg"){
 $s=Wait-Op ([Windows.Storage.StorageFile]::GetFileFromPathAsync($f.FullName)) ([Windows.Storage.StorageFile])
 $st=Wait-Op ($s.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
 $d=Wait-Op ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($st)) ([Windows.Graphics.Imaging.BitmapDecoder])
 $b=Wait-Op ($d.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
 $r=Wait-Op ($eng.RecognizeAsync($b)) ([Windows.Media.Ocr.OcrResult])
 $lines=@(foreach($l in $r.Lines){
  $w=@($l.Words); $x1=($w|%{$_.BoundingRect.X}|measure -Min).Minimum; $y1=($w|%{$_.BoundingRect.Y}|measure -Min).Minimum
  $x2=($w|%{$_.BoundingRect.X+$_.BoundingRect.Width}|measure -Max).Maximum; $y2=($w|%{$_.BoundingRect.Y+$_.BoundingRect.Height}|measure -Max).Maximum
  $sl=0.0; if($w.Count -gt 3){$a=$w[0].BoundingRect;$z=$w[-1].BoundingRect;$sl=(($z.Y+$z.Height/2)-($a.Y+$a.Height/2))/(($z.X)-($a.X)+1)}
  @{t=$l.Text;b=@($x1,$y1,$x2,$y2);s=$sl}})
 $j=ConvertTo-Json -Depth 6 -Compress @(,@{lines=$lines})
 [IO.File]::WriteAllText("$dir\win\$($f.BaseName).json",$j,(New-Object Text.UTF8Encoding $false))
}
