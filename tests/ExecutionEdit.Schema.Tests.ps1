. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1"
$path=$null
try {
    $path=New-ExecutionEditFixture -WithoutMigration
    Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM sqlite_master WHERE name='B3ThaoTac'") -eq 0) 'Fixture starts without feature schema'
    Apply-ExecutionEditMigration $path
    Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM B3TinhNangDuLieu WHERE Ten='EXECUTION_EDIT' AND PhienBan=1 AND ChoPhepSua=0") -eq 1) 'Migration is gated off initially'
    Invoke-EESql 'ALTER TABLE LichSuCat ADD COLUMN FlgXuatKho INTEGER NOT NULL DEFAULT 0; ALTER TABLE LichSuLayCuon ADD COLUMN FlgXuatKho INTEGER NOT NULL DEFAULT 0;'
    $stock=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.BC_TonKho_DB',$true)
    $method=$stock.GetMethod('LayTonKhoExcelTheoLoc',[Reflection.BindingFlags]'Static,NonPublic')
    $blocked=$false
    try {$null=$method.Invoke($null,[object[]]@($false,$false))}
    catch {$blocked=$_.Exception.GetBaseException().Message.Contains('2/8')}
    Assert-EE $blocked 'B5 rejects a flag-only migration explicitly'
    Invoke-EESql @'
ALTER TABLE LichSuCat ADD COLUMN NguoiXacNhanXuat TEXT;
ALTER TABLE LichSuCat ADD COLUMN ThoiGianXuatKho TEXT;
ALTER TABLE LichSuCat ADD COLUMN GhiChuXuatKho TEXT;
'@
    $request=New-EEObject 'ExecutionExportRequest'
    $request.Query=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $request.Kind='CUT';$request.HistoryId=1;$request.TargetFlag=1
    $request.ExpectedRow=New-EEObject 'ExecutionDetailRow'
    $out=Invoke-EE 'SetExportStatus' @($request)
    Assert-EE (-not $out.Success -and $out.Message.Contains('5/8')) 'B4 cannot write CUT against a partially migrated database'
    $v=Get-EEScalar "SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'"
    Invoke-EESql 'UPDATE TonCuonLe SET SoCuoi=700 WHERE id=70; UPDATE TonCuonLe SET SoCuoi=800 WHERE id=70;'
    Assert-EE ((Get-EEScalar "SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'") -gt $v) 'Returning markers to prior values must advance revision'
    $v=Get-EEScalar "SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'"
    Invoke-EESql 'BEGIN IMMEDIATE; UPDATE TonCuonLe SET SoCuoi=600 WHERE id=70; ROLLBACK;'
    Assert-EE ((Get-EEScalar "SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'") -eq $v) 'Revision rolls back with data'
    Apply-ExecutionEditMigration $path
    Assert-EE ((Get-EEScalar "SELECT GiaTri FROM B3PhienBanDuLieu WHERE Khoa='FACTORY'") -eq $v) 'Reapplying schema cannot reset versions'
    Write-Output 'PASS: schema gate, monotonic revisions, rollback and reapply'
} finally { Close-ExecutionEditFixture $path }
