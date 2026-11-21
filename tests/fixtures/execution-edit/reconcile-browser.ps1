param([Parameter(Mandatory=$true)][string]$DatabasePath)
$ErrorActionPreference='Stop'
$resolved=[IO.Path]::GetFullPath($DatabasePath)
$temporary=[IO.Path]::GetFullPath([IO.Path]::GetTempPath())
if(-not $resolved.StartsWith($temporary,[StringComparison]::OrdinalIgnoreCase) -or
    (Split-Path (Split-Path $resolved -Parent) -Leaf) -notlike 'catday-cut-e2e-*' -or
    (Split-Path $resolved -Leaf) -ne 'workflow.sqlite'){throw 'Refusing non-E2E database'}
. "$PSScriptRoot/../../ExecutionEdit.TestSupport.ps1"
[DG_TonKhoBTP_v02.Database.DB_Base]::SetDatabasePath($resolved)
$login=New-Object DG_TonKhoBTP_v02.Models.LoginResult
$login.Success=$true;$login.UserId=58;$login.UserName='worker-e2e';$login.Name='E2E worker'
[DG_TonKhoBTP_v02.Models.UserContext]::Set($login)
$reel=[long](Get-EEScalar 'SELECT TonCuonLe_ID FROM KeHoachCatNhom WHERE id=50')
$token=[string](Get-EEScalar 'SELECT MaThaoTac FROM B3ThaoTac WHERE LichSu_ID=(SELECT id FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61)')
$q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,$reel)
$snapshot=Invoke-EE Load @($q)
$r=New-EERequest $snapshot;Add-EEObservation $r $token 70 0 330
$saved=Invoke-EE Save @($r)
Assert-EE $saved.Success "B2 actual save in browser flow: $($saved.Message)"
Assert-EE ($saved.NewSnapshot.ReelBalances[$reel].Shortage -eq 10) 'B2 saves actual stock and exposes shortage'
Assert-EE (Invoke-EE Save @($r)).Success 'DATETIME schema also supports saved-request replay'
$storedAt=[string](Get-EEScalar 'SELECT CAST(ThoiGianThucHien AS TEXT) FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61')
Invoke-EESql "UPDATE LichSuCat SET ThoiGianThucHien=datetime(ThoiGianThucHien,'+1 second') WHERE KeHoachCatChiTiet_ID=61"
$changed=New-EERequest (Invoke-EE Load @($q));Add-EEObservation $changed $token 80 0 320
Assert-EE (-not (Invoke-EE Save @($changed)).Success) 'Changed timestamp is still rejected by immutable history verification'
Invoke-EESql ("UPDATE LichSuCat SET ThoiGianThucHien='"+$storedAt.Replace("'","''")+"' WHERE KeHoachCatChiTiet_ID=61")
Write-Output 'B2_SAVED_ACTUAL_70_STOCK_330_SHORTAGE_10'
