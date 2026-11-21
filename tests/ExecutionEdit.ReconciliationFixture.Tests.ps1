param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$path=$null
try {
    $path=New-EEReconciliationFixture
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350) '100/50 leaves 350 m'
    Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM B3ThaoTac WHERE TrangThai='ACTIVE'") -eq 2) 'Both cuts have real B3 operation records'
    Assert-EE ((Get-EEScalar 'SELECT ChieuDai_1cuon FROM TTCuonDay WHERE id=31') -eq 500) 'Source length stays 500 m'
    Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=60') -eq 100) 'First planned length is 100'
    Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=61') -eq 50) 'Second planned length is 50'
    Write-Output 'PASS: 500 m source, planned 100/50, two real B3 cuts and 350 m remaining'
} finally { if($path){Close-ExecutionEditFixture $path} }
