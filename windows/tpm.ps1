# What Windows says of its TPM and Secure Boot, and whether a key that never leaves the TPM still signs: tpm.ps1 make|ask
param($what)
$ErrorActionPreference = 'Stop'; $tpm = Get-Tpm
if ($what -eq 'make') { New-SelfSignedCertificate -Subject 'CN=Sashcord' -Provider 'Microsoft Platform Crypto Provider' -KeyAlgorithm RSA -KeyLength 2048 -CertStoreLocation Cert:\LocalMachine\My | Out-Null }
$cert = @(Get-ChildItem Cert:\LocalMachine\My | Where-Object Subject -eq 'CN=Sashcord')[0]
$key = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert); $data = [Text.Encoding]::UTF8.GetBytes([guid]::NewGuid().ToString())
$sha = [Security.Cryptography.HashAlgorithmName]::SHA256; $pad = [Security.Cryptography.RSASignaturePadding]::Pkcs1
$signed = $key.SignData($data, $sha, $pad); $right = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPublicKey($cert).VerifyData($data, $signed, $sha, $pad)
"present=$($tpm.TpmPresent) ready=$($tpm.TpmReady) secureboot=$(Confirm-SecureBootUEFI) key=$($key.Key.Provider.Provider) signs=$right"
