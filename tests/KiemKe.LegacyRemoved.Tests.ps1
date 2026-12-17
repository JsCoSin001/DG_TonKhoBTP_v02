# Kiem thu Task 8: da xoa duong bao cao ton cu (spec kiem ke 2026-12-17, D6 / muc 6.5 muc 6).
# - Khong con tham chieu ma nguon / csproj / script toi TonKhoExcelReport_DB, LayTonKhoLo, LayTonKhoCuon, btnXemTonKho_Click1.
# - Assembly da build khong con kieu TonKhoExcelReport_DB va ham UC_BCTonKho.btnXemTonKho_Click1.
# - TonKhoExcelExporter va BaoCaoTonKhoLo_DB (ca 13-04, nut Word) van con.
# - Designer khong noi Click1 va moi su kien Click trong Designer van co ham xu ly (chi doc Designer, khong sua).
# Chi doc file va assembly, khong mo database. Can build Debug truoc. -Only <ten ca> chi chay mot ca.
param([string]$TestAssemblyPath, [string]$Only)
$ErrorActionPreference = 'Stop'
if (-not $TestAssemblyPath) { $TestAssemblyPath = Join-Path $PSScriptRoot '../DG_TonKhoBTP_v02/bin/Debug/DG_TonKhoBTP_v02.exe' }
$script:Assembly = [Reflection.Assembly]::LoadFrom($TestAssemblyPath)
$script:Root = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))

# Ten cu ghep tu hai nua de chinh file test nay khong bi tinh la "con tham chieu".
$script:Legacy = @(('TonKhoExcel' + 'Report_DB'), ('LayTonKho' + 'Lo'), ('LayTonKho' + 'Cuon'), ('btnXemTonKho_' + 'Click1'))

function Assert-True($Cond, [string]$Message) { if (-not $Cond) { throw "ASSERT: $Message" } }

function Invoke-Case([string]$Name, [scriptblock]$Body) {
    if ($script:Only -and $Name -cne $script:Only) { return }
    & $Body
    Write-Output "PASS $Name"
}

function Get-UiType {
    $t = @($script:Assembly.GetTypes() | Where-Object { $_.Name -ceq 'UC_BCTonKho' })
    Assert-True ($t.Count -eq 1) 'khong tim thay dung mot kieu UC_BCTonKho trong assembly'
    return $t[0]
}

# Moi *.cs, *.csproj, *.ps1 duoi DG_TonKhoBTP_v02/ va tests/ (bo bin, obj, file test nay).
function Get-SourceFiles {
    $self = [IO.Path]::GetFullPath($PSCommandPath)
    $files = @()
    foreach ($dir in @('DG_TonKhoBTP_v02', 'tests')) {
        $files += @(Get-ChildItem -Path (Join-Path $script:Root $dir) -Recurse -File |
            Where-Object { $_.Extension -in @('.cs', '.csproj', '.ps1') -and $_.FullName -notmatch '[\\/](bin|obj)[\\/]' -and [IO.Path]::GetFullPath($_.FullName) -ne $self })
    }
    return $files
}

Invoke-Case 'Khong_con_tham_chieu_legacy' {
    $hits = @()
    $files = @(Get-SourceFiles)
    Assert-True ($files.Count -gt 100) ('doc qua it file nguon: ' + $files.Count)
    foreach ($file in $files) {
        $text = [IO.File]::ReadAllText($file.FullName)
        foreach ($name in $script:Legacy) {
            if ($text.Contains($name)) { $hits += ($file.FullName.Substring($script:Root.Length) + ' -> ' + $name) }
        }
    }
    Assert-True ($hits.Count -eq 0) ('con tham chieu legacy: ' + ($hits -join '; '))
    Assert-True (-not (Test-Path -LiteralPath (Join-Path $script:Root 'DG_TonKhoBTP_v02/Database/Kho/TonKho/TonKhoExcelReport_DB.cs'))) 'file TonKhoExcelReport_DB.cs con ton tai'
}

Invoke-Case 'Assembly_khong_con_kieu_va_ham_legacy' {
    Assert-True (@($script:Assembly.GetTypes() | Where-Object { $_.Name -ceq $script:Legacy[0] }).Count -eq 0) 'assembly con kieu TonKhoExcelReport_DB'
    $ui = Get-UiType
    $flags = [Reflection.BindingFlags]'Instance,Static,Public,NonPublic'
    Assert-True ($null -eq $ui.GetMethod($script:Legacy[3], $flags)) 'UC_BCTonKho con ham btnXemTonKho_Click1'
    # Ham dang dung cua nut "Bao cao ton (Bang)" van con.
    Assert-True ($null -ne $ui.GetMethod('btnXemTonKho_Click', $flags)) 'UC_BCTonKho mat ham btnXemTonKho_Click'
}

Invoke-Case 'Giu_lai_TonKhoExcelExporter_va_BaoCaoTonKhoLo_DB' {
    $all = $script:Assembly.GetTypes()
    foreach ($name in @('TonKhoExcelExporter', 'BaoCaoTonKhoLo_DB')) {
        Assert-True (@($all | Where-Object { $_.Name -ceq $name }).Count -eq 1) "assembly mat kieu $name"
    }
}

Invoke-Case 'Designer_khong_noi_Click1' {
    $designer = Join-Path $script:Root 'DG_TonKhoBTP_v02/UI/NghiepVuKhac/Kho/TonKho/UC_BCTonKho.Designer.cs'
    $text = [IO.File]::ReadAllText($designer)
    Assert-True (-not $text.Contains($script:Legacy[3])) 'Designer van noi btnXemTonKho_Click1'
    # Moi ham xu ly Click Designer noi vao phai con trong UC_BCTonKho (Designer khong tro vao ham da xoa).
    $ui = Get-UiType
    $flags = [Reflection.BindingFlags]'Instance,Static,Public,NonPublic'
    $handlers = [regex]::Matches($text, 'new System\.EventHandler\(this\.(\w+)\)') | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
    Assert-True ($handlers.Count -gt 0) 'khong doc duoc ham xu ly nao tu Designer'
    foreach ($h in $handlers) { Assert-True ($null -ne $ui.GetMethod($h, $flags)) "Designer noi $h nhung UC_BCTonKho khong co ham nay" }
}

Write-Output 'PASS KiemKe.LegacyRemoved'
