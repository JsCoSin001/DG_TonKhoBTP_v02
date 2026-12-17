# Windows integration test candidate; not executed in the Linux authoring environment.
# Requires an actual fresh build of the C# candidate; use only generated fixture DBs.
param([Parameter(Mandatory=$true)][string]$TestAssemblyPath)
$ErrorActionPreference = 'Stop'
$TestAssemblyPath = (Resolve-Path -LiteralPath $TestAssemblyPath).Path
$assembly = [Reflection.Assembly]::LoadFrom($TestAssemblyPath)
$null = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $TestAssemblyPath) 'System.Data.SQLite.dll'))
$db = $assembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.BC_TonKho_DB', $true)
$kind = $assembly.GetType('DG_TonKhoBTP_v02.Models.Kho.TonKho.BCTonKho_LoaiTimKiem', $true)
$flags = [Reflection.BindingFlags]'Static,NonPublic'
$instanceFlags = [Reflection.BindingFlags]'Instance,NonPublic'
$original = [DG_TonKhoBTP_v02.Database.DB_Base]::_connStr
$path = Join-Path ([IO.Path]::GetTempPath()) ('B1B5-Stock-'+[Guid]::NewGuid().ToString('N')+'.db')
function Assert-Equal($Actual,$Expected,[string]$Message) {
    if ($Actual -cne $Expected) { throw "$Message expected [$Expected], got [$Actual]" }
}
function Invoke-Sql([string]$Sql) {
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try { $cmd=$conn.CreateCommand(); try { $cmd.CommandText=$Sql; $null=$cmd.ExecuteNonQuery() } finally { $cmd.Dispose() } } finally { $conn.Dispose() }
}
function Read-Report([bool]$All=$false) {
    return $db.GetMethod('LayTonKhoExcelTheoLoc',$flags).Invoke($null,[object[]]@($true,$All))
}
function Read-Search([bool]$All=$false) {
    $task=$db.GetMethod('LayChiTietTonAsync',$flags).Invoke($null,[object[]]@([Enum]::ToObject($kind,2),$null,'Day A',$All,[Threading.CancellationToken]::None))
    $result=$task.GetAwaiter().GetResult()
    foreach ($row in $result.Dong) { $row.GetType().GetMethod('TaoDongBaoCao',$instanceFlags).Invoke($row,@()) }
}
function Test-Totals([string]$Name,[string]$Expected) {
    foreach ($mode in @('report','search')) {
        $rows = if($mode -eq 'report') { @(Read-Report) } else { @(Read-Search) }
        [decimal]$source=0;[decimal]$waiting=0;[decimal]$total=0;[decimal]$reserved=0;[decimal]$available=0
        foreach($r in $rows){$source+=$r.ChieuDaiTonThucTe; $waiting+=$r.ChieuDaiLuuKho; $total+=$r.ChieuDaiTongTon; $reserved+=$r.ChieuDaiTonDatTruoc; $available+=$r.ChieuDaiTonKhaDung}
        Assert-Equal "$source/$waiting/$total/$reserved/$available" $Expected "$Name ($mode)"
    }
    Write-Output "PASS $Name"
}
function Set-Export([ValidateSet('LichSuCat','LichSuLayCuon')][string]$Table,[bool]$Value,[long]$Id=1) {
    if($Value){Invoke-Sql "UPDATE $Table SET FlgXuatKho=1,NguoiXacNhanXuat='qa',ThoiGianXuatKho='2026-12-12T00:00:00Z' WHERE id=$Id;"}
    else{Invoke-Sql "UPDATE $Table SET FlgXuatKho=0,NguoiXacNhanXuat=NULL,ThoiGianXuatKho=NULL,GhiChuXuatKho=NULL WHERE id=$Id;"}
}
try {
    Write-Output "Assembly SHA256: $((Get-FileHash -LiteralPath $TestAssemblyPath -Algorithm SHA256).Hash)"
    [DG_TonKhoBTP_v02.Database.DB_Base]::SetDatabasePath($path)
    Invoke-Sql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'base-schema.sql')))
    Invoke-Sql 'ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;'
    Invoke-Sql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'Migration_B4_20261208.sql')))
    # B5 doc LoaiNhapKho tu dot kiem ke 2026-12-17: fixture can migration kiem ke (ConfigApp la dieu kien cua migration).
    Invoke-Sql 'CREATE TABLE IF NOT EXISTS ConfigApp(id INTEGER PRIMARY KEY, Ten TEXT UNIQUE, GiaTri TEXT);'
    Invoke-Sql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot '../database/Migration_KiemKe_20261217.sql')))
    Invoke-Sql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'stock-fixture.sql')))
    Test-Totals 'T03-A1 take and cut' '300/700/1000/0/300'
    Set-Export LichSuLayCuon $true
    Test-Totals 'T03-A1 export take' '300/200/500/0/300'
    $whole = @(Read-Report $true | Where-Object { $_.Loai -eq 'Cuộn' })[0]
    Assert-Equal $whole.ChiTiet.LichSuLayCuon[0].Id 1 'TAKE id'
    Assert-Equal $whole.ChiTiet.LichSuLayCuon[0].FlgXuatKho $true 'TAKE exported'
    Assert-Equal $whole.ChiTiet.LichSuLayCuon[0].NguoiXacNhanXuat 'qa' 'TAKE actor'
    $partial = @(Read-Report | Where-Object { $_.TonCuonLeId -eq 70 })[0]
    Assert-Equal $partial.ChiTiet.LichSuCat[0].Id 1 'CUT id equals TAKE but independent'
    Assert-Equal $partial.ChiTiet.LichSuCat[0].FlgXuatKho $false 'CUT still waiting'
    Write-Output 'PASS T03-A4 history kind and metadata'
    Set-Export LichSuCat $true
    Test-Totals 'T03-A1 export cut' '300/0/300/0/300'
    Set-Export LichSuCat $false
    Test-Totals 'T03-A1 cancel cut' '300/200/500/0/300'
    Invoke-Sql @"
INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(61,50,300);
INSERT INTO LichSuCat(id,KeHoachCatChiTiet_ID,TonCuonLe_ID,LoaiNguon,ChieuDaiCat,SoDauTruoc,SoCuoiTruoc,SoDauCat,SoCuoiCat,SoDauSau,SoCuoiSau,HeSoChieu,MaQuetThucTe,NguoiThucHien) VALUES(2,61,70,'CUON_LE',300,0,300,0,300,0,0,-1,'QR-B','qa');
UPDATE TonCuonLe SET SoCuoi=0,TrangThai='HET' WHERE id=70;
"@
    Set-Export LichSuCat $true 2
    Test-Totals 'T03-A2 exhausted reel with waiting stock' '0/200/200/0/0'
    Set-Export LichSuCat $true
    Assert-Equal @(Read-Search).Count 0 'search hides zero stock'
    Assert-Equal @(Read-Report).Count 0 'report hides zero stock'
    Assert-Equal @(Read-Search $true).Count 2 'search includes exhausted'
    Assert-Equal @(Read-Report $true).Count 2 'report includes exhausted'
    Write-Output 'PASS T03-A2 include exhausted filter'
} finally {
    [DG_TonKhoBTP_v02.Database.DB_Base]::_connStr=$original
    [System.Data.SQLite.SQLiteConnection]::ClearAllPools()
    if((Split-Path $path -Leaf) -like 'B1B5-Stock-*.db'){Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue}
}
