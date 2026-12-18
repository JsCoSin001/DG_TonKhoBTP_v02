# Kiem thu quy tac ton co dau dung chung TonKhoCoDau (spec 6.2, TC1-TC4) tren fixture tam.
# Moi ca doi chieu ket qua C# voi mot cau SQL doc lap viet ngay trong test (khong dung lai SQL cua lop).
param([string]$TestAssemblyPath)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath

$script:Flags = [Reflection.BindingFlags]'Static,NonPublic'
$script:TK = $null
function Get-TK {
    if (-not $script:TK) { $script:TK = $script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.TonKhoCoDau', $true) }
    return $script:TK
}
function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ("$Actual" -cne "$Expected") { throw "ASSERT: $Message expected [$Expected], got [$Actual]" }
}
function Get-P($Obj, [string]$Name) {
    $p = $Obj.GetType().GetProperty($Name, [Reflection.BindingFlags]'Instance,Public,NonPublic')
    if (-not $p) { throw "ASSERT: thieu thuoc tinh $Name tren $($Obj.GetType().FullName)" }
    return $p.GetValue($Obj, $null)
}
function Invoke-TK([string]$Name, [type[]]$Types, [object[]]$Arguments) {
    $m = (Get-TK).GetMethod($Name, $script:Flags, $null, $Types, $null)
    if (-not $m) { throw "ASSERT: thieu ham $Name" }
    try { return , $m.Invoke($null, $Arguments) }
    catch { if ($_.Exception.InnerException) { throw $_.Exception.InnerException }; throw }
}
function Get-NestedType([string]$Name) {
    $t = (Get-TK).GetNestedType($Name, [Reflection.BindingFlags]'Public,NonPublic')
    if (-not $t) { throw "ASSERT: thieu lop $Name" }
    return $t
}
function Read-Nhom([long]$SpId) {
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try {
        $list = Invoke-TK 'DocNhomTonChan' @([System.Data.SQLite.SQLiteConnection], [System.Data.SQLite.SQLiteTransaction], [Nullable[long]]) @($conn, $null, [long]$SpId)
        return , @($list)
    } finally { $conn.Dispose() }
}
function Get-EnumerableType { return [Collections.Generic.IEnumerable`1].MakeGenericType((Get-NestedType 'NhomTonChan')) }
function Get-PoolQuyCach($Nhom) {
    $d = Invoke-TK 'TinhPoolTheoQuyCach' @((Get-EnumerableType)) @(, (New-NhomList $Nhom))
    return , @($d.Values)
}
function Get-PoolSanPham($Nhom) {
    $d = Invoke-TK 'TinhPoolTheoSanPham' @((Get-EnumerableType)) @(, (New-NhomList $Nhom))
    return , @($d.Values)
}
function New-NhomList($Nhom) {
    $listType = [Collections.Generic.List`1].MakeGenericType((Get-NestedType 'NhomTonChan'))
    $list = [Activator]::CreateInstance($listType)
    foreach ($n in $Nhom) { $null = $list.Add($n) }
    return , $list
}
function Get-KhaDung([long]$ThucTe, [long]$DatTruoc) {
    $r = Invoke-TK 'TinhKhaDung' @([long], [long]) @($ThucTe, $DatTruoc)
    return "$($r.Item1),$($r.Item2),$($r.Item3),$($r.Item4)"
}
function Get-KhaDungPool($Pool, [long]$DatTruoc) {
    $r = Invoke-TK 'TinhKhaDung' @((Get-NestedType 'TonPool'), [long]) @($Pool, $DatTruoc)
    return "$($r.Item1),$($r.Item2),$($r.Item3),$($r.Item4)"
}

# Oracle doc lap: ton chan co dau cua (SP, quy cach) theo cong thuc spec 6.2, viet bang IN-subquery.
function Get-OracleTon([long]$SpId, [long]$QuyCach) {
    $nguon = "SELECT cd.id FROM TTCuonDay cd JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE tp.DanhSachSP_ID=$SpId AND cd.ChieuDai_1cuon=$QuyCach AND cd.SoDau IS NULL AND cd.SoCuoi IS NULL AND tp.NhapKho=1 AND tp.Temp=0"
    # Reel chi tinh khi dung ca nguon (TTCuonDay) lan TTThanhPham cua nguon (quy uoc BC_TonKho_DB.ConvertedReelCountSql).
    $nguonCap = $nguon.Replace('SELECT cd.id FROM', "SELECT cd.id || ':' || tp.id FROM")
    return [long](Invoke-Oracle @"
SELECT (SELECT COALESCE(SUM(SoCuon),0) FROM TTCuonDay WHERE id IN ($nguon))
     - (SELECT COALESCE(SUM(SoLuong),0) FROM LichSuLayCuon WHERE TTCuonDay_ID IN ($nguon))
     - (SELECT COUNT(DISTINCT lc.TonCuonLe_ID) FROM LichSuCat lc JOIN TonCuonLe cl ON cl.id=lc.TonCuonLe_ID
        WHERE lc.LoaiNguon='CUON_CHAN' AND (cl.TTCuonDay_ID || ':' || cl.TTThanhPham_ID) IN ($nguonCap AND cd.SoCuon>0))
"@)
}

function Invoke-Case([string]$Name, [scriptblock]$Body) {
    $path = New-KiemKeFixture
    try { & $Body } finally { Close-KiemKeFixture $path }
    Write-Output "PASS $Name"
}

function Add-Nhap49([long]$SpId, [string]$Lot = '265081') {
    $phieu = @()
    $i = 1
    foreach ($so in @(7, 20, 20, 2)) { $phieu += Add-NhomChan -SpId $SpId -MaBin "E1-$Lot/$i-01-00" -QuyCach 200 -SoCuon $so; $i++ }
    return , $phieu
}

Invoke-Case 'TC1_49_nhap_phieu_am_4_ra_45' {
    $p = Add-Nhap49 9001
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon -4
    $nhom = Read-Nhom 9001
    Assert-Equal $nhom.Count 1 'TC1 so nhom'
    Assert-Equal (Get-P $nhom[0] 'Lot') '265081' 'TC1 Lot'
    Assert-Equal (Get-P $nhom[0] 'ChieuDai') 200 'TC1 quy cach'
    Assert-Equal (Get-P $nhom[0] 'Nhap') 45 'TC1 Nhap co dau'
    Assert-Equal (Get-OracleTon 9001 200) 45 'TC1 oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') (Get-OracleTon 9001 200) 'TC1 Ton == oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') 45 'TC1 Ton'
    Assert-Equal (Get-P $nhom[0] 'CoNguonThuongAm') $false 'TC1 phieu KIEM_KE am khong la nguon thuong am'
    $pool = Get-PoolQuyCach $nhom
    Assert-Equal (Get-P $pool[0] 'ThucTe') 45 'TC1 pool'
}

Invoke-Case 'TC2_phieu_duong_3_ra_52' {
    $null = Add-Nhap49 9002
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon 3
    $nhom = Read-Nhom 9002
    Assert-Equal $nhom.Count 1 'TC2 so nhom'
    Assert-Equal (Get-OracleTon 9002 200) 52 'TC2 oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') (Get-OracleTon 9002 200) 'TC2 Ton == oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') 52 'TC2 Ton'
    Assert-Equal (Get-P (Get-PoolSanPham $nhom)[0] 'ThucTe') 52 'TC2 pool SP'
}

Invoke-Case 'TC3_lay_nguyen_45_ra_0_du_nguon_duong_con_4' {
    $p = Add-Nhap49 9003
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-265081/1-01-00') -QuyCach 200 -SoCuon -4
    $null = Add-LayNguyen $p[0] 7
    $null = Add-LayNguyen $p[1] 20
    $null = Add-LayNguyen $p[2] 18
    # Nguon duong rieng con lai (khong tinh phieu KIEM_KE): 2 + 2 = 4.
    $conDuong = [long](Invoke-Oracle @'
SELECT SUM(cd.SoCuon - COALESCE((SELECT SUM(SoLuong) FROM LichSuLayCuon ls WHERE ls.TTCuonDay_ID=cd.id),0))
FROM TTCuonDay cd JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID
WHERE tp.DanhSachSP_ID=9003 AND cd.SoCuon>0
'@)
    Assert-Equal $conDuong 4 'TC3 nguon duong con 4'
    $nhom = Read-Nhom 9003
    Assert-Equal $nhom.Count 1 'TC3 so nhom'
    Assert-Equal (Get-OracleTon 9003 200) 0 'TC3 oracle'
    Assert-Equal (Get-P $nhom[0] 'DaLay') 45 'TC3 DaLay'
    Assert-Equal (Get-P $nhom[0] 'Ton') (Get-OracleTon 9003 200) 'TC3 Ton == oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') 0 'TC3 Ton'
    $pool = Get-PoolQuyCach $nhom
    Assert-Equal (Get-P $pool[0] 'ThucTe') 0 'TC3 pool ThucTe'
    Assert-Equal (Get-KhaDung 0 0) '0,0,0,0' 'TC3 TinhKhaDung(0,0)'
    Assert-Equal (Get-KhaDungPool $pool[0] 0) '0,0,0,0' 'TC3 kha dung pool'
}

Invoke-Case 'TC4a_nguon_thuong_am_co_canh_bao' {
    $null = Add-NhomChan -SpId 9004 -MaBin 'E1-400001/1-01-00' -QuyCach 200 -SoCuon 10
    $null = Add-NhomChan -SpId 9004 -MaBin 'E1-400001/2-01-00' -QuyCach 200 -SoCuon -1
    $null = Add-NhomChan -SpId 9005 -MaBin 'E1-400002/1-01-00' -QuyCach 200 -SoCuon 10
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-400002/1-01-00') -QuyCach 200 -SoCuon -3
    $oracleAm = "SELECT EXISTS(SELECT 1 FROM TTCuonDay cd JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE tp.DanhSachSP_ID={0} AND cd.SoCuon<0 AND nk.LoaiNhapKho<>'KIEM_KE')"
    $a = Read-Nhom 9004
    Assert-Equal $a.Count 1 'TC4a so nhom SP thuong am'
    Assert-Equal ([long](Invoke-Oracle ($oracleAm -f 9004))) 1 'TC4a oracle thuong am'
    Assert-Equal (Get-P $a[0] 'CoNguonThuongAm') $true 'TC4a CoNguonThuongAm'
    Assert-Equal (Get-P $a[0] 'Ton') (Get-OracleTon 9004 200) 'TC4a Ton == oracle (khong kep 0)'
    Assert-Equal (Get-P $a[0] 'Ton') 9 'TC4a Ton'
    $poolA = Get-PoolQuyCach $a
    if ((Get-P $poolA[0] 'CanhBao').Count -lt 1) { throw 'ASSERT: TC4a pool thieu canh bao nguon thuong am' }
    $b = Read-Nhom 9005
    Assert-Equal ([long](Invoke-Oracle ($oracleAm -f 9005))) 0 'TC4a oracle KIEM_KE'
    Assert-Equal (Get-P $b[0] 'CoNguonThuongAm') $false 'TC4a KIEM_KE am khong bat co'
    Assert-Equal (Get-P $b[0] 'Ton') (Get-OracleTon 9005 200) 'TC4a KIEM_KE Ton == oracle'
    Assert-Equal (Get-P $b[0] 'Ton') 7 'TC4a KIEM_KE Ton'
    Assert-Equal (Get-P (Get-PoolQuyCach $b)[0] 'CanhBao').Count 0 'TC4a KIEM_KE am khong canh bao'
}

Invoke-Case 'TC4b_mau_thuan_chuyen_le_khong_cong_bo' {
    $p = Add-Nhap49 9006
    $null = Add-LayNguyen $p[1] 10
    for ($i = 0; $i -lt 5; $i++) { $null = Add-ChuyenLe $p[2] -CoLichSu }
    $null = Add-ChuyenLe $p[2]
    $lienKet = [long](Invoke-Oracle 'SELECT COUNT(*) FROM TonCuonLe cl JOIN TTCuonDay cd ON cd.id=cl.TTCuonDay_ID JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE tp.DanhSachSP_ID=9006 AND cd.SoDau IS NULL AND cd.SoCuoi IS NULL AND cd.SoCuon>0')
    $coLichSu = [long](Invoke-Oracle 'SELECT COUNT(DISTINCT lc.TonCuonLe_ID) FROM LichSuCat lc WHERE lc.LoaiNguon=''CUON_CHAN'' AND lc.TonCuonLe_ID IN (SELECT cl.id FROM TonCuonLe cl JOIN TTCuonDay cd ON cd.id=cl.TTCuonDay_ID JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE tp.DanhSachSP_ID=9006)')
    Assert-Equal "$lienKet/$coLichSu" '6/5' 'TC4b oracle reel'
    $nhom = Read-Nhom 9006
    Assert-Equal $nhom.Count 1 'TC4b so nhom'
    Assert-Equal (Get-P $nhom[0] 'SoReelLienKet') $lienKet 'TC4b SoReelLienKet'
    Assert-Equal (Get-P $nhom[0] 'DaChuyenLe') $coLichSu 'TC4b DaChuyenLe'
    Assert-Equal (Get-P $nhom[0] 'DaLay') 10 'TC4b DaLay'
    Assert-Equal (Get-P $nhom[0] 'MauThuanChuyenLe') $true 'TC4b MauThuanChuyenLe'
    if ($null -ne (Get-P $nhom[0] 'Ton')) { throw "ASSERT: TC4b Ton phai null, got [$(Get-P $nhom[0] 'Ton')]" }
    $pool = Get-PoolQuyCach $nhom
    Assert-Equal (Get-P $pool[0] 'CoMauThuan') $true 'TC4b pool CoMauThuan'
    Assert-Equal (Get-P $pool[0] 'ThucTe') 0 'TC4b pool khong cong nhom mau thuan'
    if ((Get-P $pool[0] 'CanhBao').Count -lt 1) { throw 'ASSERT: TC4b pool thieu canh bao mau thuan' }
    Assert-Equal ((Get-KhaDungPool $pool[0] 0).Split(',')[2]) 0 'TC4b KhaDung'
    # Them lich su cho reel thu 6 thi het mau thuan: 49 - 10 - 6 = 33 (khop oracle).
    $null = Invoke-KKScalar 'DELETE FROM TonCuonLe WHERE id=(SELECT MAX(id) FROM TonCuonLe)'
    $null = Add-ChuyenLe $p[2] -CoLichSu
    $nhom = Read-Nhom 9006
    Assert-Equal (Get-P $nhom[0] 'MauThuanChuyenLe') $false 'TC4b het mau thuan'
    Assert-Equal (Get-P $nhom[0] 'Ton') (Get-OracleTon 9006 200) 'TC4b Ton == oracle sau sua'
    Assert-Equal (Get-P $nhom[0] 'Ton') 33 'TC4b Ton sau sua'
}

Invoke-Case 'TC4c_reel_lech_TTThanhPham_khong_tinh_khong_mau_thuan' {
    $a = Add-NhomChan -SpId 9009 -MaBin 'E1-900001/1-01-00' -QuyCach 200 -SoCuon 10
    $null = Add-NhomChan -SpId 9009 -MaBin 'E1-900001/2-01-00' -QuyCach 200 -SoCuon 5
    $tpKhac = [long](Get-KKTpId 'E1-900001/2-01-00')
    $null = Add-ChuyenLe $a -CoLichSu
    $null = Add-ChuyenLe $a -CoLichSu
    # Hai reel tro nguon chan cua Bin 1 nhung TTThanhPham_ID la Bin 2 (lineage hong): mot co, mot khong co lich su.
    $null = Add-ChuyenLe $a -TtThanhPhamId $tpKhac
    $null = Add-ChuyenLe $a -CoLichSu -TtThanhPhamId $tpKhac
    $lech = [long](Invoke-Oracle 'SELECT COUNT(*) FROM TonCuonLe cl JOIN TTCuonDay cd ON cd.id=cl.TTCuonDay_ID JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID WHERE nk.TTThanhPham_ID<>cl.TTThanhPham_ID AND cl.MaCuon LIKE ''KK-LE-%''')
    Assert-Equal $lech 2 'TC4c oracle reel lech'
    $dung = [long](Invoke-Oracle 'SELECT COUNT(*) FROM TonCuonLe cl JOIN TTCuonDay cd ON cd.id=cl.TTCuonDay_ID JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE tp.DanhSachSP_ID=9009 AND cl.TTThanhPham_ID=tp.id AND cd.SoCuon>0')
    $nhom = Read-Nhom 9009
    Assert-Equal $nhom.Count 1 'TC4c so nhom'
    Assert-Equal (Get-P $nhom[0] 'SoReelLienKet') $dung 'TC4c SoReelLienKet == oracle (khong tinh reel lech)'
    Assert-Equal (Get-P $nhom[0] 'SoReelLienKet') 2 'TC4c SoReelLienKet'
    Assert-Equal (Get-P $nhom[0] 'DaChuyenLe') 2 'TC4c DaChuyenLe'
    Assert-Equal (Get-P $nhom[0] 'MauThuanChuyenLe') $false 'TC4c khong mau thuan gia'
    Assert-Equal (Get-P $nhom[0] 'Ton') (Get-OracleTon 9009 200) 'TC4c Ton == oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') 13 'TC4c Ton'
}

Invoke-Case 'Nhom_am_hien_so_am_that' {
    $null = Add-NhomChan -SpId 9007 -MaBin 'E1-700001/1-01-00' -QuyCach 200 -SoCuon 5
    $null = Add-PhieuKiemKe -TtThanhPhamId (Get-KKTpId 'E1-700001/1-01-00') -QuyCach 200 -SoCuon -10
    $nhom = Read-Nhom 9007
    Assert-Equal (Get-OracleTon 9007 200) -5 'Nhom am oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') (Get-OracleTon 9007 200) 'Nhom am Ton == oracle'
    Assert-Equal (Get-P $nhom[0] 'Ton') -5 'Nhom am Ton'
    $pool = Get-PoolQuyCach $nhom
    Assert-Equal (Get-P $pool[0] 'ThucTe') -5 'Nhom am pool ThucTe'
    Assert-Equal (Get-P $pool[0] 'CoNhomAm') $true 'Nhom am CoNhomAm'
    if ((Get-P $pool[0] 'CanhBao').Count -lt 1) { throw 'ASSERT: nhom am thieu canh bao ton tho am' }
    Assert-Equal (Get-KhaDung -5 0) '-5,0,0,0' 'TinhKhaDung(-5,0)'
    Assert-Equal (Get-KhaDung 70 80) '70,80,0,10' 'TinhKhaDung(70,80)'
    Assert-Equal (Get-KhaDung 70 30) '70,30,40,0' 'TinhKhaDung(70,30)'
}

Invoke-Case 'Khoa_Lot_song_song_SQL_va_C#' {
    $sqlExpr = [string]((Get-TK).GetField('KhoaLotSql', $script:Flags).GetValue($null))
    $cases = [ordered]@{
        'E1-265081/5-03-00' = '265081'; 'TD-123/0-01-00' = '123'; 'LOT-A' = 'LOT-A'; 'ABC/1-2' = 'ABC/1-2'
        '-/x' = '-/x'; '' = ''; '  X-9/1  ' = '9'; "`tE2-77/1-01-00`r`n" = '77'; 'A-B-C/1' = 'C'; '/A-1' = '/A-1'
    }
    $items = @($cases.Keys | ForEach-Object { , @($_, $cases[$_]) }) + , @($null, '')
    foreach ($it in $items) {
        # Bo boc PSObject de reflection nhan dung System.String (null giu nguyen null).
        $ma = if ($null -eq $it[0]) { $null } else { [string]$it[0] }; $mong = [string]$it[1]
        $cs = Invoke-TK 'LayKhoaLot' @([string]) @(, $ma)
        $sq = Invoke-KKScalar "SELECT $sqlExpr FROM (SELECT @m AS MaBin) tp" @{ '@m' = $ma }
        Assert-Equal $cs $mong "LayKhoaLot('$ma')"
        Assert-Equal $sq $mong "KhoaLotSql('$ma')"
    }
}

Invoke-Case 'Cung_Lot_khac_Bin_gop_mot_nhom' {
    $null = Add-NhomChan -SpId 9008 -MaBin 'E1-265081/5-03-00' -QuyCach 200 -SoCuon 3
    $null = Add-NhomChan -SpId 9008 -MaBin 'E1-265081/6-01-00' -QuyCach 200 -SoCuon 4
    $null = Add-NhomChan -SpId 9008 -MaBin 'E1-265082/1-01-00' -QuyCach 200 -SoCuon 2
    $null = Add-NhomChan -SpId 9008 -MaBin 'E1-265081/7-01-00' -QuyCach 300 -SoCuon 1
    $nhom = Read-Nhom 9008
    Assert-Equal $nhom.Count 3 'Cung Lot so nhom'
    $g = @($nhom | Where-Object { (Get-P $_ 'Lot') -eq '265081' -and (Get-P $_ 'ChieuDai') -eq 200 })
    Assert-Equal $g.Count 1 'Cung Lot hai Bin mot nhom'
    $oracle = [long](Invoke-Oracle "SELECT SUM(cd.SoCuon) FROM TTCuonDay cd JOIN TTNhapKhoTP nk ON nk.id=cd.ThongTinNhapKho_ID JOIN TTThanhPham tp ON tp.id=nk.TTThanhPham_ID WHERE tp.MaBin IN ('E1-265081/5-03-00','E1-265081/6-01-00') AND cd.ChieuDai_1cuon=200")
    Assert-Equal (Get-P $g[0] 'Ton') $oracle 'Cung Lot Ton == oracle'
    Assert-Equal (Get-P $g[0] 'Ton') 7 'Cung Lot Ton'
    $poolQc = @((Get-PoolQuyCach $nhom) | Where-Object { (Get-P $_ 'ChieuDai') -eq 200 })
    Assert-Equal (Get-P $poolQc[0] 'ThucTe') (Get-OracleTon 9008 200) 'Pool quy cach 200 == oracle'
    Assert-Equal (Get-P (Get-PoolSanPham $nhom)[0] 'ThucTe') 10 'Pool san pham'
    Assert-Equal (Get-P (Get-PoolSanPham $nhom)[0] 'ChieuDai') '' 'Pool san pham khong co quy cach'
}

Write-Output 'PASS KiemKe.SignedStock'
