# Kiem thu co KiemKeKho o giao dien (spec kiem ke 2026-12-17 D4, D5, muc 6.6; TC14; Review Focus 4):
# - ConfigApp_DB.KiemKeKhoDangBat(): chi 'true' (bo khoang trang, khong phan biet hoa thuong) moi bat; doc moi lan; loi DB khong bi nuot.
# - KiemKeKhoGuard.ChanNeuKiemKe(): co bat -> goi HienThongBao dung thong diep va tra true; test thay HienThongBao bang ban ghi nhan
#   de khong mo hop thoai modal.
# - Diem moc giao dien: UC_NhapKho (tab Thanh Pham) va UC_BCTonKho (btnXemTonKho, btnTaoBC_Khach, o tim kiem nhom
#   "Ton kho TP": goi y / chon / cbxKieuTon) chay that tren form an;
#   MainForm.btnXuatKho_Click (B2) chi kiem tra tinh (dung MainForm se tro vao DB production cua Settings.URL).
# Moi ca dung fixture tam rieng (ExecutionEdit + migration kiem ke). -Only <ten ca> chi chay mot ca.
param([string]$TestAssemblyPath, [string]$Only)
$ErrorActionPreference = 'Stop'
$script:Only = $Only
. (Join-Path $PSScriptRoot 'KiemKe.TestSupport.ps1') -TestAssemblyPath $TestAssemblyPath
Add-Type -AssemblyName System.Windows.Forms

$script:Root = Split-Path $PSScriptRoot -Parent
$script:Proj = Join-Path $script:Root 'DG_TonKhoBTP_v02'
$script:SF = [Reflection.BindingFlags]'Static,Public,NonPublic'
$script:IF = [Reflection.BindingFlags]'Instance,Public,NonPublic'

# "Chuc nang bi vo hieu hoa do dang kiem ke kho" viet bang ma (file ASCII de PowerShell 5.1 doc dung khi khong co BOM).
$script:ThongDiep = 'Ch' + [char]0x1EE9 + 'c n' + [char]0x0103 + 'ng b' + [char]0x1ECB + ' v' + [char]0x00F4 + ' hi' + [char]0x1EC7 +
    'u ho' + [char]0x00E1 + ' do ' + [char]0x0111 + 'ang ki' + [char]0x1EC3 + 'm k' + [char]0x00EA + ' kho'

function Assert-Equal($Actual, $Expected, [string]$Message) {
    if ("$Actual" -cne "$Expected") { throw "ASSERT: $Message expected [$Expected], got [$Actual]" }
}
function Assert-True($Cond, [string]$Message) { if (-not $Cond) { throw "ASSERT: $Message" } }

$script:Failures = New-Object Collections.Generic.List[string]
function Invoke-Case([string]$Name, [switch]$NoFixture, [scriptblock]$Body) {
    if ($script:Only -and $Name -cne $script:Only) { return }
    $path = $null
    try {
        if (-not $NoFixture) { $path = New-KiemKeFixture }
        & $Body
        Write-Output "PASS $Name"
    } catch {
        $script:Failures.Add("$Name :: $($_.Exception.Message)")
        Write-Output "FAIL $Name :: $($_.Exception.Message)"
    } finally {
        if ($path) { Close-KiemKeFixture $path }
    }
}

function Get-KKType([string]$Name) { return $script:EEAssembly.GetType($Name, $true) }
function Get-CfgType { Get-KKType 'DG_TonKhoBTP_v02.Database.KeToan.VatTuKhac.ConfigApp_DB' }
function Get-GuardType { Get-KKType 'DG_TonKhoBTP_v02.UI.KiemKeKhoGuard' }

function Invoke-Static([type]$Type, [string]$Method) {
    $m = $Type.GetMethod($Method, $script:SF)
    if ($null -eq $m) { throw "Khong co ham $($Type.Name).$Method" }
    try { return $m.Invoke($null, @()) }
    catch { if ($_.Exception.InnerException) { throw $_.Exception.InnerException }; throw }
}
function Read-Co { return Invoke-Static (Get-CfgType) 'KiemKeKhoDangBat' }

# Ghi GiaTri tho cua dong KiemKeKho ($null -> NULL).
function Set-CoTho($GiaTri) {
    $null = Invoke-KKScalar 'INSERT INTO ConfigApp(Ten,GiaTri) VALUES(''KiemKeKho'',@v) ON CONFLICT(Ten) DO UPDATE SET GiaTri=excluded.GiaTri' @{ '@v' = $GiaTri }
}

# Thay HienThongBao bang ban ghi nhan; tra ve danh sach thong diep. Restore-HienThongBao tra lai mac dinh.
function Set-GhiNhanThongBao {
    $field = (Get-GuardType).GetField('HienThongBao', $script:SF)
    if ($null -eq $field) { throw 'Khong co truong KiemKeKhoGuard.HienThongBao' }
    if ($null -eq $script:HienThongBaoGoc) { $script:HienThongBaoGoc = $field.GetValue($null) }
    $list = New-Object Collections.Generic.List[string]
    $field.SetValue($null, [Action[string]] { param($m) $list.Add($m) }.GetNewClosure())
    return , $list
}
function Restore-HienThongBao {
    if ($null -ne $script:HienThongBaoGoc) { (Get-GuardType).GetField('HienThongBao', $script:SF).SetValue($null, $script:HienThongBaoGoc) }
}

function Get-Field($Obj, [string]$Name) {
    $f = $Obj.GetType().GetField($Name, $script:IF)
    if ($null -eq $f) { throw "Khong co truong $Name" }
    return $f.GetValue($Obj)
}

# Luoi an toan: dong moi hop thoai modal (FrmWaiting.ShowGifAlert va MessageBox) bat ngo xuat hien va ghi lai noi dung,
# de mot nhanh sai khong treo test.
Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;

public static class KiemKeFlagTestDialogs
{
    private delegate bool WindowCallback(IntPtr handle, IntPtr context);
    [DllImport("kernel32.dll")] private static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] private static extern bool EnumThreadWindows(uint threadId, WindowCallback callback, IntPtr context);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetClassName(IntPtr handle, StringBuilder text, int capacity);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] private static extern int GetWindowText(IntPtr handle, StringBuilder text, int capacity);
    [DllImport("user32.dll")] private static extern bool IsWindowVisible(IntPtr handle);
    [DllImport("user32.dll")] private static extern bool PostMessage(IntPtr handle, uint message, IntPtr wParam, IntPtr lParam);

    public static List<string> CloseMessageBoxes()
    {
        var closed = new List<string>();
        EnumThreadWindows(GetCurrentThreadId(), (handle, context) =>
        {
            var cls = new StringBuilder(64);
            GetClassName(handle, cls, cls.Capacity);
            if (cls.ToString() == "#32770" && IsWindowVisible(handle))
            {
                var title = new StringBuilder(256);
                GetWindowText(handle, title, title.Capacity);
                closed.Add(title.ToString());
                PostMessage(handle, 0x0010, IntPtr.Zero, IntPtr.Zero);
            }
            return true;
        }, IntPtr.Zero);
        return closed;
    }
}
"@

# Chay $Action voi bo hen gio dong hop thoai; cho toi khi $Until dung (hoac het $TimeoutMs). Tra ve noi dung cac hop thoai da dong.
function Invoke-UiCoBatHopThoai([scriptblock]$Action, [scriptblock]$Until = { $true }, [int]$TimeoutMs = 8000) {
    $alerts = New-Object Collections.Generic.List[string]
    $timer = New-Object Windows.Forms.Timer
    $timer.Interval = 50
    $timer.add_Tick({
        foreach ($f in @([Windows.Forms.Application]::OpenForms)) {
            if ($f.GetType().Name -eq 'FrmWaiting' -and $f.Modal) { $alerts.Add("ALERT:" + $f.MessageText); $f.Close() }
        }
        foreach ($t in [KiemKeFlagTestDialogs]::CloseMessageBoxes()) { $alerts.Add("MSGBOX:" + $t) }
    }.GetNewClosure())
    $timer.Start()
    try {
        & $Action
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($sw.ElapsedMilliseconds -lt $TimeoutMs) {
            [Windows.Forms.Application]::DoEvents()
            if (& $Until) { break }
            Start-Sleep -Milliseconds 20
        }
        # Xu ly not cac thong diep con lai (bo hen gio co the vua dong mot hop thoai).
        for ($i = 0; $i -lt 10; $i++) { [Windows.Forms.Application]::DoEvents(); Start-Sleep -Milliseconds 20 }
    } finally { $timer.Stop(); $timer.Dispose() }
    return , $alerts
}

function New-HostForm {
    $f = New-Object Windows.Forms.Form
    $f.ShowInTaskbar = $false
    $f.StartPosition = [Windows.Forms.FormStartPosition]::Manual
    $f.Location = New-Object Drawing.Point(-3000, -3000)
    $f.Width = 1400; $f.Height = 850
    return $f
}

function Get-DbHash {
    [System.Data.SQLite.SQLiteConnection]::ClearAllPools()
    $src = [DG_TonKhoBTP_v02.Database.DB_Base]::_connStr
    $file = [regex]::Match($src, 'Data Source=([^;]+)').Groups[1].Value
    return (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
}

function Invoke-Handler($Control, [string]$Name, $Sender) {
    $m = $Control.GetType().GetMethod($Name, $script:IF)
    if ($null -eq $m) { throw "Khong co ham $Name" }
    $null = $m.Invoke($Control, [object[]]@($Sender, [EventArgs]::Empty))
}

# ---------------------------------------------------------------------------------------------------------------------
Invoke-Case 'Doc_co_cac_gia_tri' {
    foreach ($v in @('true', 'TRUE', ' true ', 'True', "`ttrue`r`n")) {
        Set-CoTho $v
        Assert-Equal (Read-Co) 'True' "Gia tri [$v] phai bat co"
    }
    foreach ($v in @('false', '', '   ', 'yes', '1', 'on', 'truee', 't rue', 'FALSE')) {
        Set-CoTho $v
        Assert-Equal (Read-Co) 'False' "Gia tri [$v] khong duoc bat co"
    }
    Set-CoTho $null
    Assert-Equal (Read-Co) 'False' 'GiaTri NULL -> false'
    Set-KiemKeFlag $true
    Assert-Equal (Read-Co) 'True' 'Set-KiemKeFlag true -> true'
    Set-KiemKeFlag $false
    Assert-Equal (Read-Co) 'False' 'Set-KiemKeFlag false -> false'
    $null = Invoke-KKScalar 'DELETE FROM ConfigApp WHERE Ten=''KiemKeKho'''
    Assert-Equal (Read-Co) 'False' 'Thieu dong KiemKeKho -> false'
    # Ten khac (vd 'kiemkekho') khong phai dong co.
    $null = Invoke-KKScalar 'INSERT INTO ConfigApp(Ten,GiaTri) VALUES(''kiemkekho_khac'',''true'')'
    Assert-Equal (Read-Co) 'False' 'Dong co ten khac khong duoc tinh'
    # Loi DB khong bi nuot: mat bang ConfigApp -> nem loi.
    $null = Invoke-KKScalar 'DROP TABLE ConfigApp'
    $loi = $null
    try { $null = Read-Co } catch { $loi = $_.Exception }
    Assert-True ($null -ne $loi) 'Mat bang ConfigApp phai nem loi, khong tra false'
    Assert-True ($loi -is [System.Data.SQLite.SQLiteException]) "Loi phai la SQLiteException, nhan $($loi.GetType().FullName): $($loi.Message)"
}

Invoke-Case 'Doc_moi_lan_khong_dem' {
    Set-KiemKeFlag $true
    Assert-Equal (Read-Co) 'True' 'Lan 1 (true)'
    Set-KiemKeFlag $false
    Assert-Equal (Read-Co) 'False' 'Lan 2 sau khi tat co phai doi ngay'
    Set-KiemKeFlag $true
    Assert-Equal (Read-Co) 'True' 'Lan 3 sau khi bat lai phai doi ngay'
    $null = Invoke-KKScalar 'DELETE FROM ConfigApp WHERE Ten=''KiemKeKho'''
    Assert-Equal (Read-Co) 'False' 'Lan 4 sau khi xoa dong phai doi ngay'
}

Invoke-Case 'Guard_goi_HienThongBao_dung_thong_diep' {
    $field = (Get-GuardType).GetField('HienThongBao', $script:SF)
    Assert-True ($null -ne $field) 'KiemKeKhoGuard.HienThongBao phai la truong tinh thay duoc'
    Assert-True ($null -ne $field.GetValue($null)) 'HienThongBao mac dinh khong duoc null'
    Assert-True ($field.FieldType -eq [Action[string]]) "HienThongBao phai la Action<string>, nhan $($field.FieldType)"
    $calls = Set-GhiNhanThongBao
    try {
        Set-KiemKeFlag $true
        Assert-Equal (Invoke-Static (Get-GuardType) 'ChanNeuKiemKe') 'True' 'Co bat -> chan'
        Assert-Equal $calls.Count 1 'Co bat -> goi HienThongBao mot lan'
        Assert-Equal $calls[0] $script:ThongDiep 'Thong diep dung chu'
        Set-KiemKeFlag $false
        Assert-Equal (Invoke-Static (Get-GuardType) 'ChanNeuKiemKe') 'False' 'Co tat -> khong chan'
        $null = Invoke-KKScalar 'DELETE FROM ConfigApp WHERE Ten=''KiemKeKho'''
        Assert-Equal (Invoke-Static (Get-GuardType) 'ChanNeuKiemKe') 'False' 'Thieu dong -> khong chan'
        Set-CoTho ' TRUE '
        Assert-Equal (Invoke-Static (Get-GuardType) 'ChanNeuKiemKe') 'True' "' TRUE ' -> chan"
        Assert-Equal $calls.Count 2 'Chi goi HienThongBao khi chan'
    } finally { Restore-HienThongBao }
}

Invoke-Case 'Co_khong_nam_trong_DB_layer' -NoFixture {
    $files = @(Get-ChildItem (Join-Path $script:Proj 'Database') -Recurse -Filter '*_DB*.cs' | Where-Object { $_.Name -ne 'ConfigApp_DB.cs' })
    Assert-True ($files.Count -gt 10) "Phai quet duoc cac file *_DB.cs (tim thay $($files.Count))"
    $vi = @()
    foreach ($f in $files) {
        $text = [IO.File]::ReadAllText($f.FullName)
        if ($text.Contains("KiemKeKho'") -or $text.Contains('KiemKeKhoDangBat') -or $text.Contains('KiemKeKhoGuard')) { $vi += $f.FullName }
    }
    Assert-Equal ($vi -join '; ') '' 'Co KiemKeKho khong duoc doc trong tang *_DB.cs (ngoai ConfigApp_DB)'
    $cfg = [IO.File]::ReadAllText((Join-Path $script:Proj 'Database/KeToan/VatTuKhac/ConfigApp_DB.cs'))
    $ham = [regex]::Match($cfg, '(?s)internal static bool KiemKeKhoDangBat\(\).*?\n        \}').Value
    Assert-True ($ham -ne '') 'ConfigApp_DB phai co internal static bool KiemKeKhoDangBat()'
    Assert-True ($ham.Contains('DB_Base.OpenConnection()')) 'KiemKeKhoDangBat phai mo ket noi bang DB_Base.OpenConnection()'
    Assert-True (-not $ham.Contains('catch')) 'KiemKeKhoDangBat khong duoc nuot loi (khong catch)'
}

Invoke-Case 'Guard_file_va_csproj' -NoFixture {
    $path = Join-Path $script:Proj 'UI/Helper/KiemKeKhoGuard.cs'
    Assert-True (Test-Path -LiteralPath $path) 'Thieu UI/Helper/KiemKeKhoGuard.cs'
    $bytes = [IO.File]::ReadAllBytes($path)
    Assert-True ($bytes.Length -gt 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF) 'KiemKeKhoGuard.cs phai UTF-8 co BOM'
    $xml = [xml](Get-Content (Join-Path $script:Proj 'DG_TonKhoBTP_v02.csproj') -Raw)
    Assert-True (@($xml.Project.ItemGroup.Compile.Include) -contains 'UI\Helper\KiemKeKhoGuard.cs') 'csproj thieu Compile Include UI\Helper\KiemKeKhoGuard.cs'
    $text = [Text.Encoding]::UTF8.GetString($bytes)
    Assert-True ($text.Contains($script:ThongDiep)) 'KiemKeKhoGuard.cs phai chua dung chu thong diep'
    Assert-True ($text.Contains('FrmWaiting.ShowGifAlert(')) 'HienThongBao mac dinh phai goi FrmWaiting.ShowGifAlert'
}

Invoke-Case 'UC_NhapKho_chan_tab_Thanh_Pham' {
    $calls = Set-GhiNhanThongBao
    $hostForm = New-HostForm
    try {
        Set-KiemKeFlag $true
        $uc = New-Object DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.UC_NhapKho
        $uc.Dock = [Windows.Forms.DockStyle]::Fill
        $hostForm.Controls.Add($uc)
        $alerts = Invoke-UiCoBatHopThoai { $hostForm.Show() }
        $tab = Get-Field $uc 'tabThanhPham'; $nvl = Get-Field $uc 'tabNhapNVL'; $tp = Get-Field $uc 'tabNhapTP'
        $ucTp = Get-Field $uc '_ucNhapKhoTP'
        Assert-True ([object]::ReferenceEquals($tab.SelectedTab, $nvl)) 'Ban dau o trang NVL'

        # Su kien Selecting gui thang toi trang Thanh Pham -> Cancel.
        $onSelecting = [Windows.Forms.TabControl].GetMethod('OnSelecting', $script:IF)
        $ev = [Windows.Forms.TabControlCancelEventArgs]::new($tp, 1, $false, [Windows.Forms.TabControlAction]::Selecting)
        $null = $onSelecting.Invoke($tab, [object[]]@($ev))
        Assert-Equal $ev.Cancel 'True' 'Co bat: Selecting tabNhapTP phai Cancel'
        Assert-Equal $calls.Count 1 'Co bat: thong bao mot lan'
        Assert-Equal $calls[0] $script:ThongDiep 'Thong diep tab Thanh Pham'
        # Trang NVL khong bi chan.
        $evNvl = [Windows.Forms.TabControlCancelEventArgs]::new($nvl, 0, $false, [Windows.Forms.TabControlAction]::Selecting)
        $null = $onSelecting.Invoke($tab, [object[]]@($evNvl))
        Assert-Equal $evNvl.Cancel 'False' 'Co bat: trang NVL van chon duoc'
        Assert-Equal $calls.Count 1 'Trang NVL khong goi thong bao'

        # Chon trang that (TabControl da co handle): van o NVL, khong khoi tao them UC_NhapKhoTP.
        $alerts2 = Invoke-UiCoBatHopThoai { $tab.SelectedTab = $tp }
        Assert-True ([object]::ReferenceEquals($tab.SelectedTab, $nvl)) "Co bat: trang hien tai van la NVL (dang o $($tab.SelectedTab.Name))"
        Assert-Equal $calls.Count 2 'Co bat: chon trang that goi thong bao'
        Assert-True ([object]::ReferenceEquals((Get-Field $uc '_ucNhapKhoTP'), $ucTp)) 'Khong khoi tao lai UC_NhapKhoTP'
        Assert-Equal $tp.Controls.Count 1 'Trang TP van chi mot UC_NhapKhoTP'
        Assert-Equal (($alerts + $alerts2) -join '|') '' 'Khong co hop thoai modal that nao (da thay HienThongBao)'

        # Co tat: cho chon trang Thanh Pham.
        Set-KiemKeFlag $false
        $alerts3 = Invoke-UiCoBatHopThoai { $tab.SelectedTab = $tp }
        Assert-True ([object]::ReferenceEquals($tab.SelectedTab, $tp)) "Co tat: phai chon duoc trang Thanh Pham (dang o $($tab.SelectedTab.Name))"
        Assert-Equal $calls.Count 2 'Co tat: khong thong bao'
        # Phien dang mo khong bi khoa hoi to: bat co khi dang o trang TP -> van o TP; sang NVL duoc; quay lai TP bi chan.
        Set-KiemKeFlag $true
        [Windows.Forms.Application]::DoEvents()
        Assert-True ([object]::ReferenceEquals($tab.SelectedTab, $tp)) 'Bat co khong day nguoi dung khoi trang TP dang mo'
        $null = Invoke-UiCoBatHopThoai { $tab.SelectedTab = $nvl }
        Assert-True ([object]::ReferenceEquals($tab.SelectedTab, $nvl)) 'Co bat: tu TP sang NVL van duoc'
        $null = Invoke-UiCoBatHopThoai { $tab.SelectedTab = $tp }
        Assert-True ([object]::ReferenceEquals($tab.SelectedTab, $nvl)) 'Co bat: quay lai TP bi chan'
        Assert-Equal $calls.Count 3 'Co bat: lan quay lai TP thong bao'
        Assert-Equal ($alerts3 -join '|') '' 'Co tat: khong co hop thoai modal'
    } finally { $hostForm.Dispose(); Restore-HienThongBao }
}

Invoke-Case 'B2_va_B5_nut_bi_chan_khong_chay_truy_van_DB_khong_doi' {
    # Du lieu toi thieu cho nhom NVL Dong (btnTonDong) chay qua DatabaseHelper tren chinh fixture tam.
    Invoke-EESql @'
ALTER TABLE TTThanhPham ADD COLUMN KhoiLuongTruoc REAL;
ALTER TABLE TTThanhPham ADD COLUMN KhoiLuongSau REAL;
ALTER TABLE TTThanhPham ADD COLUMN ChieuDaiTruoc REAL;
ALTER TABLE TTThanhPham ADD COLUMN ChieuDaiSau REAL;
ALTER TABLE TTThanhPham ADD COLUMN KLBanTran REAL;
ALTER TABLE TTThanhPham ADD COLUMN GhiChu TEXT;
ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;
INSERT INTO DanhSachMaSP(id,Ten,Ma,DonVi) VALUES(9501,'C 1.02','KK-DONG-9501','M');
INSERT INTO TTThanhPham(id,DanhSachSP_ID,MaBin,Temp,ChieuDaiSau) VALUES(9501,9501,'KKDONG-9501',0,50);
'@
    $dbFile = [regex]::Match([DG_TonKhoBTP_v02.Database.DB_Base]::_connStr, 'Data Source=([^;]+)').Groups[1].Value
    $oldHelper = [DG_TonKhoBTP_v02.Database.DatabaseHelper]::_connStr
    [DG_TonKhoBTP_v02.Database.DatabaseHelper]::SetDatabasePath($dbFile)
    $calls = Set-GhiNhanThongBao
    $oldCtx = [Threading.SynchronizationContext]::Current
    [Threading.SynchronizationContext]::SetSynchronizationContext([Windows.Forms.WindowsFormsSynchronizationContext]::new())
    $hostForm = New-HostForm
    try {
        Set-KiemKeFlag $true
        $uc = [Activator]::CreateInstance((Get-KKType 'DG_TonKhoBTP_v02.UI.UC_BCTonKho'))
        $uc.Dock = [Windows.Forms.DockStyle]::Fill
        $hostForm.Controls.Add($uc)
        $null = Invoke-UiCoBatHopThoai { $hostForm.Show() }
        $grid = Get-Field $uc 'grvShowBaoCao'
        $btnXem = Get-Field $uc 'btnXemTonKho'
        $chkExcel = Get-Field $uc 'btnXuatExcel'
        $hash0 = Get-DbHash

        # B5 "Bao cao ton (Bang)": khong Excel va co tick Excel -> bi chan, nut khong bi vo hieu, luoi khong nap.
        foreach ($excel in @($false, $true)) {
            $chkExcel.Checked = $excel
            $before = $calls.Count
            $alerts = Invoke-UiCoBatHopThoai { Invoke-Handler $uc 'btnXemTonKho_Click' $btnXem } { $false } 600
            Assert-Equal ($calls.Count - $before) 1 "btnXemTonKho (Excel=$excel) phai thong bao mot lan"
            Assert-Equal $calls[$calls.Count - 1] $script:ThongDiep 'Thong diep B5'
            Assert-Equal $btnXem.Enabled 'True' "btnXemTonKho (Excel=$excel) khong bi vo hieu"
            Assert-Equal $grid.Rows.Count 0 "btnXemTonKho (Excel=$excel) khong nap bang ton"
            Assert-True (-not $grid.Columns.Contains('Button_ExcelMoi')) "btnXemTonKho (Excel=$excel) khong dung cot bang B5"
            Assert-Equal ($alerts -join '|') '' "btnXemTonKho (Excel=$excel) khong mo hop thoai/SaveFileDialog"
        }
        $chkExcel.Checked = $false
        # btnTaoBC_Khach: bi chan truoc ca thong bao "Can them du lieu".
        $before = $calls.Count
        $alerts = Invoke-UiCoBatHopThoai { Invoke-Handler $uc 'btnTaoBC_Khach_Click' $null } { $false } 600
        Assert-Equal ($calls.Count - $before) 1 'btnTaoBC_Khach phai thong bao mot lan'
        Assert-Equal ($alerts -join '|') '' 'btnTaoBC_Khach bi chan: khong mo hop thoai nao khac'
        Assert-Equal (Get-DbHash) $hash0 'Hash DB khong doi sau cac nut bi chan'

        # Nhom NVL Dong (btnTonDong) va BTP (btnBCSX) van chay khi co bat.
        $before = $calls.Count
        $alerts = Invoke-UiCoBatHopThoai { Invoke-Handler $uc 'btnTonDong_Click' $null } { $grid.Rows.Count -gt 0 }
        Assert-Equal ($calls.Count - $before) 0 'btnTonDong khong bi chan'
        Assert-True ($grid.Rows.Count -gt 0) "btnTonDong phai nap du lieu NVL Dong (hop thoai: $($alerts -join '|'))"
        Assert-Equal "$($grid.Rows[0].Cells['MaBin'].Value)" 'KKDONG-9501' 'btnTonDong hien dong NVL Dong'
        $dtBD = Get-Field $uc 'dtBatDau'; $dtKT = Get-Field $uc 'dtKetThuc'
        $dtKT.Value = $dtBD.Value
        $alerts = Invoke-UiCoBatHopThoai { Invoke-Handler $uc 'btnBCSX_Click' $null } { $false } 1500
        Assert-Equal ($calls.Count - $before) 0 'btnBCSX khong bi chan'
        Assert-True ((@($alerts | Where-Object { $_ -like 'ALERT:Th*' }).Count) -eq 1) "btnBCSX phai chay toi kiem tra ngay cua chinh no (hop thoai: $($alerts -join '|'))"

        # Co tat: btnTaoBC_Khach chay toi thong bao rieng cua no ("Can them du lieu..."), khong qua HienThongBao.
        Set-KiemKeFlag $false
        $before = $calls.Count
        $alerts = Invoke-UiCoBatHopThoai { Invoke-Handler $uc 'btnTaoBC_Khach_Click' $null } { $false } 1500
        Assert-Equal ($calls.Count - $before) 0 'Co tat: btnTaoBC_Khach khong bi chan'
        Assert-Equal $alerts.Count 1 "Co tat: btnTaoBC_Khach hien thong bao rieng (hop thoai: $($alerts -join '|'))"
        # Co tat: btnXemTonKho chay bao cao B5 that (dung cot bang B5).
        $alerts = Invoke-UiCoBatHopThoai { Invoke-Handler $uc 'btnXemTonKho_Click' $btnXem } { $grid.Columns.Contains('Button_ExcelMoi') -and $btnXem.Enabled }
        Assert-Equal ($calls.Count - $before) 0 'Co tat: btnXemTonKho khong bi chan'
        Assert-True ($grid.Columns.Contains('Button_ExcelMoi') -or (@($alerts | Where-Object { $_ -like 'MSGBOX:*' }).Count -gt 0)) "Co tat: btnXemTonKho phai chay bao cao B5 (hop thoai: $($alerts -join '|'))"
    } finally {
        $hostForm.Dispose()
        [Threading.SynchronizationContext]::SetSynchronizationContext($oldCtx)
        [DG_TonKhoBTP_v02.Database.DatabaseHelper]::_connStr = $oldHelper
        Restore-HienThongBao
    }
}

Invoke-Case 'B5_o_tim_kiem_Ton_kho_TP_bi_chan' {
    # Nhom "Ton kho TP" (groupBox3): o tim kiem btnTimKiem (goi y + chon) va cbxKieuTon khong duoc nap ton khi co bat.
    Invoke-EESql 'ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;'
    $null = Add-NhomChan -SpId 9601 -MaBin 'E1-L9601/1-01-00' -QuyCach 200 -SoCuon 3
    $tenSp = 'SP kiem ke 9601'
    $calls = Set-GhiNhanThongBao
    $oldCtx = [Threading.SynchronizationContext]::Current
    [Threading.SynchronizationContext]::SetSynchronizationContext([Windows.Forms.WindowsFormsSynchronizationContext]::new())
    $hostForm = New-HostForm
    try {
        Set-KiemKeFlag $true
        $uc = [Activator]::CreateInstance((Get-KKType 'DG_TonKhoBTP_v02.UI.UC_BCTonKho'))
        $uc.Dock = [Windows.Forms.DockStyle]::Fill
        $hostForm.Controls.Add($uc)
        $null = Invoke-UiCoBatHopThoai { $hostForm.Show() }
        $grid = Get-Field $uc 'grvShowBaoCao'
        $combo = Get-Field $uc 'btnTimKiem'
        $cbx = Get-Field $uc 'cbxKieuTon'
        $helper = Get-Field $uc '_tonKhoSearchHelper'
        $fSel = $uc.GetType().GetField('_tonKhoSelection', $script:IF)
        $mChon = $uc.GetType().GetMethod('OnTonKhoItemSelected', $script:IF)
        $mGoiY = $helper.GetType().GetMethod('RefreshSuggestions', $script:IF)
        $dt = New-Object Data.DataTable
        $null = $dt.Columns.Add('Loai', [int]); $null = $dt.Columns.Add('Id', [long]); $null = $dt.Columns.Add('GiaTri', [string])
        $null = $dt.Rows.Add(2, [DBNull]::Value, $tenSp)
        $dong = $dt.DefaultView[0]
        $daNap = { $grid.Columns.Contains('Button_ExcelMoi') -and $grid.Rows.Count -gt 0 }
        $hash0 = Get-DbHash

        # 1. Chon goi y (ItemSelected): bi chan, khong nap bang ton, khong giu lua chon.
        $before = $calls.Count
        $alerts = Invoke-UiCoBatHopThoai { $null = $mChon.Invoke($uc, [object[]]@($dong)) } $daNap 1500
        Assert-Equal ($calls.Count - $before) 1 'Co bat: chon goi y thong bao mot lan'
        Assert-Equal $calls[$calls.Count - 1] $script:ThongDiep 'Thong diep chon goi y'
        Assert-True (-not $grid.Columns.Contains('Button_ExcelMoi')) 'Co bat: chon goi y khong nap bang ton'
        Assert-True ($null -eq $fSel.GetValue($uc)) 'Co bat: khong giu lua chon ton kho'
        Assert-Equal ($alerts -join '|') '' 'Co bat: chon goi y khong mo hop thoai nao'

        # 2. Lua chon co tu truoc khi bat co + doi cbxKieuTon: bi chan, khong nap lai.
        $sel = [Activator]::CreateInstance($fSel.FieldType)
        $sel.Loai = [Enum]::ToObject($sel.Loai.GetType(), 2); $sel.GiaTri = $tenSp
        $fSel.SetValue($uc, $sel)
        $before = $calls.Count
        $alerts = Invoke-UiCoBatHopThoai { $cbx.Checked = -not $cbx.Checked } $daNap 1500
        Assert-Equal ($calls.Count - $before) 1 'Co bat: doi cbxKieuTon thong bao mot lan'
        Assert-True (-not $grid.Columns.Contains('Button_ExcelMoi')) 'Co bat: doi cbxKieuTon khong nap bang ton'
        Assert-Equal ($alerts -join '|') '' 'Co bat: doi cbxKieuTon khong mo hop thoai nao'
        $cbx.Checked = $false
        $fSel.SetValue($uc, $null)

        # 3. Go tu khoa (lay goi y, truy van ton de loc): bi chan truoc khi goi DB, khong co goi y.
        $combo.Text = $tenSp
        $before = $calls.Count
        $alerts = Invoke-UiCoBatHopThoai { $null = $mGoiY.Invoke($helper, @()) } { $combo.Items.Count -gt 0 } 1500
        Assert-Equal ($calls.Count - $before) 1 'Co bat: lay goi y thong bao mot lan'
        Assert-Equal $combo.Items.Count 0 'Co bat: khong co goi y ton kho'
        Assert-Equal ($alerts -join '|') '' 'Co bat: lay goi y khong mo hop thoai nao'
        Assert-Equal (Get-DbHash) $hash0 'Hash DB khong doi sau cac thao tac bi chan'

        # Co tat: goi y va chon nap ton nhu truoc, khong qua HienThongBao.
        # Ket qua doc co duoc nho den khi o tim kiem tro ve trong (Cleared), nen mo phong "lan go moi" truoc khi doc co tat.
        Set-KiemKeFlag $false
        $null = $uc.GetType().GetMethod('OnTonKhoCleared', $script:IF).Invoke($uc, @())
        $before = $calls.Count
        $alerts = Invoke-UiCoBatHopThoai { $null = $mGoiY.Invoke($helper, @()) } { $combo.Items.Count -gt 0 } 5000
        Assert-True ($combo.Items.Count -gt 0) "Co tat: phai co goi y (hop thoai: $($alerts -join '|'))"
        $alerts = Invoke-UiCoBatHopThoai { $null = $mChon.Invoke($uc, [object[]]@($dong)) } $daNap 8000
        Assert-Equal ($calls.Count - $before) 0 'Co tat: khong bi chan'
        Assert-True (& $daNap) "Co tat: chon goi y nap bang ton (hop thoai: $($alerts -join '|'))"
        Assert-True ($null -ne $fSel.GetValue($uc)) 'Co tat: giu lua chon ton kho'
    } finally {
        $hostForm.Dispose()
        [Threading.SynchronizationContext]::SetSynchronizationContext($oldCtx)
        Restore-HienThongBao
    }
}

Invoke-Case 'B5_o_tim_kiem_chi_doc_co_mot_lan_moi_lan_go' {
    # Moi lan go (tu luc o trong toi luc xoa trang / chon muc) chi doc co o ky tu dau: co bat thi thong bao dung 1 lan,
    # cac phim sau im lang, khong doc lai DB; chon muc va doi bo loc van doc co moi.
    Invoke-EESql 'ALTER TABLE DanhSachMaSP ADD COLUMN Ten_KhongDau TEXT;'
    $null = Add-NhomChan -SpId 9602 -MaBin 'E1-L9602/1-01-00' -QuyCach 200 -SoCuon 3
    $tenSp = 'SP kiem ke 9602'
    $calls = Set-GhiNhanThongBao
    $oldCtx = [Threading.SynchronizationContext]::Current
    [Threading.SynchronizationContext]::SetSynchronizationContext([Windows.Forms.WindowsFormsSynchronizationContext]::new())
    $hostForm = New-HostForm
    try {
        Set-KiemKeFlag $true
        $uc = [Activator]::CreateInstance((Get-KKType 'DG_TonKhoBTP_v02.UI.UC_BCTonKho'))
        $uc.Dock = [Windows.Forms.DockStyle]::Fill
        $hostForm.Controls.Add($uc)
        $null = Invoke-UiCoBatHopThoai { $hostForm.Show() }
        $grid = Get-Field $uc 'grvShowBaoCao'
        $combo = Get-Field $uc 'btnTimKiem'
        $helper = Get-Field $uc '_tonKhoSearchHelper'
        $mGoiY = $helper.GetType().GetMethod('RefreshSuggestions', $script:IF)
        $mChon = $uc.GetType().GetMethod('OnTonKhoItemSelected', $script:IF)
        $mXoa = $uc.GetType().GetMethod('OnTonKhoCleared', $script:IF)
        $dt = New-Object Data.DataTable
        $null = $dt.Columns.Add('Loai', [int]); $null = $dt.Columns.Add('Id', [long]); $null = $dt.Columns.Add('GiaTri', [string])
        $null = $dt.Rows.Add(2, [DBNull]::Value, $tenSp)
        $dong = $dt.DefaultView[0]
        $combo.Text = $tenSp

        # 1. Co bat: nhieu phim lien tiep -> thong bao dung mot lan, khong co goi y.
        $before = $calls.Count
        foreach ($i in 1..3) { $null = Invoke-UiCoBatHopThoai { $null = $mGoiY.Invoke($helper, @()) } { $false } 700 }
        Assert-Equal ($calls.Count - $before) 1 'Co bat: 3 phim lien tiep chi thong bao mot lan'
        Assert-Equal $combo.Items.Count 0 'Co bat: khong co goi y'

        # 2. Co tat giua chung (o van dang go): van giu ket qua cua ky tu dau -> im lang, khong doc lai co.
        Set-KiemKeFlag $false
        $null = Invoke-UiCoBatHopThoai { $null = $mGoiY.Invoke($helper, @()) } { $false } 700
        Assert-Equal ($calls.Count - $before) 1 'Tat co giua chung: phim sau khong thong bao them'
        Assert-Equal $combo.Items.Count 0 'Tat co giua chung: van khong co goi y (chua kiem lai co)'

        # 3. O tim kiem tro ve trong (Cleared) -> lan go sau doc co moi: co tat thi co goi y.
        $null = $mXoa.Invoke($uc, @())
        $combo.Text = $tenSp
        $null = Invoke-UiCoBatHopThoai { $null = $mGoiY.Invoke($helper, @()) } { $combo.Items.Count -gt 0 } 5000
        Assert-True ($combo.Items.Count -gt 0) 'Sau khi xoa trang: co tat thi co goi y'
        Assert-Equal ($calls.Count - $before) 1 'Sau khi xoa trang, co tat: khong thong bao'

        # 4. Bat co giua chung: phim sau van dung ket qua da nho (khong doc lai), nhung CHON MUC doc co moi va bi chan.
        Set-KiemKeFlag $true
        $hash0 = Get-DbHash   # sau lan ghi co cuoi cung; tu day khong thao tac nao duoc phep ghi DB
        $null = Invoke-UiCoBatHopThoai { $null = $mGoiY.Invoke($helper, @()) } { $false } 700
        Assert-Equal ($calls.Count - $before) 1 'Bat co giua chung: phim sau khong thong bao (da nho ket qua)'
        $alerts = Invoke-UiCoBatHopThoai { $null = $mChon.Invoke($uc, [object[]]@($dong)) } { $grid.Columns.Contains('Button_ExcelMoi') } 1500
        Assert-Equal ($calls.Count - $before) 2 'Chon muc khi co bat: doc co moi va thong bao mot lan'
        Assert-True (-not $grid.Columns.Contains('Button_ExcelMoi')) 'Chon muc khi co bat: khong nap bang ton'
        Assert-Equal (Get-DbHash) $hash0 'Hash DB khong doi'
    } finally {
        $hostForm.Dispose()
        [Threading.SynchronizationContext]::SetSynchronizationContext($oldCtx)
        Restore-HienThongBao
    }
}

Invoke-Case 'MainForm_btnXuatKho_kiem_tra_dang_nhap_truoc_roi_toi_co' -NoFixture {
    $text = [IO.File]::ReadAllText((Join-Path $script:Proj 'MainForm.cs'))
    $body = [regex]::Match($text, '(?s)private void btnXuatKho_Click\(object sender, EventArgs e\)\s*\{.*?new UC_LapKeHoachCatDay').Value
    Assert-True ($body -ne '') 'Khong tim thay btnXuatKho_Click ... new UC_LapKeHoachCatDay'
    $iAuth = $body.IndexOf('UserContext.IsAuthenticated'); $iGuard = $body.IndexOf('KiemKeKhoGuard.ChanNeuKiemKe()'); $iUc = $body.IndexOf('new UC_LapKeHoachCatDay')
    Assert-True ($iAuth -ge 0 -and $iGuard -gt $iAuth -and $iUc -gt $iGuard) "Thu tu phai la dang nhap -> co -> tao man hinh (auth=$iAuth guard=$iGuard uc=$iUc)"
    Assert-True ($body -match '(?s)if \(!UserContext\.IsAuthenticated\)\s*\{[^{}]*\}\s*if \(KiemKeKhoGuard\.ChanNeuKiemKe\(\)\) return;') 'Dong chan phai la cau lenh dau tien ngay sau khoi kiem tra dang nhap'
    Assert-Equal ([regex]::Matches($text, 'KiemKeKhoGuard').Count) 1 'MainForm chi co dung mot cho goi KiemKeKhoGuard'
    # Nut "LEN KE HOACH" (btnKeHoach_Click) khong thuoc B2, khong bi khoa (Cau 9).
    $keHoach = [regex]::Match($text, '(?s)private void btnKeHoach_Click\(object sender, EventArgs e\)\s*\{.*?\n        \}').Value
    Assert-True (-not $keHoach.Contains('ChanNeuKiemKe')) 'btnKeHoach_Click khong duoc chan'
}

Invoke-Case 'UC_BCTonKho_va_UC_NhapKho_vi_tri_tinh' -NoFixture {
    $ui = [IO.File]::ReadAllText((Join-Path $script:Proj 'UI/NghiepVuKhac/Kho/TonKho/UC_BCTonKho.cs'))
    foreach ($h in @('btnXemTonKho_Click', 'btnTaoBC_Khach_Click')) {
        Assert-True ($ui -match ("(?s)private (async )?void " + $h + "\(object sender, EventArgs e\)\s*\{\s*if \(KiemKeKhoGuard\.ChanNeuKiemKe\(\)\) return;")) "$h phai chan o cau lenh dau tien"
    }
    # O tim kiem nhom "Ton kho TP": chon goi y, doi cbxKieuTon va lay goi y deu chan.
    # Hai ham nay dat lai bo nho co (_tonKhoBiChanKiemKe = null) roi doc co moi: dong chan van la lenh kiem tra dau tien sau do.
    Assert-True ($ui -match '(?s)private async void OnTonKhoItemSelected\(DataRowView row\)\s*\{\s*_tonKhoBiChanKiemKe = null;[^\n]*\n\s*if \(KiemKeKhoGuard\.ChanNeuKiemKe\(\)\) return;') 'OnTonKhoItemSelected phai dat lai bo nho co roi chan'
    Assert-True ($ui -match '(?s)private async void OnTonKhoFilterChanged\(object sender, EventArgs e\)\s*\{\s*_tonKhoBiChanKiemKe = null;[^\n]*\n\s*if \(KiemKeKhoGuard\.ChanNeuKiemKe\(\)\) return;') 'OnTonKhoFilterChanged phai dat lai bo nho co roi chan'
    Assert-True ($ui -match 'CanSearch = _ => !TonKhoDangBiChanKiemKe\(\)') 'Goi y ton kho (_tonKhoSearchHelper.CanSearch) phai chan khi co bat'
    Assert-True ($ui -match '(?s)private bool TonKhoDangBiChanKiemKe\(\)\s*\{\s*if \(_tonKhoBiChanKiemKe == null\)\s*_tonKhoBiChanKiemKe = KiemKeKhoGuard\.ChanNeuKiemKe\(\);') 'TonKhoDangBiChanKiemKe chi doc co khi chua co ket qua nho'
    Assert-True ($ui -match '(?s)private void OnTonKhoCleared\(\)\s*\{\s*_tonKhoBiChanKiemKe = null;') 'OnTonKhoCleared phai dat lai bo nho co'
    foreach ($h in @('btnTonDong_Click', 'btnBCSX_Click')) {
        $b = [regex]::Match($ui, ("(?s)private async void " + $h + "\(object sender, EventArgs e\)\s*\{.*?\n        \}")).Value
        Assert-True ($b -ne '' -and -not $b.Contains('ChanNeuKiemKe')) "$h (NVL Dong/BTP) khong duoc chan"
    }
    $nk = [IO.File]::ReadAllText((Join-Path $script:Proj 'UI/NghiepVuKhac/Kho/NhapKho/UC_NhapKho.cs'))
    Assert-True ($nk -match '(?s)public UC_NhapKho\(\)\s*\{\s*InitializeComponent\(\);\s*(//[^\n]*\n\s*)*tabThanhPham\.Selecting \+= ') 'UC_NhapKho gan tabThanhPham.Selecting ngay sau InitializeComponent (cho phep dong chu thich)'
    Assert-Equal ([regex]::Matches($nk, 'tabThanhPham\.Selecting \+=').Count) 1 'Chi gan Selecting mot lan'
    $des = [IO.File]::ReadAllText((Join-Path $script:Proj 'UI/NghiepVuKhac/Kho/NhapKho/UC_NhapKho.Designer.cs'))
    Assert-True (-not $des.Contains('Selecting')) 'Designer UC_NhapKho khong noi Selecting (gan trong ma)'
}

if ($script:Failures.Count -gt 0) { throw ("FAIL KiemKe.Flag: " + ($script:Failures -join ' || ')) }
Write-Output 'PASS KiemKe.Flag.Tests'
