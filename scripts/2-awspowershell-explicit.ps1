
<#!
.SYNOPSIS
  Explicit multipart upload using AWSPowerShell cmdlets.
#>
param(
  [Parameter(Mandatory=$true)] [string]$BucketName,
  [Parameter(Mandatory=$true)] [string]$ObjectKey,
  [Parameter(Mandatory=$true)] [string]$FilePath,
  [int]$PartSizeBytes = 64MB,
  [string]$Region = 'ap-southeast-2',
  [string]$ProfileName,
  [bool]$UseParallel = $true
)

if (-not (Test-Path -LiteralPath $FilePath)) { throw "File not found: $FilePath" }
if ($PartSizeBytes -lt 5MB) { throw "PartSizeBytes must be ≥ 5 MiB (except last)." }

$initParams = @{ BucketName=$BucketName; Key=$ObjectKey; Region=$Region; ContentType='application/octet-stream'; Metadata=@{ department='Finance'; 'financial-year'='2026'; confidentiality='Restricted' } }
if ($ProfileName) { $initParams.ProfileName = $ProfileName }
$initResp = Start-S3MultipartUpload @initParams
$uploadId = $initResp.UploadId
Write-Host "Initiated multipart upload. UploadId: $uploadId"

$partETags = New-Object System.Collections.Concurrent.ConcurrentDictionary[int,string]

$fileInfo = Get-Item -LiteralPath $FilePath
$fileSize = $fileInfo.Length
$partCount = [int][Math]::Ceiling($fileSize / $PartSizeBytes)
Write-Host "File size: $fileSize bytes; Part size: $PartSizeBytes bytes; Parts: $partCount"

$uploadPart = {
  param([int]$PartNumber, [long]$StartPos, [int]$PartLength, [string]$BucketName, [string]$ObjectKey, [string]$UploadId, [string]$Region, [string]$ProfileName, [string]$FilePath)
  try {
    $fs = [System.IO.File]::OpenRead($FilePath); $fs.Position = $StartPos
    $buffer = New-Object byte[] $PartLength
    $bytesRead = $fs.Read($buffer, 0, $PartLength)
    $fs.Dispose()
    if ($bytesRead -ne $PartLength) { throw "Expected $PartLength bytes; got $bytesRead (part $PartNumber)." }
    $ms = New-Object System.IO.MemoryStream
    $ms.Write($buffer,0,$bytesRead); $ms.Position=0

    $req = @{ BucketName=$BucketName; Key=$ObjectKey; UploadId=$UploadId; PartNumber=$PartNumber; InputStream=$ms; PartSize=$bytesRead; Region=$Region }
    if ($ProfileName) { $req.ProfileName = $ProfileName }

    $resp = Write-S3MultipartUploadPart @req
    $ms.Dispose()
    return @{ PartNumber=$PartNumber; ETag=$resp.ETag }
  }
  catch { throw "Part $PartNumber failed: $($_.Exception.Message)" }
}

$jobs = @()
for ($i=1; $i -le $partCount; $i++) {
  $start = ($i-1) * $PartSizeBytes
  $length = [int][Math]::Min($PartSizeBytes, ($fileSize - $start))
  if ($UseParallel) {
    $jobs += Start-Job -ScriptBlock $uploadPart -ArgumentList $i,$start,$length,$BucketName,$ObjectKey,$uploadId,$Region,$ProfileName,$FilePath
  } else {
    $r = & $uploadPart $i $start $length $BucketName $ObjectKey $uploadId $Region $ProfileName $FilePath
    $partETags[$r.PartNumber] = $r.ETag
    Write-Host "Uploaded part $($r.PartNumber); ETag: $($r.ETag)"
  }
}

if ($UseParallel) {
  Wait-Job -Job $jobs | Out-Null
  foreach ($j in $jobs) {
    if ($j.State -ne 'Completed') {
      Write-Warning 'A part job failed. Aborting multipart upload...'
      Abort-S3MultipartUpload -BucketName $BucketName -Key $ObjectKey -UploadId $uploadId -Region $Region -ErrorAction SilentlyContinue
      throw 'Aborted multipart upload due to job failure.'
    }
    $data = Receive-Job -Job $j -ErrorAction Stop
    $partETags[$data.PartNumber] = $data.ETag
    Write-Host "Uploaded part $($data.PartNumber); ETag: $($data.ETag)"
    Remove-Job $j
  }
}

try {
  $ordered = New-Object 'System.Collections.Generic.List[Amazon.S3.Model.PartETag]'
  $partETags.Keys | Sort-Object | ForEach-Object {
    $ordered.Add([Amazon.S3.Model.PartETag]::new($_, $partETags[$_]))
  }
  Complete-S3MultipartUpload -BucketName $BucketName -Key $ObjectKey -UploadId $uploadId -PartETag $ordered -Region $Region
  Write-Host '✅ Multipart upload completed.'
}
catch {
  Write-Warning 'Completion failed. Attempting to abort the multipart upload...'
  Abort-S3MultipartUpload -BucketName $BucketName -Key $ObjectKey -UploadId $uploadId -Region $Region -ErrorAction SilentlyContinue
  throw
}
