
<#!
.SYNOPSIS
  Automatic multipart upload using Write-S3Object.
#>
param(
  [Parameter(Mandatory=$true)] [string]$BucketName,
  [Parameter(Mandatory=$true)] [string]$ObjectKey,
  [Parameter(Mandatory=$true)] [string]$FilePath,
  [int]$PartSizeBytes = 64MB,
  [int]$ConcurrentServiceRequest = 4,
  [string]$Region = "ap-southeast-2",
  [string]$ProfileName
)

if (-not (Test-Path -LiteralPath $FilePath)) { throw "File not found: $FilePath" }
if ($PartSizeBytes -lt 5MB) { throw "PartSizeBytes must be at least 5 MiB." }

if ($Region) { Set-DefaultAWSRegion -Region $Region | Out-Null }
if ($ProfileName) { Set-AWSCredential -ProfileName $ProfileName | Out-Null }

$metadata = @{ department = 'Finance'; 'financial-year' = '2026'; confidentiality = 'Restricted' }

Write-Host "Starting multipart upload to s3://$BucketName/$ObjectKey ..."
$sw = [System.Diagnostics.Stopwatch]::StartNew()

Write-S3Object `
  -BucketName $BucketName `
  -Key $ObjectKey `
  -File $FilePath `
  -ContentType 'application/octet-stream' `
  -Metadata $metadata `
  -PartSize $PartSizeBytes `
  -ConcurrentServiceRequest $ConcurrentServiceRequest `
  -ServerSideEncryption AES256 `
  -StorageClass STANDARD `
  -Verbose

$sw.Stop()
Write-Host ("✅ Upload completed in {0:N1} s" -f $sw.Elapsed.TotalSeconds)

# Verify
$meta = Get-S3ObjectMetadata -BucketName $BucketName -Key $ObjectKey -ErrorAction SilentlyContinue
if ($meta) { Write-Host "ETag: $($meta.ETag) | Length: $($meta.Headers.ContentLength)" }
