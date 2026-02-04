
# s3-multipart-sample

![PowerShell](https://img.shields.io/badge/PowerShell-7%2B-blue)
![AWS S3](https://img.shields.io/badge/AWS-S3-orange)
![License: MIT](https://img.shields.io/badge/License-MIT-green)

A repo‑ready sample that showcases **three ways** to perform an **Amazon S3 multipart upload** with PowerShell:

1. **AWSPowerShell (automatic multipart)** — `Write-S3Object` engages multipart for large files; you can tune part size and concurrency.
2. **AWSPowerShell (explicit multipart)** — drive the full lifecycle with `Start‑/Write‑/Complete‑/Abort‑S3MultipartUpload`.
3. **PowerShell + AWS SDK for .NET types** — call the S3 client directly for maximum customization.

> **Prerequisites**
> - Install AWS Tools for PowerShell (modular or monolithic): `Install-Module AWS.Tools.S3` or `Install-Module AWSPowerShell.NetCore`.
> - Provide credentials/region via environment, a named profile (`-ProfileName`), or `Set-AWSCredential`.
> - **Multipart constraints:** Parts must be **≥ 5 MiB** (except the last). See AWS docs: [CompleteMultipartUpload (AWS CLI)](https://awscli.amazonaws.com/v2/documentation/api/latest/reference/s3api/complete-multipart-upload.html).

---

## Repository Structure
```
.
├── README.md
└── scripts/
    ├── 1-write-s3object.ps1                 # Automatic multipart via Write-S3Object
    ├── 2-awspowershell-explicit.ps1         # Explicit multipart lifecycle with AWSPowerShell cmdlets
    └── 3-dotnet-sdk.ps1                      # Explicit multipart using AWS SDK for .NET types
```

---

## Quick Comparison

| Aspect | AWSPowerShell (Automatic) | AWSPowerShell (Explicit) | PowerShell + .NET SDK |
|---|---|---|---|
| Who manages parts? | Cmdlet automatically | You (init → parts → complete/abort) | You (init → parts → complete/abort) |
| Control over part boundaries | Low (set `-PartSize`) | High | Highest |
| Concurrency | `-ConcurrentServiceRequest` | Your choice (jobs/threads) | Your choice (jobs/threads) |
| Simplicity | **Highest** | Medium | Medium/Advanced |
| Best for | Day‑to‑day uploads, quick scripts | Custom chunking, resumability, diagnostics | Integrating with .NET logic, advanced flows |

> `Write-S3Object` automatically uses multipart for large files and exposes tuning knobs like `-PartSize` and `-ConcurrentServiceRequest`. See the cmdlet reference under **Parameters**: [docs](https://docs.aws.amazon.com/powershell/v5/reference/items/Write-S3Object.html).

---

## How to Run the Samples

### 1) Automatic multipart via `Write-S3Object`
```powershell
# ./scripts/1-write-s3object.ps1
.
\scripts\1-write-s3object.ps1 `
  -BucketName "finance-reports-prod" `
  -ObjectKey "finance/2026/budget.xlsx" `
  -FilePath "C:\Data\budget-2026.xlsx" `
  -PartSizeBytes 67108864 `
  -ConcurrentServiceRequest 6 `
  -Region "ap-southeast-2" `
  -ProfileName "my-aws-profile"
```

### 2) Explicit multipart via AWSPowerShell
```powershell
# ./scripts/2-awspowershell-explicit.ps1
.
\scripts\2-awspowershell-explicit.ps1 `
  -BucketName "finance-reports-prod" `
  -ObjectKey "finance/2026/budget.xlsx" `
  -FilePath "C:\Data\budget-2026.xlsx" `
  -PartSizeBytes 67108864 `
  -Region "ap-southeast-2" `
  -ProfileName "my-aws-profile" `
  -UseParallel $true
```

### 3) Explicit multipart via .NET SDK types
```powershell
# ./scripts/3-dotnet-sdk.ps1
.
\scripts\3-dotnet-sdk.ps1 `
  -BucketName "finance-reports-prod" `
  -ObjectKey "finance/2026/budget.xlsx" `
  -FilePath "C:\Data\budget-2026.xlsx" `
  -PartSizeBytes 67108864 `
  -Region "ap-southeast-2"
```

---

## Troubleshooting & Cleanup

### Verify multipart actually ran
- For **automatic** uploads, check the transfer log output (`-Verbose`) and confirm your part size setting. `Write‑S3Object` will multipart large files and allows `-PartSize` control. See parameter list in the cmdlet ref. 
- Validate the uploaded object using `Get-S3ObjectMetadata` and review `ETag` and `ContentLength`.

### List in‑progress multipart uploads
If an upload was interrupted, list open sessions:
```powershell
Get-S3MultipartUpload -BucketName "your-bucket" -Region "ap-southeast-2"
```
Use this to identify stale `UploadId` values before deciding to resume or abort.

### Abort an incomplete multipart upload
If a part job failed or you decide not to continue:
```powershell
Abort-S3MultipartUpload -BucketName "your-bucket" -Key "path/to/object" -UploadId "<uploadId>" -Region "ap-southeast-2"
```
Aborting prevents lingering storage charges from orphaned parts.

### Completion errors (InvalidPart / InvalidPartOrder)
During completion, S3 requires an **ordered list** of `(PartNumber, ETag)` for **every** uploaded part. If parts are missing or out of order you may see `InvalidPart` or `InvalidPartOrder`. Ensure you preserved each part’s `ETag` and sorted by `PartNumber` before calling **CompleteMultipartUpload**. See the CLI/API docs for details: 
- [complete-multipart-upload (AWS CLI)](https://awscli.amazonaws.com/v2/documentation/api/latest/reference/s3api/complete-multipart-upload.html)

### Minimum part size
Except for the last part, each part must be **≥ 5 MiB**. If you go lower, completion will fail. See: 
- [complete-multipart-upload (AWS CLI)](https://awscli.amazonaws.com/v2/documentation/api/latest/reference/s3api/complete-multipart-upload.html)

---

## References
- **Write‑S3Object cmdlet** (supports `-PartSize`, `-ConcurrentServiceRequest`, metadata, SSE, storage class): <https://docs.aws.amazon.com/powershell/v5/reference/items/Write-S3Object.html>
- **List in‑progress uploads**: <https://docs.aws.amazon.com/powershell/v4/reference/items/Get-S3MultipartUpload.html>
- **Multipart completion requirements**: <https://awscli.amazonaws.com/v2/documentation/api/latest/reference/s3api/complete-multipart-upload.html>
- **AWS Tools for PowerShell (repo)**: <https://github.com/aws/aws-tools-for-powershell>

---

**License:** MIT (adapt as needed)
