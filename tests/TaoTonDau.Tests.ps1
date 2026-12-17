param(
    [ValidateSet('Data','Edit','UI','All')][string]$Suite = 'All',
    [string]$AssemblyPath = (Join-Path $PSScriptRoot '../DG_TonKhoBTP_v02/bin/Debug/DG_TonKhoBTP_v02.exe')
)

. (Join-Path $PSScriptRoot 'ExecutionEdit.TestSupport.ps1') -TestAssemblyPath $AssemblyPath

function New-TonDauFixture {
    $db = New-ExecutionEditFixture
    Invoke-EESql @'
ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;
UPDATE DanhSachMaSP SET Ten_KhongDau=Ten;
ALTER TABLE TTThanhPham ADD COLUMN ChieuDaiSau REAL DEFAULT 0;
ALTER TABLE TTThanhPham ADD COLUMN KhoiLuongSau REAL;
ALTER TABLE TTThanhPham ADD COLUMN DateInsert TEXT;
ALTER TABLE TTThanhPham ADD COLUMN GhiChu TEXT;
ALTER TABLE TTThanhPham ADD COLUMN CongDoan TEXT;
ALTER TABLE TTNhapKhoTP ADD COLUMN SoBB INTEGER;
ALTER TABLE TTCuonDay ADD COLUMN GhiChu TEXT;
CREATE TABLE TTLo(id INTEGER PRIMARY KEY, KichThuoc TEXT NOT NULL, Active INTEGER NOT NULL);
INSERT INTO TTLo VALUES(1,'80',1),(2,'90',0);
ALTER TABLE TTCuonDay ADD COLUMN TTLo_ID INTEGER REFERENCES TTLo(id);
ALTER TABLE TTCuonDay ADD COLUMN TTCuonDay_CD_ID INTEGER;
INSERT INTO DanhSachMaSP(id,Ten,Ma,Ten_KhongDau,KieuSP) VALUES(2,'Cap CV 1x4','CV4','Cap CV 1x4','TP'),(3,'NVL','NVL','NVL','NVL');
'@
    # B1 ghi LoaiNhapKho tu dot kiem ke 2026-12-17: fixture can migration kiem ke (ConfigApp la dieu kien cua migration).
    Invoke-EESql 'CREATE TABLE IF NOT EXISTS ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT);'
    Invoke-EESql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot '../database/Migration_KiemKe_20261217.sql')))
    return $db
}

function New-Cuon([int]$quantity, [int]$length, $start = $null, $end = $null, $size = $null) {
    New-Object DG_TonKhoBTP_v02.Models.ThongTinCuonDay -Property @{
        SoCuon=$quantity; TongChieuDai=$length; SoDau=$start; soCuoi=$end; TTLo_ID=$size; Ghichu=''
    }
}

function Assert-Rejected([scriptblock]$operation, [string]$message) {
    try { $null = & $operation }
    catch [InvalidOperationException] { return }
    throw "ASSERT: $message"
}

function Test-TonDauData([string]$db) {
    $dbType = [DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]
    $isShort = $false
    $normalized = $dbType::ChuanHoaMaBinTonDau(' 0264772 ', [ref]$isShort)
    Assert-EE ($isShort -and $normalized -ceq 'TD-0264772/0-01-00') 'A1: retain digits, including a leading zero'
    $longLot = $dbType::ChuanHoaMaBinTonDau(' E7-264772/4-01 ', [ref]$isShort)
    Assert-EE (!$isShort -and $longLot -ceq 'E7-264772/4-01') 'A1: retain the full four-part LOT'

    $receipt = $dbType::TaoTonDau('264772', 1, (New-Cuon 4 400), 'worker')
    $lot = $dbType::DocLotTonDau('TD-264772/0-01-00')
    $parent = [long]$lot.TTThanhPhamId
    Assert-EE ($lot.NhapKhoId -eq $receipt -and $lot.LaTonDau -and $lot.Tem.Count -eq 4) 'A1: one receipt with four labels'
    Assert-EE ((Get-EEScalar "SELECT TongChieuDai FROM TTNhapKhoTP WHERE id=$receipt") -eq 1600) 'A1: receipt total 1600 m'
    Assert-EE ((Get-EEScalar "SELECT GhiChu FROM TTThanhPham WHERE id=$parent AND NhapKho=1 AND Temp=0 AND ChieuDaiSau=0") -ceq 'Tạo tồn đầu cho Nhập kho') 'A1: complete stock source with the agreed note'
    Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM TTCuonDay WHERE ThongTinNhapKho_ID=$receipt AND SoCuon=4 AND ChieuDai_1cuon=400 AND SoDau IS NULL AND SoCuoi IS NULL AND TTCuonDay_CD_ID IS NULL") -eq 1) 'A1: one complete quantity-managed source row'
    for ($i = 1; $i -le 4; $i++) {
        $expected = 'cuontp;264772;400;TD{0}-{1:D2}' -f $parent,$i
        Assert-EE ($lot.Tem[$i-1].RawQr -ceq $expected -and $lot.Tem[$i-1].CoTheIn) "A1: printable distinct QR $i"
    }
    Assert-Rejected { $dbType::TaoTonDau('TD-264772/0-01-00',1,(New-Cuon 1 400),'worker') } 'A1: short and full inputs cannot create duplicate stock'
    Assert-Rejected { $dbType::TaoTonDau('E8-264772/4-02',2,(New-Cuon 1 500),'worker') } 'A2: a distinct product with the same B3 key must be rejected before filtering length'
    Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM TTThanhPham WHERE MaBin='E8-264772/4-02'") -eq 0) 'A2: rejected receipt is rolled back'
    Assert-Rejected { $dbType::TaoTonDau('1234',1,(New-Cuon 1 100 0 100 1),'worker') } 'A2: a short numeric input is always a full reel'
    Assert-Rejected { $dbType::TaoTonDau('E8-LE1/4-03',1,(New-Cuon 1 100 0 0 1),'worker') } 'A2: equal markers are invalid'
    Assert-Rejected { $dbType::TaoTonDau('E8-LE1/4-03',1,(New-Cuon 1 100 0 100 2),'worker') } 'A2: inactive packing size is invalid for a new partial reel'
    Assert-Rejected { $dbType::TaoTonDau('E8-LE1/4-03',3,(New-Cuon 1 100),'worker') } 'A2: product must be a TP'

    $partialReceipt = $dbType::TaoTonDau('E8-LE1/4-03',1,(New-Cuon 1 350 1350 1000 1),'worker')
    $partial = $dbType::DocLotTonDau('E8-LE1/4-03')
    $p = $partial.Tem[0]
    Assert-EE ($partial.NhapKhoId -eq $partialReceipt -and $p.SoDau -eq 1350 -and $p.SoCuoi -eq 1000 -and $p.ChieuDai -eq 350 -and $p.RawQr -ceq 'E8-LE1/4-03') 'A3: a direct partial keeps reversed markers and its raw QR'
    Invoke-EESql "UPDATE TonCuonLe SET SoCuoi=1120 WHERE MaCuon='E8-LE1/4-03'"
    $p = $dbType::DocLotTonDau('E8-LE1/4-03').Tem[0]
    Assert-EE ($p.ChieuDai -eq 230 -and $p.SoCuoi -eq 1120 -and $p.CoTheIn) 'A3: partial print reads current stock, not receipt markers'

    Invoke-EESql @'
INSERT INTO TTThanhPham(id, DanhSachSP_ID, MaBin) VALUES(98,1,'E9-264772/5-99-00');
INSERT INTO TTNhapKhoTP(id,TTThanhPham_ID,NgayNhapKho) VALUES(98,98,'2025-01-01');
INSERT INTO TTCuonDay(id,ThongTinNhapKho_ID,SoCuon,ChieuDai_1cuon) VALUES(98,98,2,400);
UPDATE KeHoachHangQuyCachCuonChan SET ChieuDai1Cuon=400, SoLuongCuonCanLay=1 WHERE id=80;
UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=100 WHERE id=62;
'@
    $take = Invoke-EEB3 $db 'take' @{raw_qr=$lot.Tem[0].RawQr; ke_hoach_id=1; ke_hoach_hang_id=40; quy_cach_cuon_chan_id=80; operation_token='11111111-1111-4111-8111-111111111111'}
    Assert-EE $take.ok "A3: B3 took the first physical QR ($($take.message))"
    $cut = Invoke-EEB3 $db 'cut' @{raw_qr=$lot.Tem[1].RawQr; ke_hoach_id=1; ke_hoach_hang_id=40; group_id=51; detail_id=62; end_value=400; direction=1; operation_token='22222222-2222-4222-8222-222222222222'}
    Assert-EE $cut.ok "A3: B3 cut the second physical QR ($($cut.message))"
    Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM TonCuonLe WHERE TTCuonDay_ID=98 AND TTThanhPham_ID=98') -eq 1) 'A3: B3 uses the earlier same-product source'
    $current = $dbType::DocLotTonDau('TD-264772/0-01-00')
    Assert-EE (!$current.Tem[0].CoTheIn) 'A3: taken reels are lookup only'
    $remaining = $current.Tem[1]
    Assert-EE ($remaining.CoTheIn -and $remaining.RawQr -ceq $lot.Tem[1].RawQr -and $remaining.SoDau -eq 0 -and $remaining.SoCuoi -eq 300 -and $remaining.ChieuDai -eq 300) 'A3: converted reel prints current markers with the exact original QR, even across FIFO sources'

    $ordinary = $dbType::DocLotTonDau('E7-MB001/4-01-00')
    Assert-EE ($null -ne $ordinary -and !$ordinary.LaTonDau -and $ordinary.Tem.Count -eq 0) 'A3: existing production LOT is read-only without opening label printing'
    Write-Output 'PASS: opening stock, validation, multiple labels and existing B3 take/cut'
}

function Test-TonDauEdit {
    $dbType = [DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]
    $receipt = $dbType::TaoTonDau('248808',1,(New-Cuon 3 400),'worker')
    $details = $dbType::LayThongTinCuonDay($receipt)
    $source = $details[0].TTCuonDay_ID
    $model = New-Object DG_TonKhoBTP_v02.Models.NhapKho_Model -Property @{GhiChu='corrected'}
    $details[0].SoCuon = 2
    $details[0].TongChieuDai = 380
    $dbType::CapNhatNhapKho($receipt,0,0,$model,$details,$true)
    $lot = $dbType::DocLotTonDau('TD-248808/0-01-00')
    $tp = $lot.TTThanhPhamId
    Assert-EE ($lot.ChiTietNhap.TTCuonDay_ID -eq $source -and $lot.Tem.Count -eq 2 -and $lot.Tem[0].ChieuDai -eq 380) 'B1: in-place correction changes the printed whole specification'
    Assert-EE ((Get-EEScalar "SELECT ChieuDaiSau FROM TTThanhPham WHERE id=$tp") -eq 0) 'B1: opening stock never adds unimported meters'
    Assert-EE ((Get-EEScalar "SELECT TongChieuDai FROM TTNhapKhoTP WHERE id=$receipt") -eq 1200) 'B1: original receipt meter snapshot stays available'

    Invoke-EESql 'INSERT INTO KeHoachHangQuyCachCuonChan(id,KeHoachHang_ID,ChieuDai1Cuon,SoLuongCuonCanLay) VALUES(91,40,380,2)'
    $details[0].TongChieuDai = 400
    Assert-Rejected { $dbType::CapNhatNhapKho($receipt,0,0,$model,$details,$true) } 'B1: changing length must not remove stock held for that length'
    Assert-Rejected { $dbType::XoaMotDong($receipt) } 'B1: deletion must not remove stock held for that length'
    Invoke-EESql 'DELETE FROM KeHoachHangQuyCachCuonChan WHERE id=91'

    $raw = $lot.Tem[0].RawQr
    Invoke-EESql @"
INSERT INTO LichSuLayCuon(id,KeHoachHang_ID,TTCuonDay_ID,QuyCachCuonChan_ID,SoLuong,NguoiThucHien) VALUES(910,40,30,80,1,'worker');
INSERT INTO B3QrSuDung(RawQr,TrangThai,LichSuLayCuon_ID,NguoiThucHien) VALUES('$raw','DA_LAY_NGUYEN',910,'worker');
"@
    $details = $dbType::LayThongTinCuonDay($receipt)
    Assert-EE ($details[0].CoLichSuDownstream) 'B1: a used QR locks the issuing LOT even when stock was booked to another source'
    $details[0].SoCuon = 1
    Assert-Rejected { $dbType::CapNhatNhapKho($receipt,0,0,$model,$details,$true) } 'B1: used QR blocks changing quantity'
    Assert-Rejected { $dbType::XoaMotDong($receipt) } 'B1: used QR blocks deleting the issued LOT'

    $unused = $dbType::TaoTonDau('248809',1,(New-Cuon 1 400),'worker')
    $unusedTp = $dbType::DocLotTonDau('TD-248809/0-01-00').TTThanhPhamId
    Invoke-EESql "CREATE TABLE TonDauTestReference(TTThanhPham_ID INTEGER REFERENCES TTThanhPham(id) ON DELETE CASCADE); INSERT INTO TonDauTestReference VALUES($unusedTp);"
    Assert-Rejected { $dbType::XoaMotDong($unused) } 'B1: unrelated references block deleting a generated source'
    Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM TTNhapKhoTP WHERE id=$unused") -eq 1) 'B1: rejected deletion rolls back the receipt'
    Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM TonDauTestReference') -eq 1) 'B1: rejects deletion instead of cascading to another business table'
    Invoke-EESql 'DELETE FROM TonDauTestReference'

    Invoke-EESql "CREATE TABLE TTNVL(TTThanhPham_ID INTEGER REFERENCES TTThanhPham(id), BinNVL TEXT); INSERT INTO TTNVL VALUES(10,'TD-248809/0-01-00');"
    Assert-Rejected { $dbType::XoaMotDong($unused) } 'B1: a production record referencing the opening stock by MaBin prevents deletion'
    Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM TTNhapKhoTP WHERE id=$unused") -eq 1) 'B1: keeps the receipt when a business link uses its LOT text'
    Invoke-EESql 'DELETE FROM TTNVL'

    $dbType::XoaMotDong($unused)
    Assert-EE ($null -eq $dbType::DocLotTonDau('TD-248809/0-01-00')) 'B1: removes an unreferenced generated source when cancelling'

    $old = $dbType::TaoTonDau('248810',1,(New-Cuon 1 400),'worker')
    $oldTp = $dbType::DocLotTonDau('TD-248810/0-01-00').TTThanhPhamId
    $oldDetails = $dbType::LayThongTinCuonDay($old)
    # Keep the parent ID advancing in this fixture, as AUTOINCREMENT does in QLSX.
    Invoke-EESql "INSERT INTO TTThanhPham(DanhSachSP_ID,MaBin,NhapKho,Temp) VALUES(1,'DRAFT-HIGHER-ID',0,1)"
    $dbType::XoaMotDong($old)
    $replacement = $dbType::TaoTonDau('248811',1,(New-Cuon 1 400),'worker')
    Assert-EE ($old -eq $replacement) 'B1: SQLite reuses the last receipt ID'
    Assert-Rejected { $dbType::CapNhatNhapKho($old,$oldTp,0,$model,$oldDetails,$false) } 'B1: an open form cannot update a different LOT after receipt ID reuse'
    Assert-Rejected { $dbType::XoaMotDong($old,$oldTp) } 'B1: an open form cannot delete a different LOT after receipt ID reuse'
    Assert-EE ($dbType::DocLotTonDau('TD-248811/0-01-00').NhapKhoId -eq $replacement) 'B1: the replacement receipt remains available'

    $partial = $dbType::TaoTonDau('E8-PART1/4-03',1,(New-Cuon 1 100 0 100 1),'worker')
    $details = $dbType::LayThongTinCuonDay($partial)
    $details[0].soCuoi = 40
    $details[0].TongChieuDai = 40
    $dbType::CapNhatNhapKho($partial,0,0,$model,$details,$true)
    Assert-EE ($dbType::DocLotTonDau('E8-PART1/4-03').Tem[0].SoCuoi -eq 40) 'B1: partial corrections update current partial stock in place'
    Write-Output 'PASS: opening receipt update, FIFO QR protection, referenced and unreferenced deletion'
}

function Wait-TonDauUI([scriptblock]$condition, [string]$message) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        [Windows.Forms.Application]::DoEvents()
        if (& $condition) { return }
        Start-Sleep -Milliseconds 25
    } while ($timer.ElapsedMilliseconds -lt 4500)
    throw "ASSERT: $message"
}

function Test-TonDauUI([string]$db) {
    $login = New-Object DG_TonKhoBTP_v02.Models.LoginResult
    $login.Success=$true; $login.UserId=1; $login.UserName='worker'
    $login.RolesDict[[RoleNames]::Wh]='Kho'
    [DG_TonKhoBTP_v02.Models.UserContext]::Set($login)
    $form = New-Object DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.NhapKho.Frm_TaoTonDau
    try {
        $form.Show()
        [Windows.Forms.Application]::DoEvents()
        $controls = @{}
        foreach ($name in @('cbxLOT','cbxLoaiCuon','cbxKichThuocLo','cbxTimTenSP','tbxMaSP','cbxCuonTrongLot','nbrSoDau','nbrSoCuoi','nbrSLCuon','nbrChieuDai1C','btnLuu','btnIn','lblTrangThai')) {
            $found = $form.Controls.Find($name,$true)
            Assert-EE ($found.Length -eq 1) "C1: control $name exists on the actual form"
            $controls[$name] = $found[0]
        }
        $flags = [Reflection.BindingFlags]'NonPublic,Instance'
        $confirm = $form.GetType().GetMethod('XacNhanLot',$flags)
        Assert-EE ($controls.cbxKichThuocLo.Items.Count -eq 1) 'C1: load only active packaging sizes'
        $controls.cbxLOT.Text='E8-LE2/4-01'
        $null = $confirm.Invoke($form,[object[]]@('E8-LE2/4-01',$false))
        $controls.cbxLoaiCuon.SelectedIndex=0
        $controls.nbrSoDau.Value=1350
        $controls.nbrSoCuoi.Value=1000
        Assert-EE (!$controls.nbrSLCuon.Enabled -and $controls.nbrSLCuon.Value -eq 1 -and $controls.nbrChieuDai1C.Value -eq 350 -and $controls.cbxKichThuocLo.Enabled) 'C1: partial mode locks quantity and calculates the positive difference'

        $controls.cbxLOT.Text='264772'
        $null = $confirm.Invoke($form,[object[]]@('264772',$false))
        Assert-EE ($controls.cbxLOT.Text -ceq 'TD-264772/0-01-00' -and !$controls.cbxLoaiCuon.Enabled -and !$controls.nbrSoDau.Enabled -and $controls.nbrSLCuon.Enabled) 'C1: numeric LOT selects and locks full mode'
        $null = $confirm.Invoke($form,[object[]]@($controls.cbxLOT.Text,$false))
        Assert-EE (!$controls.cbxLoaiCuon.Enabled -and $controls.nbrSLCuon.Enabled) 'C1: confirming the auto-completed LOT again preserves its full mode'
        $comboType = [Windows.Forms.ComboBox]
        $controls.cbxTimTenSP.Text='Cap CV 1x6'
        $null = $comboType.GetMethod('OnTextUpdate',$flags).Invoke($controls.cbxTimTenSP,@([EventArgs]::Empty))
        Wait-TonDauUI { $controls.cbxTimTenSP.Items.Count -eq 1 } 'C1: product suggestions use the catalog provider'
        $controls.cbxTimTenSP.SelectedIndex=0
        $null = $comboType.GetMethod('OnSelectionChangeCommitted',$flags).Invoke($controls.cbxTimTenSP,@([EventArgs]::Empty))
        Assert-EE ($controls.tbxMaSP.Text -eq 'CV6') 'C1: choosing the product fills its code'
        $controls.nbrSLCuon.Value=4
        $controls.nbrChieuDai1C.Value=400
        $controls.btnLuu.PerformClick()
        Wait-TonDauUI { $form.DaLuu -and $controls.cbxLOT.Enabled -and $controls.cbxCuonTrongLot.Items.Count -eq 4 } 'C1: the real Save button commits and loads the four labels'
        Assert-EE (!$controls.btnLuu.Enabled) 'C1: saved LOT is in reprint-only mode'

        $lot = [DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]::DocLotTonDau('TD-264772/0-01-00')
        $raw = $lot.Tem[1].RawQr
        $tp = $lot.TTThanhPhamId
        $source = $lot.ChiTietNhap.TTCuonDay_ID
        Invoke-EESql @"
INSERT INTO TonCuonLe(id,MaCuon,TTThanhPham_ID,TTCuonDay_ID,SoDau,SoCuoi) VALUES(92,'$raw',$tp,$source,0,300);
INSERT INTO B3QrSuDung(RawQr,TrangThai,TonCuonLe_ID,NguoiThucHien) VALUES('$raw','DA_CHUYEN_LE',92,'worker');
"@
        $null = $confirm.Invoke($form,[object[]]@('264772',$false))
        $controls.cbxCuonTrongLot.SelectedIndex=1
        $lot = [DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]::DocLotTonDau('TD-264772/0-01-00')
        $selected = $controls.cbxCuonTrongLot.SelectedItem
        Assert-EE ($controls.nbrSLCuon.Value -eq 1 -and $controls.nbrSoCuoi.Value -eq 300 -and $controls.nbrChieuDai1C.Value -eq 300 -and $controls.btnIn.Enabled) "C1: choosing the second label shows updated partial stock (qty $($controls.nbrSLCuon.Value), end $($controls.nbrSoCuoi.Value), length $($controls.nbrChieuDai1C.Value), print $($controls.btnIn.Enabled), selected $($selected.TenHienThi), loaded $($lot.Tem[1].TenHienThi))"
        $print = $form.GetType().GetMethod('TaoMauTem',[Reflection.BindingFlags]'Static,NonPublic').Invoke($null,@($lot,$lot.Tem[1]))
        Assert-EE ($print.MaBin -ceq $raw -and $print.Lot -ceq $lot.MaBin -and $print.ChieuDai -eq '300' -and $print.GhiChu.Contains('300')) 'C1: printed model keeps the QR with the current physical data'

        $controls.cbxLOT.Text='264773'
        $null = $confirm.Invoke($form,[object[]]@('264773',$false))
        Assert-EE ($controls.cbxCuonTrongLot.Items.Count -eq 0 -and $controls.nbrSoCuoi.Value -eq 0) 'C1: changing LOT clears the previous chosen reel'

        $settingsType = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Properties.Settings',$true)
        $settings = $settingsType.GetProperty('Default').GetValue($null)
        $originalPrinter = $settings.PrinterName
        try {
            $settings.PrinterName = 'TaoTonDau.Tests.Missing.' + [Guid]::NewGuid().ToString('N')
            $device = New-Object Drawing.Printing.PrinterSettings
            $device.PrinterName = $settings.PrinterName
            Assert-EE (!$device.IsValid) 'C1: the test printer must be intentionally absent'

            $controls.cbxTimTenSP.Text='Cap CV 1x6'
            $null = $comboType.GetMethod('OnTextUpdate',$flags).Invoke($controls.cbxTimTenSP,@([EventArgs]::Empty))
            Wait-TonDauUI { $controls.cbxTimTenSP.Items.Count -eq 1 } 'C1: catalog can be selected for another LOT'
            $controls.cbxTimTenSP.SelectedIndex=0
            $null = $comboType.GetMethod('OnSelectionChangeCommitted',$flags).Invoke($controls.cbxTimTenSP,@([EventArgs]::Empty))
            $controls.nbrSLCuon.Value=1
            $controls.nbrChieuDai1C.Value=200
            $controls.btnIn.PerformClick()
            Wait-TonDauUI { $controls.cbxLOT.Enabled -and !$controls.btnLuu.Enabled } 'C1: Save and Print keeps the committed receipt after printer failure'
            Assert-EE ($controls.lblTrangThai.Text.StartsWith('Đã nhập kho.') -and $controls.btnIn.Enabled) 'C1: printer failure leaves the LOT in reprint mode with a saved status'

            $dbType = [DG_TonKhoBTP_v02.Database.ChatLuong.NhapKho_DB]
            $partialLot = 'E8-REUSE/4-03'
            $oldReceipt = $dbType::TaoTonDau($partialLot,1,(New-Cuon 1 100 0 100 1),'worker')
            $null = $confirm.Invoke($form,[object[]]@($partialLot,$false))
            Assert-EE ($controls.nbrSoCuoi.Value -eq 100 -and $controls.btnIn.Enabled) 'C1: selected partial is printable'
            Invoke-EESql "INSERT INTO TTThanhPham(DanhSachSP_ID,MaBin,NhapKho,Temp) VALUES(1,'DRAFT-HIGHER-ID',0,1)"
            $dbType::XoaMotDong($oldReceipt)
            $null = $dbType::TaoTonDau($partialLot,1,(New-Cuon 1 80 0 80 1),'worker')
            $controls.btnIn.PerformClick()
            Wait-TonDauUI { $controls.cbxLOT.Enabled } 'C1: reprint completes after a source replacement'
            Assert-EE ($controls.lblTrangThai.Text.Contains('phiếu nhập khác')) 'C1: a reused partial QR must not print from the stale selection'
        }
        finally { $settings.PrinterName = $originalPrinter }

        Write-Output 'PASS: WinForms LOT lookup, type controls, product suggestion, real save and reprint data'
    }
    finally { $form.Dispose() }
}

if ($Suite -in @('Data','All')) {
    $db = New-TonDauFixture
    try { Test-TonDauData $db }
    finally { Close-ExecutionEditFixture $db }
}
if ($Suite -in @('Edit','All')) {
    $db = New-TonDauFixture
    try { Test-TonDauEdit }
    finally { Close-ExecutionEditFixture $db }
}
if ($Suite -in @('UI','All')) {
    $db = New-TonDauFixture
    $databaseHelper = [DG_TonKhoBTP_v02.Database.DatabaseHelper]
    $savedConnection = $databaseHelper::_connStr
    $databaseHelper::SetDatabasePath($db)
    try { Test-TonDauUI $db }
    finally {
        $databaseHelper::_connStr = $savedConnection
        Close-ExecutionEditFixture $db
    }
}
