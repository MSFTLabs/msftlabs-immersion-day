param(
    [Parameter(Mandatory)][string]$KeyVaultName,
    [Parameter(Mandatory)][string]$StorageAccount,
    [string]$Container      = 'scripts',
    [string]$BlobName       = 'eshop-init.sql',
    [string]$SecretName     = 'sqladmin-password'
)
$ErrorActionPreference = 'Stop'

function Get-ManagedIdentityToken([string]$Resource) {
    $uri = "http://169.254.169.254/metadata/identity/oauth2/token?api-version=2018-02-01&resource=$([uri]::EscapeDataString($Resource))"
    (Invoke-RestMethod -Uri $uri -Headers @{ Metadata = 'true' }).access_token
}

Write-Output 'Reading the SQL password from Key Vault...'
$kvToken = Get-ManagedIdentityToken 'https://vault.azure.net'
$secret  = Invoke-RestMethod -Uri "https://$KeyVaultName.vault.azure.net/secrets/${SecretName}?api-version=2016-10-01" -Headers @{ Authorization = "Bearer $kvToken" }
$sqlPassword = $secret.value

Write-Output 'Downloading the SQL file from Blob Storage...'
$stToken = Get-ManagedIdentityToken 'https://storage.azure.com/'
New-Item -ItemType Directory -Path C:\lab -Force | Out-Null
Invoke-WebRequest -Uri "https://$StorageAccount.blob.core.windows.net/$Container/$BlobName" `
    -Headers @{ Authorization = "Bearer $stToken"; 'x-ms-version' = '2023-11-03' } `
    -OutFile "C:\lab\$BlobName" -UseBasicParsing

$sqlcmd = (Get-Command sqlcmd.exe -ErrorAction SilentlyContinue).Source
if (-not $sqlcmd) {
    $sqlcmd = Get-ChildItem 'C:\Program Files\Microsoft SQL Server' -Recurse -Filter SQLCMD.EXE -ErrorAction SilentlyContinue | Select-Object -First 1 -ExpandProperty FullName
}
if (-not $sqlcmd) { throw 'sqlcmd.exe was not found on this VM.' }

Write-Output "Running $BlobName with $sqlcmd ..."
& $sqlcmd -S localhost -U sqlAdmin -P $sqlPassword -C -I -b -f 65001 -i "C:\lab\$BlobName"
if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed with exit code $LASTEXITCODE" }
Write-Output 'Load complete.'
