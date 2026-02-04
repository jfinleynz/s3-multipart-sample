
<#!
.SYNOPSIS
  Explicit multipart upload using AWS SDK for .NET types from PowerShell.
#>
param(
  [Parameter(Mandatory=$true)] [string]$BucketName,
  [Parameter(Mandatory=$true)] [string]$ObjectKey,
  [Parameter(Mandatory=$true)] [string]$FilePath,
  [int]$PartSizeBytes = 64MB,
  [string]$Region = 'ap-southeast-2',
  [string]$ProfileName
)

if (-not (Test-Path -LiteralPath $FilePath)) { throw "File not found: $FilePath" }
if ($PartSizeBytes -lt 5MB) { throw "PartSizeBytes must be ≥ 5 MiB (except last)." }

$config = New-Object Amazon.S3.AmazonS3Config
$config.RegionEndpoint = [Amazon.RegionEndpoint]::GetBySystemName($Region)
$s3Client = [Amazon.S3.AmazonS3Client]::new($config)

$initReq = [Amazon.S3.Model.InitiateMultipartUploadRequest]::new()
$initReq.BucketName = $BucketName
$initReq.Key = $ObjectKey
$initReq.ContentType = 'application/octet-stream'
$initReq.Metadata.Add('x-amz-meta-department', 'Finance')
$initReq.Metadata.Add('x-amz-meta-financial-year', '2026')
$initResp = $s3Client.InitiateMultipartUploadAsync($initReq).GetAwaiter().GetResult()
$uploadId = $initResp.UploadId
Write-Host "Initiated multipart upload. UploadId: $uploadId"

$partETags = New-Object 'System.Collections.Generic.List[Amazon.S3.Model.PartETag]'

$fileInfo = Get-Item -LiteralPath $FilePath
$fileSize = $fileInfo.Length
$partCount = [int][Math]::Ceiling($fileSize / $PartSizeBytes)

for ($i=1; $i -le $partCount; $i++) {
  $start = ($i-1) * $PartSizeBytes
  $length = [int][Math]::Min($PartSizeBytes, ($fileSize - $start))

  $fs = [System.IO.File]::OpenRead($FilePath)
  $fs.Position = $start
  $buffer = New-Object byte[] $length
  $bytesRead = $fs.Read($buffer, 0, $length)
  $fs.Dispose()
  if ($bytesRead -ne $length) { throw "Expected $length bytes; got $bytesRead (part $i)." }

  $ms = New-Object System.IO.MemoryStream
  $ms.Write($buffer, 0, $bytesRead)
  $ms.Position = 0

  $uploadPartReq = [Amazon.S3.Model.UploadPartRequest]::new()
  $uploadPartReq.BucketName = $BucketName
  $uploadPartReq.Key        = $ObjectKey
  $uploadPartReq.UploadId   = $uploadId
  $uploadPartReq.PartNumber = $i
  $uploadPartReq.PartSize   = $bytesRead
  $uploadPartReq.InputStream = $ms

  $uploadPartResp = $s3Client.UploadPartAsync($uploadPartReq).GetAwaiter().GetResult()
  $ms.Dispose()

  $partETags.Add([Amazon.S3.Model.PartETag]::new($i, $uploadPartResp.ETag))
  Write-Host "Uploaded part $i; ETag: $($uploadPartResp.ETag)"
}

try {
  $completeReq = [Amazon.S3.Model.CompleteMultipartUploadRequest]::new()
  $completeReq.BucketName = $BucketName
  $completeReq.Key        = $ObjectKey
  $completeReq.UploadId   = $uploadId
  $completeReq.PartETags.AddRange($partETags)

  $completedResp = $s3Client.CompleteMultipartUploadAsync($completeReq).GetAwaiter().GetResult()
  Write-Host "✅ Multipart upload completed. Location: $($completedResp.Location)"
}
catch {
  Write-Warning 'Completion failed. Attempting to abort the multipart upload...'
  $abortReq = [Amazon.S3.Model.AbortMultipartUploadRequest]::new()
  $abortReq.BucketName = $BucketName
  $abortReq.Key        = $ObjectKey
  $abortReq.UploadId   = $uploadId
  $s3Client.AbortMultipartUploadAsync($abortReq).GetAwaiter().GetResult()
  throw
}
