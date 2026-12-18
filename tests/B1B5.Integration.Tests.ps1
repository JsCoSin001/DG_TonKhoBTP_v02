param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" $TestAssemblyPath

$planning = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.LapKeHoachCatDay_DB', $true)
$stock = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.BC_TonKho_DB', $true)
$reportUi = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.UI.UC_BCTonKho', $true)
$execution = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.ExecutionEdit_DB', $true)
$flags = [Reflection.BindingFlags]'Static,NonPublic'
$path=$null

function Assert-Stock([string]$expected) {
    $rows=$stock.GetMethod('LayTonKhoExcelTheoLoc',$flags).Invoke($null,[object[]]@($true,$false))
    $record=@($rows | Where-Object MaSanPham -eq 'RC01-INTEGRATION')
    Assert-EE ($record.Count -eq 1) 'B5 reports the test reel once'
    $row=$record[0]
    $actual="$($row.ChieuDaiTonThucTe)/$($row.ChieuDaiLuuKho)/$($row.ChieuDaiTongTon)/$($row.ChieuDaiTonDatTruoc)/$($row.ChieuDaiTonKhaDung)"
    Assert-EE ($actual -eq $expected) "B5 expected $expected, observed $actual"
    $sheet=$reportUi.GetMethod('TaoBangTonKhoExcel',$flags).Invoke($null,[object[]](,$rows))
    $index=0
    foreach($entry in $rows) {
        if($entry -eq $row){break}
        $index++
    }
    $values=$sheet.Rows[$index].ItemArray[7..11]
    Assert-EE (($values -join '/') -eq $expected -and @($values | Where-Object {$_ -is [decimal]}).Count -eq 5) 'Excel projection holds the five numeric measures'
    Write-Output "PASS B5 and Excel projection (source/waiting/total/reserved/available): $actual"
}

function Set-Export([int]$target) {
    $snapshot=Invoke-EE 'Load' @($query)
    $row=@($snapshot.Rows | Where-Object Done)[0]
    $request=New-EEObject 'ExecutionExportRequest'
    $request.Query=$query; $request.Kind='CUT'; $request.HistoryId=$row.HistoryId
    $request.ExpectedFlag=$row.ExportFlag; $request.TargetFlag=$target
    $request.ExpectedFactoryVersion=$snapshot.Versions['FACTORY']; $request.ExpectedRow=$row
    $result=Invoke-EE 'SetExportStatus' @($request)
    Assert-EE $result.Success "B4 target $target failed: $($result.Message)"
    $context=$planning.GetMethod('LayKeHoachTheoMa').Invoke($null,@('RC01-INTEGRATION'))
    Assert-EE ($context.SoKienYeuCau -eq 1 -and $context.SoKienDaThucHien -eq 1 -and $context.SoKienDaXuat -eq $target -and $context.HoanThanh -eq ($target -eq 1)) 'B2 progress follows the saved B4 flag'
}

function Read-Labels {
    $context=$planning.GetMethod('LayKeHoachTheoMa').Invoke($null,@('RC01-INTEGRATION'))
    $row=@($context.Rows | Where-Object TonCuonLe_ID -eq $reelId)[0]
    $before=(Get-FileHash -LiteralPath $path).Hash
    $labels=$execution.GetMethod('ReadPrintItems',$flags).Invoke($null,@($planId,$row.PSObject.BaseObject))
    Assert-EE ($labels.Warnings.Count -eq 0) 'There are no label lineage warnings for the valid test reel'
    Assert-EE ((Get-FileHash -LiteralPath $path).Hash -eq $before) 'Reading labels never writes the database'
    return $labels.Items
}

try {
    $path=New-ExecutionEditFixture
    Invoke-EESql @'
ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;
ALTER TABLE TTThanhPham ADD COLUMN ChieuDaiSau REAL DEFAULT 0;
ALTER TABLE TTThanhPham ADD COLUMN KhoiLuongSau REAL;
ALTER TABLE TTThanhPham ADD COLUMN DateInsert TEXT;
ALTER TABLE TTThanhPham ADD COLUMN GhiChu TEXT;
ALTER TABLE TTThanhPham ADD COLUMN CongDoan TEXT;
ALTER TABLE TTNhapKhoTP ADD COLUMN SoBB INTEGER;
ALTER TABLE TTCuonDay ADD COLUMN GhiChu TEXT;
CREATE TABLE TTLo(id INTEGER PRIMARY KEY, KichThuoc TEXT NOT NULL, Active INTEGER NOT NULL);
INSERT INTO TTLo VALUES(1,'80',1);
ALTER TABLE TTCuonDay ADD COLUMN TTLo_ID INTEGER REFERENCES TTLo(id);
ALTER TABLE TTCuonDay ADD COLUMN TTCuonDay_CD_ID INTEGER;
ALTER TABLE KeHoachHang ADD COLUMN GhiChu TEXT;
ALTER TABLE KeHoachHang ADD COLUMN DateInsert TEXT;
INSERT INTO DanhSachMaSP(id,Ten,Ma,Ten_KhongDau,KieuSP) VALUES(2,'RC01 integration','RC01-INTEGRATION','RC01 integration','TP');
'@
    # B1 ghi LoaiNhapKho tu dot kiem ke 2026-12-17: fixture can migration kiem ke (ConfigApp la dieu kien cua migration).
    Invoke-EESql 'CREATE TABLE IF NOT EXISTS ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT);'
    Invoke-EESql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot '../database/Migration_KiemKe_20261217.sql')))
    $reel=New-Object DG_TonKhoBTP_v02.Models.ThongTinCuonDay -Property @{SoCuon=1;TongChieuDai=500;SoDau=0;soCuoi=500;TTLo_ID=1}
    $receipts=[DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]
    $receipt=$receipts::TaoTonDau('QA-RC01/1-01-00',2,$reel,'worker')
    $reelId=[long](Get-EEScalar "SELECT l.id FROM TonCuonLe l JOIN TTCuonDay c ON c.id=l.TTCuonDay_ID WHERE c.ThongTinNhapKho_ID=$receipt")
    Assert-Stock '500/0/500/0/500'

    $plan=New-EEObject 'LapKeHoachCatDay_BatchSaveRequest'
    $plan.MaKeHoach='RC01-INTEGRATION'; $plan.NguoiCat='worker'; $plan.NguoiTao='editor'
    $criteria=New-EEObject 'LapKeHoachCatDay_SearchCriteria'
    $criteria.SearchType=4; $criteria.Lot='QA-RC01/1-01-00'
    $row=@($planning.GetMethod('TimKiem').Invoke($null,@($criteria)) | Where-Object TonCuonLe_ID -eq $reelId)[0]
    Assert-EE ($row.TonThucTe -eq 500 -and $row.DatTruoc -eq 0) 'B2 loads the actual source snapshot'
    $row.ChuoiChieuDaiCat='200'
    $plan.DongCanLuu.Add($row)
    $saved=$planning.GetMethod('LuuKeHoachBatch').Invoke($null,@($plan))
    Assert-EE $saved.ThanhCong "B2 save: $($saved.Loi)"
    Assert-Stock '500/0/500/200/300'

    $planId=[long]$saved.KeHoach_ID
    $itemId=[long](Get-EEScalar "SELECT id FROM KeHoachHang WHERE KeHoach_ID=$planId")
    $groupId=[long](Get-EEScalar "SELECT id FROM KeHoachCatNhom WHERE KeHoachHang_ID=$itemId")
    $detailId=[long](Get-EEScalar "SELECT id FROM KeHoachCatChiTiet WHERE KeHoachCatNhom_ID=$groupId")
    $cut=Invoke-EEB3 $path 'cut' @{raw_qr='QA-RC01/1-01-00';ke_hoach_id=$planId;ke_hoach_hang_id=$itemId;group_id=$groupId;detail_id=$detailId;operation_token='88888888-8888-4888-8888-888888888888'}
    Assert-EE $cut.ok "Local B3 fixture: $($cut.message)"
    Assert-Stock '300/200/500/0/300'

    $query=New-EEObject 'ExecutionDetailQuery' @($planId,$itemId,$null,$reelId)
    $labels=@(Read-Labels)
    $cutLabel=@($labels | Where-Object Key -like 'CUT:*')[0]
    $originalQr=$cutLabel.Label.MaBin
    Assert-EE ($labels.Count -eq 2 -and -not $cutLabel.Exported -and $originalQr -match ';RC01-INTEGRATION;200;500;300;') "Distinct saved CUT and remaining source labels (count=$($labels.Count), CUT QR=$originalQr)"
    Set-Export 1
    Assert-Stock '300/0/300/0/300'
    Invoke-EESql "INSERT INTO LichSuLayCuon(KeHoachHang_ID,TTCuonDay_ID,SoLuong,NguoiThucHien) VALUES($itemId,30,1,'worker')"
    $inconsistent=$planning.GetMethod('LayKeHoachTheoMa').Invoke($null,@('RC01-INTEGRATION'))
    Assert-EE (-not $inconsistent.HoanThanh -and $inconsistent.SoKienDaXuat -eq 1) 'Wrong-product TAKE without a specification prevents false plan completion'
    Invoke-EESql "DELETE FROM LichSuLayCuon WHERE KeHoachHang_ID=$itemId AND QuyCachCuonChan_ID IS NULL"
    $exported=@(Read-Labels | Where-Object Key -eq $cutLabel.Key)[0]
    Assert-EE ($exported.Exported -and $exported.Label.MaBin -ceq $originalQr) 'Export changes the reprint flag but not the QR'
    Set-Export 0
    Assert-Stock '300/200/500/0/300'
    $restored=@(Read-Labels | Where-Object Key -eq $cutLabel.Key)[0]
    Assert-EE (-not $restored.Exported -and $restored.Label.MaBin -ceq $originalQr) 'Cancel restores reprint status without changing the QR'
    Set-Export 1
    Assert-Stock '300/0/300/0/300'
    Set-Export 0

    $draft=New-EERequest (Invoke-EE 'Load' @($query))
    $edit=New-EEObject 'CutLengthEdit'
    $edit.OperationToken='88888888-8888-4888-8888-888888888888'; $edit.Length=180; $edit.Direction=1; $edit.Note='RC01'
    $draft.CutEdits.Add($edit)
    $edited=Invoke-EE 'Save' @($draft)
    Assert-EE $edited.Success "Edit after cancel: $($edited.Message)"
    Assert-Stock '320/180/500/0/320'
    $newLabel=@(Read-Labels | Where-Object Key -eq $cutLabel.Key)[0]
    Assert-EE ($newLabel.Label.MaBin -cne $originalQr -and $newLabel.Label.MaBin -match ';RC01-INTEGRATION;180;500;320;') "Edit updates the existing CUT label from saved marks: $($newLabel.Label.MaBin)"

    $context=$planning.GetMethod('LayKeHoachTheoMaVoiPhienBan').Invoke($null,@('RC01-INTEGRATION'))
    $pending=@($context.Rows | Where-Object TonCuonLe_ID -eq $reelId)[0]
    $pending.ChuoiChieuDaiCat='280'
    $plan.KeHoach_IDDuKien=$planId; $plan.ExpectedExecutionRevision=$context.ExecutionRevision
    $plan.DongCanLuu.Clear(); $plan.DongCanLuu.Add($pending)
    $saved=$planning.GetMethod('LuuKeHoachBatch').Invoke($null,@($plan))
    Assert-EE $saved.ThanhCong "Add pending length without changing B3: $($saved.Loi)"
    Assert-Stock '320/180/500/280/40'
    $insufficient=New-EERequest (Invoke-EE 'Load' @($query))
    $tooLong=New-EEObject 'CutLengthEdit'
    $tooLong.OperationToken=$edit.OperationToken; $tooLong.Length=250; $tooLong.Direction=1; $tooLong.Note='Reserve regression'
    $insufficient.CutEdits.Add($tooLong)
    $preview=Invoke-EE 'Preview' @($insufficient)
    $rejected=Invoke-EE 'Save' @($insufficient)
    Assert-EE (-not $preview.Valid -and -not $rejected.Success -and $rejected.Message.Contains('30')) "A 30m reservation shortage blocks the complete edit: $($rejected.Message)"
    Assert-Stock '320/180/500/280/40'
    $blocked=$false
    try {$receipts::XoaMotDong($receipt)} catch [InvalidOperationException] {$blocked=$true}
    Assert-EE $blocked 'B1 cannot delete a receipt referenced by execution history'
    $context=$planning.GetMethod('LayKeHoachTheoMa').Invoke($null,@('RC01-INTEGRATION'))
    $delete=New-EEObject 'LapKeHoachCatDay_DeleteRequest'
    $delete.KeHoach_ID=$planId; $delete.Row=@($context.Rows | Where-Object TonCuonLe_ID -eq $reelId)[0]
    $removed=$planning.GetMethod('XoaDong').Invoke($null,@($delete))
    Assert-EE ($removed.ThanhCong -and -not $removed.DaXoaKeHoach) "B2 deletes only the unexecuted part: $($removed.Loi)"
    Assert-EE ((Get-EEScalar "SELECT ChieuDaiCat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=$detailId") -eq 180) 'Executed history survives pending deletion'
    Assert-Stock '320/180/500/0/320'

    $undo=New-EERequest (Invoke-EE 'Load' @($query))
    Add-EEUndo $undo $edit.OperationToken
    $undone=Invoke-EE 'Save' @($undo)
    Assert-EE $undone.Success "Undo: $($undone.Message)"
    Assert-Stock '500/0/500/200/300'
    Assert-EE (@(Read-Labels | Where-Object Key -like 'CUT:*').Count -eq 0) 'Undo removes the eligible historical label'
    Assert-EE ((Get-EEScalar 'PRAGMA integrity_check') -eq 'ok') 'SQLite integrity preserved'
    Assert-EE ($null -eq (Get-EEScalar 'PRAGMA foreign_key_check')) 'No foreign-key violations'
    Write-Output 'PASS: isolated B1 receipt, B2 save/progress, local B3 fixture and B4 export/cancel/re-export'
} finally {
    Close-ExecutionEditFixture $path
}
