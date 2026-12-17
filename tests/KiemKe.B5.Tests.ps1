# Kiem thu B5 bao cao ton kho thanh pham (spec kiem ke 2026-12-17 muc 6.2, 6.5; TC2, TC11; Review Focus 1):
# bang tim kiem (LayChiTietTonAsync), chi tiet (ChiTiet.Nguon) va Excel (LayTonKhoExcelTheoLoc) cung mot con so khi co
# phieu KIEM_KE so cuon am; bo loc het ton quyet dinh theo nhom Lot; nhom am / mau thuan chuyen le co canh bao.
# Moi ca dung fixture tam rieng (ExecutionEdit + migration kiem ke). -Only <ten ca> chi chay mot ca.
param([string]$TestAssemblyPath, [string]$Only)
$ErrorActionPreference = 'Stop'
$script:Only = $Only
. (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath

$script:DbT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.BC_TonKho_DB', $true)
$script:KindT = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Models.Kho.TonKho.BCTonKho_LoaiTimKiem', $true)
$script:SF = [Reflection.BindingFlags]'Static,NonPublic'
$script:IF = [Reflection.BindingFlags]'Instance,NonPublic'

# Chu tieng Viet dung bang ma (file ASCII de PowerShell 5.1 doc dung khi khong co BOM).
$script:S_Cuon = 'Cu' + [char]0x1ED9 + 'n'                                                     # Cuon
$script:S_TonThoAm = 't' + [char]0x1ED3 + 'n th' + [char]0x00F4 + ' ' + [char]0x00E2 + 'm'      # ton tho am
$script:S_MauThuan = 'm' + [char]0x00E2 + 'u thu' + [char]0x1EAB + 'n'                          # mau thuan
$script:S_KhongHopLe = 'kh' + [char]0x00F4 + 'ng h' + [char]0x1EE3 + 'p l' + [char]0x1EC7       # khong hop le
$script:S_NhieuLichSu = 'nhi' + [char]0x1EC1 + 'u l' + [char]0x1ECB + 'ch s' + [char]0x1EED     # nhieu lich su
$script:S_NhapThuong = 'nh' + [char]0x1EAD + 'p th' + [char]0x01B0 + [char]0x1EDD + 'ng'        # nhap thuong
$script:S_LonHon = 'l' + [char]0x1EDB + 'n h' + [char]0x01A1 + 'n'                              # lon hon (dat truoc > thuc te)

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ("$Actual" -cne "$Expected") { throw "ASSERT: $Message expected [$Expected], got [$Actual]" }
}
function Assert-True($Cond, [string]$Message) { if (-not $Cond) { throw "ASSERT: $Message" } }
function Test-Contains([string]$Text, [string]$Part) { return ("$Text").ToLowerInvariant().Contains($Part.ToLowerInvariant()) }

function Invoke-Case([string]$Name, [scriptblock]$Body) {
    if ($script:Only -and $Name -cne $script:Only) { return }
    $path = New-KiemKeFixture
    # Excel B5 doc ten khong dau cua san pham (giong UC_BCTonKho.RowDetails.Tests).
    Invoke-EESql 'ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;'
    try { & $Body } finally { Close-KiemKeFixture $path }
    Write-Output "PASS $Name"
}

function Invoke-Db([string]$Method, [object[]]$Arguments) {
    try { return , $script:DbT.GetMethod($Method, $script:SF).Invoke($null, $Arguments) }
    catch { if ($_.Exception.InnerException) { throw $_.Exception.InnerException }; throw }
}

# Dong Excel cuon chan cua SP (kemChiTiet, gomHetTon).
function Get-Excel([long]$Sp, [bool]$All = $false, [bool]$ChiTiet = $true) {
    $rows = @(Invoke-Db 'LayTonKhoExcelTheoLoc' @($ChiTiet, $All))[0]
    return @($rows | Where-Object { $_.DanhSachMaSPId -eq $Sp })
}
function Get-ExcelCuon([long]$Sp, [long]$QuyCach, [bool]$All = $false, [bool]$ChiTiet = $true) {
    return @(Get-Excel $Sp $All $ChiTiet | Where-Object { $_.Loai -ceq $script:S_Cuon -and $_.ChieuDaiMoiCuon -eq $QuyCach })
}

# Dong tim kiem theo ten san pham (nhu o tim kiem UC_BCTonKho).
function Get-Search([long]$Sp, [bool]$All = $false) {
    $task = Invoke-Db 'LayChiTietTonAsync' @([Enum]::ToObject($script:KindT, 2), $null, "SP kiem ke $Sp", $All, [Threading.CancellationToken]::None)
    return @($task.GetAwaiter().GetResult().Dong)
}
function Get-SearchChan([long]$Sp, [bool]$All = $false) {
    return @(Get-Search $Sp $All | Where-Object { $_.Kieu.ToString() -eq 'CuonChan' })
}
function ConvertTo-BaoCao($Row) { return $Row.GetType().GetMethod('TaoDongBaoCao', $script:IF).Invoke($Row, @()) }

# Tong 5 chi tieu (ton nguon/luu kho/tong/dat truoc/kha dung) cua dong tim kiem sau TaoDongBaoCao.
function Get-SearchTotals($Rows) {
    [decimal]$a = 0; [decimal]$b = 0; [decimal]$c = 0; [decimal]$d = 0; [decimal]$e = 0
    foreach ($r in $Rows) {
        $x = ConvertTo-BaoCao $r
        $a += $x.ChieuDaiTonThucTe; $b += $x.ChieuDaiLuuKho; $c += $x.ChieuDaiTongTon; $d += $x.ChieuDaiTonDatTruoc; $e += $x.ChieuDaiTonKhaDung
    }
    return "$a/$b/$c/$d/$e"
}
function Get-ExcelTotals($Row) {
    return "$($Row.ChieuDaiTonThucTe)/$($Row.ChieuDaiLuuKho)/$($Row.ChieuDaiTongTon)/$($Row.ChieuDaiTonDatTruoc)/$($Row.ChieuDaiTonKhaDung)"
}
function Get-SumSoLuong($Rows) { [long]$s = 0; foreach ($r in $Rows) { $s += $r.SoLuong }; return $s }
function Get-SumNguon($Excel) { [long]$s = 0; foreach ($n in $Excel.ChiTiet.Nguon) { $s += $n.SoCuonGop }; return $s }

function Add-Nhap49([long]$SpId, [string]$Lot = '265081') {
    $phieu = @()
    $i = 1
    foreach ($so in @(7, 20, 20, 2)) { $phieu += Add-NhomChan -SpId $SpId -MaBin "E1-$Lot/$i-01-00" -QuyCach 200 -SoCuon $so; $i++ }
    return , $phieu
}
# Frm_ChiTietTonKho that (constructor internal nap du lieu, khong Show) va doc cac dong LOT cua luoi dgvChiTiet
# (dong co cot "Ke hoach" rong; dong lich su lay nguyen co ten "... / Lay nguyen" bi bo qua theo cot so 4).
Add-Type -AssemblyName System.Windows.Forms
function New-FormChiTiet($Dong) {
    if ($Dong -is [System.Management.Automation.PSObject]) { $Dong = $Dong.psobject.BaseObject }
    $t = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.UI.Frm_ChiTietTonKho', $false)
    if ($null -eq $t) { $t = @($script:EEAssembly.GetTypes() | Where-Object { $_.Name -eq 'Frm_ChiTietTonKho' })[0] }
    $ctor = $t.GetConstructor($script:IF, $null, [type[]]@($Dong.GetType()), $null)
    return $ctor.Invoke(@($Dong))
}
function Get-FormLot($Form) {
    $grid = $Form.GetType().GetField('dgvChiTiet', $script:IF).GetValue($Form)
    $out = @()
    foreach ($row in $grid.Rows) {
        if ("$($row.Cells[4].Value)" -ne '') { continue }
        $so = [long]::Parse(("$($row.Cells[1].Value)" -replace '[^0-9\-]', ''))
        $out += [pscustomobject]@{ Lot = "$($row.Cells[0].Value)"; SoCuon = $so; DatTruoc = "$($row.Cells[3].Value)" }
    }
    return $out
}

function Set-LayDaXuat([long]$Id) {
    $null = Invoke-KKScalar 'UPDATE LichSuLayCuon SET FlgXuatKho=1,NguoiXacNhanXuat=''qa'',ThoiGianXuatKho=''2026-12-16T00:00:00Z'' WHERE id=@id' @{ '@id' = $Id }
}

Invoke-Case 'TC11_tong_chi_tiet_excel_deu_45' {
    $null = Add-Nhap49 9101
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon -4
    $excel = @(Get-ExcelCuon 9101 200)
    Assert-Equal $excel.Count 1 'TC11 mot dong Excel gop quy cach'
    Assert-Equal $excel[0].SoCuon 45 'TC11 Excel so cuon'
    Assert-Equal $excel[0].ChieuDaiTonThucTe 9000 'TC11 Excel ton nguon'
    Assert-Equal $excel[0].ChieuDaiTonKhaDung 9000 'TC11 Excel kha dung'
    Assert-Equal $excel[0].LaBatThuong $false "TC11 Excel khong bat thuong: $($excel[0].CanhBao)"
    Assert-Equal (Get-SumNguon $excel[0]) 45 'TC11 tong nguon chi tiet'
    $lot = @($excel[0].ChiTiet.LotGop); [long]$lotSum = 0; foreach ($l in $lot) { $lotSum += $l.SoCuon }
    Assert-Equal $lotSum 45 'TC11 tong LOT gop chi tiet'
    $plain = @(Get-ExcelCuon 9101 200 $false $false)
    Assert-Equal $plain[0].SoCuon 45 'TC11 Excel khong chi tiet'
    $search = @(Get-SearchChan 9101)
    Assert-Equal $search.Count 5 'TC11 tim kiem hien du 5 nguon (ca phieu am)'
    Assert-Equal (Get-SumSoLuong $search) 45 'TC11 tim kiem tong so cuon'
    Assert-Equal (Get-SearchTotals $search) (Get-ExcelTotals $excel[0]) 'TC11 tim kiem == Excel (5 chi tieu)'
    Assert-Equal @($search | Where-Object { $_.LaBatThuong }).Count 0 "TC11 tim kiem khong bat thuong: $(($search | ForEach-Object { $_.LyDoBatThuong }) -join ' | ')"
    $kk = @($search | Where-Object { $_.LaNguonKiemKe })
    Assert-Equal $kk.Count 1 'TC11 mot nguon kiem ke'
    Assert-Equal $kk[0].SoLuong -4 'TC11 nguon kiem ke giu dau'
    Assert-Equal @($search | Where-Object { $_.KhoaLot -cne '265081' }).Count 0 'TC11 khoa Lot cua moi nguon'

    # Man hinh chi tiet that (Frm_ChiTietTonKho, tao khong hien thi): luoi LOT cua dong Excel cong lai 45,
    # Bin co phieu kiem ke -4 hien 3 (7 - 4), khong phai 7.
    $form = New-FormChiTiet $excel[0]
    try {
        $lots = @(Get-FormLot $form)
        [long]$formSum = 0; foreach ($l in $lots) { $formSum += $l.SoCuon }
        Assert-Equal $formSum 45 'TC11 luoi LOT Frm_ChiTietTonKho cong lai 45'
        Assert-Equal (@($lots | Where-Object { $_.Lot -ceq 'E1-265081/1-01-00' })[0].SoCuon) 3 'TC11 luoi LOT: Bin co phieu kiem ke -4 hien 3'
        Assert-Equal $lots.Count 4 'TC11 luoi LOT: 4 Bin'
    } finally { $form.Dispose() }
    # Drill-down dong tim kiem cua phieu kiem ke: luoi hien -4 (khong phai "khong co nguon dang gop ton").
    $dongKk = Invoke-Db 'LayChiTietDongTimKiem' @($kk[0].psobject.BaseObject)
    Assert-Equal $dongKk.ChieuDaiTonThucTe -800 'TC11 chi tiet phieu kiem ke: -800 m'
    $form = New-FormChiTiet $dongKk
    try {
        $lots = @(Get-FormLot $form)
        Assert-Equal $lots.Count 1 'TC11 chi tiet phieu kiem ke: luoi LOT khong rong'
        Assert-Equal "$($lots[0].Lot)/$($lots[0].SoCuon)" 'E1-265081/1-01-00/-4' 'TC11 chi tiet phieu kiem ke: -4 cuon'
    } finally { $form.Dispose() }
}

Invoke-Case 'Chi_tiet_dat_truoc_FIFO_chi_vao_nguon_duong' {
    $null = Add-Nhap49 9109
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon -4
    # Ke hoach ACTIVE giu 9 cuon quy cach 200.
    $kh = Get-KKNextId 'KeHoach'
    $null = Invoke-KKScalar 'INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id,TrangThai) VALUES(@id,''KH-B5-FIFO'',''2026-12-16'',1,''ACTIVE'')' @{ '@id' = $kh }
    $hang = Get-KKNextId 'KeHoachHang'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID,SoLuongCuonCanLay) VALUES(@id,@kh,9109,0)' @{ '@id' = $hang; '@kh' = $kh }
    $qc = Get-KKNextId 'KeHoachHangQuyCachCuonChan'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachHangQuyCachCuonChan(id,KeHoachHang_ID,ChieuDai1Cuon,SoLuongCuonCanLay) VALUES(@id,@h,200,9)' @{ '@id' = $qc; '@h' = $hang }
    $excel = @(Get-ExcelCuon 9109 200)
    Assert-Equal $excel[0].ChieuDaiTonDatTruoc 1800 'FIFO: dat truoc 9 x 200'
    $kq = $excel[0].ChiTiet.GetType().GetMethod('TinhLotGop', $script:IF).Invoke($excel[0].ChiTiet, @([decimal]9, $true))
    [decimal]$phanBo = 0; foreach ($l in $kq.Item1) { $phanBo += $l.DatTruocDuKien }
    Assert-Equal $phanBo 9 'FIFO: phan bo du 9 cuon vao nguon duong'
    Assert-Equal $kq.Item2 0 'FIFO: khong con phan chua phan bo'
    # Nguon 1 (7 cuon, nhap truoc) nhan 7, nguon 2 nhan 2; phieu kiem ke -4 khong nhan.
    Assert-Equal (@($kq.Item1 | ForEach-Object { "$($_.MaBin)=$($_.SoCuon):$($_.DatTruocDuKien)" }) -join ',') 'E1-265081/1-01-00=3:7,E1-265081/2-01-00=20:2,E1-265081/3-01-00=20:0,E1-265081/4-01-00=2:0' 'FIFO: LOT va phan bo'
    $form = New-FormChiTiet $excel[0]
    try {
        $lots = @(Get-FormLot $form)
        [long]$formSum = 0; foreach ($l in $lots) { $formSum += $l.SoCuon }
        Assert-Equal $formSum 45 'FIFO: luoi LOT cong lai 45'
        Assert-True ($lots[1].DatTruoc -like '*2*') "FIFO: luoi hien du kien cua Bin 2: $($lots[1].DatTruoc)"
    } finally { $form.Dispose() }
}

Invoke-Case 'TC2_kiem_52_deu_52' {
    $null = Add-Nhap49 9102
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon 3
    $excel = @(Get-ExcelCuon 9102 200)
    Assert-Equal $excel[0].SoCuon 52 'TC2 Excel'
    Assert-Equal $excel[0].LaBatThuong $false 'TC2 Excel khong bat thuong'
    Assert-Equal (Get-SumNguon $excel[0]) 52 'TC2 chi tiet'
    $search = @(Get-SearchChan 9102)
    Assert-Equal (Get-SumSoLuong $search) 52 'TC2 tim kiem'
    Assert-Equal (Get-SearchTotals $search) (Get-ExcelTotals $excel[0]) 'TC2 tim kiem == Excel'
}

Invoke-Case 'Loc_het_ton_khong_lam_mat_dong_am' {
    $p = Add-Nhap49 9103
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon -4
    $lay = @((Add-LayNguyen $p[0] 7), (Add-LayNguyen $p[1] 20), (Add-LayNguyen $p[2] 18))
    # Nhom tong 0 (nguon duong rieng con 4) nhung con 45 cuon cho xuat: hien ca nhom, chi tiet cong lai dung tong nhom.
    $search = @(Get-SearchChan 9103)
    Assert-Equal (Get-SumSoLuong $search) 0 'Loc: tong cac dong hien thi == tong nhom (khong hien +4 ma an -4)'
    Assert-True (@($search | Where-Object { $_.SoLuong -lt 0 }).Count -eq 1) 'Loc: dong kiem ke am van hien khi nhom con luu kho'
    $excel = @(Get-ExcelCuon 9103 200)
    Assert-Equal $excel.Count 1 'Loc: Excel con dong (luu kho > 0)'
    Assert-Equal $excel[0].SoCuon 0 'Loc: Excel tong nhom 0'
    Assert-Equal (Get-SearchTotals $search) (Get-ExcelTotals $excel[0]) 'Loc: tim kiem == Excel'
    # Xuat het hang cho: nhom het sach (tong 0, khong bat thuong) bi an ca nhom.
    foreach ($id in $lay) { Set-LayDaXuat $id }
    Assert-Equal @(Get-SearchChan 9103).Count 0 'Loc: nhom het sach bi an ca nhom (tim kiem)'
    Assert-Equal @(Get-ExcelCuon 9103 200).Count 0 'Loc: nhom het sach bi an (Excel)'
    $all = @(Get-SearchChan 9103 $true)
    Assert-Equal $all.Count 5 'Loc: gomHetTon hien du'
    Assert-Equal (Get-SumSoLuong $all) 0 'Loc: gomHetTon tong 0'
    $excelAll = @(Get-ExcelCuon 9103 200 $true)
    Assert-Equal $excelAll.Count 1 'Loc: gomHetTon Excel co dong'
    Assert-Equal (Get-SearchTotals $all) (Get-ExcelTotals $excelAll[0]) 'Loc: gomHetTon tim kiem == Excel'
}

Invoke-Case 'Nhom_am_co_canh_bao_ton_tho_am' {
    $null = Add-NhomChan -SpId 9104 -MaBin 'E1-265090/1-01-00' -QuyCach 200 -SoCuon 5
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265090/1-01-00') -QuyCach 200 -SoCuon -10
    $excel = @(Get-ExcelCuon 9104 200)
    Assert-Equal $excel.Count 1 'Nhom am: Excel van hien'
    Assert-Equal $excel[0].SoCuon -5 'Nhom am: so am that'
    Assert-Equal $excel[0].ChieuDaiTonThucTe -1000 'Nhom am: ton nguon am that'
    Assert-True (Test-Contains $excel[0].CanhBao $script:S_TonThoAm) "Nhom am: Excel canh bao ton tho am: $($excel[0].CanhBao)"
    Assert-Equal $excel[0].ChieuDaiTonKhaDung 0 'Nhom am: kha dung bao cao = 0'
    Assert-True (-not (Test-Contains $excel[0].CanhBao $script:S_LonHon)) 'Nhom am: khong bao nhu thieu dat truoc / ton am kha dung'
    $search = @(Get-SearchChan 9104)
    Assert-Equal $search.Count 2 'Nhom am: tim kiem hien ca nhom'
    foreach ($r in $search) { Assert-True (Test-Contains $r.LyDoBatThuong $script:S_TonThoAm) "Nhom am: dong tim kiem canh bao ton tho am: $($r.LyDoBatThuong)" }
    $kk = @($search | Where-Object { $_.LaNguonKiemKe })[0]
    Assert-True (-not (Test-Contains $kk.LyDoBatThuong $script:S_KhongHopLe)) "Nhom am: phieu kiem ke am khong bi bao loi nhap: $($kk.LyDoBatThuong)"
    foreach ($r in $search) { Assert-True ((ConvertTo-BaoCao $r).ChieuDaiTonKhaDung -ge 0) 'Nhom am: khong dong nao hien kha dung am' }
    Assert-Equal (Get-SearchTotals $search) (Get-ExcelTotals $excel[0]) 'Nhom am: tim kiem == Excel'
}

Invoke-Case 'Nguon_thuong_am_va_lineage_hong_van_canh_bao' {
    $a = Add-NhomChan -SpId 9105 -MaBin 'E1-265091/1-01-00' -QuyCach 200 -SoCuon 10
    $b = Add-NhomChan -SpId 9105 -MaBin 'E1-265091/2-01-00' -QuyCach 200 -SoCuon -1
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265091/1-01-00') -QuyCach 200 -SoCuon -2
    # Reel lech TTThanhPham (lineage hong): khong tinh chuyen le, hien thanh cuon le mo coi co canh bao.
    $le = Add-ChuyenLe $a -CoLichSu -TtThanhPhamId ([long](Get-KKTpId 'E1-265091/2-01-00'))
    $cdB = Get-KKCuonDayId $b
    $search = @(Get-Search 9105)
    $thuong = @($search | Where-Object { $_.TTCuonDayId -eq $cdB -and $_.Kieu.ToString() -eq 'CuonChan' })[0]
    Assert-True ($thuong.LaBatThuong -and (Test-Contains $thuong.LyDoBatThuong $script:S_KhongHopLe)) "Nguon thuong am van bao loi: $($thuong.LyDoBatThuong)"
    $kk = @($search | Where-Object { $_.LaNguonKiemKe })[0]
    Assert-True (-not (Test-Contains $kk.LyDoBatThuong $script:S_KhongHopLe)) "Nguon kiem ke am khong bao loi nhap: $($kk.LyDoBatThuong)"
    $reel = @($search | Where-Object { $_.TonCuonLeId -eq $le })[0]
    Assert-True ($null -ne $reel -and $reel.LaBatThuong) 'Reel lineage hong van canh bao (tim kiem)'
    $excel = @(Get-ExcelCuon 9105 200)
    Assert-True (Test-Contains $excel[0].CanhBao "TTCuonDay #$cdB") "Excel canh bao nguon thuong am: $($excel[0].CanhBao)"
    Assert-True (Test-Contains $excel[0].CanhBao $script:S_NhapThuong) "Excel canh bao nhom co nguon nhap thuong am: $($excel[0].CanhBao)"
    $cdKk = $kk.TTCuonDayId
    Assert-True (-not (Test-Contains $excel[0].CanhBao "TTCuonDay #$cdKk")) "Excel khong canh bao nguon kiem ke am: $($excel[0].CanhBao)"
    $reelExcel = @(Get-Excel 9105 | Where-Object { $_.TonCuonLeId -eq $le })[0]
    Assert-True ($null -ne $reelExcel -and $reelExcel.LaBatThuong) 'Reel lineage hong van canh bao (Excel)'
    Assert-Equal $excel[0].SoCuon 7 'Nguon thuong am: Excel so cuon co dau 10-1-2'
    Assert-Equal (Get-SumSoLuong @(Get-SearchChan 9105)) 7 'Nguon thuong am: tim kiem so cuon co dau'
}

Invoke-Case 'Mau_thuan_49_10_6_5_bao_mau_thuan' {
    $p = Add-NhomChan -SpId 9106 -MaBin 'E1-265092/1-01-00' -QuyCach 200 -SoCuon 49
    $null = Add-LayNguyen $p 10
    for ($i = 0; $i -lt 5; $i++) { $null = Add-ChuyenLe $p -CoLichSu }
    $null = Add-ChuyenLe $p
    $excel = @(Get-ExcelCuon 9106 200)
    Assert-Equal $excel.Count 1 'Mau thuan: Excel van hien dong'
    Assert-True (Test-Contains $excel[0].CanhBao $script:S_MauThuan) "Mau thuan: Excel bao mau thuan: $($excel[0].CanhBao)"
    Assert-True ($excel[0].SoCuon -ne 33 -and $excel[0].SoCuon -ne 34) "Mau thuan: Excel khong cong bo 33/34 (got $($excel[0].SoCuon))"
    Assert-Equal $excel[0].ChieuDaiTonKhaDung 0 'Mau thuan: kha dung 0'
    $search = @(Get-SearchChan 9106)
    Assert-True ($search.Count -ge 1) 'Mau thuan: tim kiem hien nguon'
    foreach ($r in $search) { Assert-True (Test-Contains $r.LyDoBatThuong $script:S_MauThuan) "Mau thuan: tim kiem bao mau thuan: $($r.LyDoBatThuong)" }
    $sum = Get-SumSoLuong $search
    Assert-True ($sum -ne 33 -and $sum -ne 34) "Mau thuan: tim kiem khong cong bo 33/34 (got $sum)"
    Assert-Equal (Get-SearchTotals $search) (Get-ExcelTotals $excel[0]) 'Mau thuan: tim kiem == Excel'
}

Invoke-Case 'Dem_chuyen_le_dung_COUNT_DISTINCT' {
    $p = Add-NhomChan -SpId 9107 -MaBin 'E1-265093/1-01-00' -QuyCach 200 -SoCuon 10
    $le = Add-ChuyenLe $p -CoLichSu
    # Lich su CUON_CHAN thu hai cua cung mot cuon (du lieu cu): van chi tinh mot cuon da chuyen le.
    $nhom = [long](Invoke-KKScalar 'SELECT KeHoachCatNhom_ID FROM KeHoachCatChiTiet ct JOIN LichSuCat lc ON lc.KeHoachCatChiTiet_ID=ct.id WHERE lc.TonCuonLe_ID=@le' @{ '@le' = $le })
    $ct = Get-KKNextId 'KeHoachCatChiTiet'
    $null = Invoke-KKScalar 'INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(@id,@n,1)' @{ '@id' = $ct; '@n' = $nhom }
    $lc = Get-KKNextId 'LichSuCat'
    $null = Invoke-KKScalar @'
INSERT INTO LichSuCat(id,KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,
    SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien)
VALUES(@id,@ct,@le,'CUON_CHAN',1,0,199,0,1,0,198,1,'QR-KK-DUP','qa')
'@ @{ '@id' = $lc; '@ct' = $ct; '@le' = $le }
    $excel = @(Get-ExcelCuon 9107 200)
    Assert-Equal $excel[0].SoCuon 9 'Dem DISTINCT: Excel 10 - 1'
    Assert-Equal @($excel[0].ChiTiet.Nguon)[0].SoCuonChuyenLe 1 'Dem DISTINCT: chi tiet Excel dem 1 cuon'
    Assert-True (Test-Contains $excel[0].CanhBao $script:S_NhieuLichSu) "Dem DISTINCT: Excel canh bao nhieu lich su: $($excel[0].CanhBao)"
    $search = @(Get-SearchChan 9107)
    Assert-Equal (Get-SumSoLuong $search) 9 'Dem DISTINCT: tim kiem 10 - 1'
    Assert-True (Test-Contains $search[0].LyDoBatThuong $script:S_NhieuLichSu) 'Dem DISTINCT: tim kiem canh bao nhieu lich su'
    $dong = Invoke-Db 'LayChiTietDongTimKiem' @($search[0].psobject.BaseObject)
    Assert-Equal @($dong.ChiTiet.Nguon)[0].SoCuonChuyenLe 1 'Dem DISTINCT: chi tiet dong tim kiem dem 1 cuon'
}

Invoke-Case 'Bo_loc_cbxKieuTon_va_tong_met_theo_quy_cach_khop' {
    $null = Add-Nhap49 9108
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon -4
    # Lot khac cung quy cach: 3 nhap, kiem ke -3 -> nhom 0, khong luu kho.
    $null = Add-NhomChan -SpId 9108 -MaBin 'E1-265082/1-01-00' -QuyCach 200 -SoCuon 3
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265082/1-01-00') -QuyCach 200 -SoCuon -3
    # Quy cach khac: 5 nhap, kiem ke -1 -> 4.
    $null = Add-NhomChan -SpId 9108 -MaBin 'E1-265081/9-01-00' -QuyCach 300 -SoCuon 5
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/9-01-00') -QuyCach 300 -SoCuon -1
    foreach ($all in @($false, $true)) {
        $excel = @(Get-Excel 9108 $all | Where-Object { $_.Loai -ceq $script:S_Cuon })
        $search = @(Get-SearchChan 9108 $all)
        $qcExcel = (@($excel | ForEach-Object { [long]$_.ChieuDaiMoiCuon } | Sort-Object) -join ',')
        $qcSearch = (@($search | ForEach-Object { [long]$_.ChieuDaiConLai } | Sort-Object -Unique) -join ',')
        Assert-Equal $qcSearch $qcExcel "Loc gom=${all}: cung tap quy cach"
        foreach ($row in $excel) {
            $q = [long]$row.ChieuDaiMoiCuon
            $nhom = @($search | Where-Object { $_.ChieuDaiConLai -eq $q })
            Assert-Equal (Get-SumSoLuong $nhom) $row.SoCuon "Loc gom=${all} quy cach ${q}: so cuon Excel == tong chi tiet"
            Assert-Equal (Get-SearchTotals $nhom) (Get-ExcelTotals $row) "Loc gom=${all} quy cach ${q}: tong met Excel == tong chi tiet"
            Assert-Equal (Get-SumNguon $row) $row.SoCuon "Loc gom=${all} quy cach ${q}: nguon chi tiet Excel"
        }
        Assert-Equal (@($excel | Where-Object { $_.ChieuDaiMoiCuon -eq 200 })[0].SoCuon) 45 "Loc gom=${all}: quy cach 200"
        Assert-Equal (@($excel | Where-Object { $_.ChieuDaiMoiCuon -eq 300 })[0].SoCuon) 4 "Loc gom=${all}: quy cach 300"
    }
    Assert-Equal @(Get-SearchChan 9108 $false | Where-Object { $_.KhoaLot -ceq '265082' }).Count 0 'Loc: nhom Lot 265082 het sach bi an ca nhom'
    Assert-Equal @(Get-SearchChan 9108 $true | Where-Object { $_.KhoaLot -ceq '265082' }).Count 2 'Loc: gomHetTon hien nhom Lot 265082'
}

Write-Output 'PASS KiemKe.B5'
