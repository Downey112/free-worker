# vertex-login.ps1 - run as YOUR normal account (no admin). Creates a gcloud configuration folder used
# ONLY for the RakyatDigital Gemini Enterprise account and signs that account in there. Your normal gcloud
# setup is untouched. A browser window opens: choose the RakyatDigital (@ge.rakyatdigital.gov.my) account.
# free-worker's `vertex` provider reads short-lived tokens from this folder (never stored elsewhere).
$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:USERPROFILE '.rakyatdigital-gcloud'
New-Item -ItemType Directory -Force $dir | Out-Null
# Owner-only permissions (you, SYSTEM, Administrators), inheritance off.
icacls $dir /inheritance:r /grant:r "$($env:USERNAME):(OI)(CI)F" 'SYSTEM:(OI)(CI)F' 'Administrators:(OI)(CI)F' | Out-Null
$env:CLOUDSDK_CONFIG = $dir
$gcloud = Join-Path $env:LOCALAPPDATA 'Google\Cloud SDK\google-cloud-sdk\bin\gcloud.cmd'
& $gcloud auth login --brief
$acct = & $gcloud config get-value account 2>$null
if ($acct -notmatch '@ge\.rakyatdigital\.gov\.my$') {
  Write-Host "WARNING: the signed-in account is not a RakyatDigital account. Run this script again and pick the RakyatDigital one."
  exit 1
}
Write-Host "Done: RakyatDigital account signed in to its own gcloud folder ($dir). Tell Claude it is done."
