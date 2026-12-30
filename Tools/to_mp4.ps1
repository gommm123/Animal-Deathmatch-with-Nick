# Turns an AVI into an MP4 beside it with the encoder that is part of Windows, then deletes the AVI.
param([string]$Avi)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Runtime.WindowsRuntime
$null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
$null = [Windows.Media.Transcoding.MediaTranscoder, Windows.Media, ContentType = WindowsRuntime]
$null = [Windows.Media.MediaProperties.MediaEncodingProfile, Windows.Media, ContentType = WindowsRuntime]
$ext = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 }
$ofResult = $ext | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
$withProgress = $ext | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncActionWithProgress`1' } | Select-Object -First 1
function Wait-Result($op, $type) { $t = $ofResult.MakeGenericMethod($type).Invoke($null, @($op)); $t.Wait(); $t.Result }
$path = (Resolve-Path $Avi).Path
$folder = Wait-Result ([Windows.Storage.StorageFolder, Windows.Storage, ContentType = WindowsRuntime]::GetFolderFromPathAsync((Split-Path $path))) ([Windows.Storage.StorageFolder])
$in = Wait-Result ([Windows.Storage.StorageFile]::GetFileFromPathAsync($path)) ([Windows.Storage.StorageFile])
$out = Wait-Result ($folder.CreateFileAsync([IO.Path]::GetFileNameWithoutExtension($path) + '.mp4', [Windows.Storage.CreationCollisionOption]::ReplaceExisting)) ([Windows.Storage.StorageFile])
$how = [Windows.Media.MediaProperties.MediaEncodingProfile]::CreateMp4([Windows.Media.MediaProperties.VideoEncodingQuality]::HD720p)
$how.Video.Bitrate = 9000000
$how.Video.FrameRate.Numerator = 30; $how.Video.FrameRate.Denominator = 1
$coder = New-Object Windows.Media.Transcoding.MediaTranscoder
$job = Wait-Result ($coder.PrepareFileTranscodeAsync($in, $out, $how)) ([Windows.Media.Transcoding.PrepareTranscodeResult])
if (-not $job.CanTranscode) { Write-Output "cannot convert: $($job.FailureReason); the AVI is kept"; exit 1 }
$withProgress.MakeGenericMethod([double]).Invoke($null, @($job.TranscodeAsync())).Wait()
Remove-Item -LiteralPath $path
Write-Output "made $($out.Path)"
