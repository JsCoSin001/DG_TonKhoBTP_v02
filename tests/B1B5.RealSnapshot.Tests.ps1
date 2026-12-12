param(
    [Parameter(Mandatory=$true)][string]$TestAssemblyPath,
    [Parameter(Mandatory=$true)][string]$ReadOnlySnapshotPath,
    [Parameter(Mandatory=$true)][string]$OracleJson
)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" $TestAssemblyPath

$snapshot=(Resolve-Path -LiteralPath $ReadOnlySnapshotPath).Path
$before=(Get-FileHash -LiteralPath $snapshot).Hash
$expected=Get-Content -LiteralPath $OracleJson -Raw | ConvertFrom-Json
Assert-EE ($expected.source_sha256 -eq $before) 'Independent SQL evidence belongs to this snapshot'
$database=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.TonKho.BC_TonKho_DB',$true)
$builder=New-Object System.Data.SQLite.SQLiteConnectionStringBuilder
$builder.DataSource=$snapshot
$builder.ReadOnly=$true
$builder.FailIfMissing=$true
try {
    [DG_TonKhoBTP_v02.Database.DB_Base]::_connStr=$builder.ConnectionString
    $method=$database.GetMethod('LayTonKhoExcelTheoLoc',[Reflection.BindingFlags]'Static,NonPublic')
    $rows=$method.Invoke($null,[object[]]@($true,$true))
    foreach($pair in @(
        @('ChieuDaiTonThucTe','source_m'),
        @('ChieuDaiLuuKho','waiting_m'),
        @('ChieuDaiTongTon','inventory_m'),
        @('ChieuDaiTonDatTruoc','reserved_m'),
        @('ChieuDaiTonKhaDung','available_m')
    )){
        $property,$key=$pair
        $total=($rows | Measure-Object -Property $property -Sum).Sum
        Assert-EE ($total -eq $expected.total.$key) "Snapshot $key expected $($expected.total.$key), C# returned $total"
        Write-Output "PASS snapshot $key = $total"
    }
    $visible=$method.Invoke($null,[object[]]@($true,$false))
    $held=@($visible | Where-Object {$_.TonCuonLeId -and $_.ChieuDaiTonThucTe -eq 0 -and $_.ChieuDaiLuuKho -gt 0})
    Assert-EE ($held.Count -eq $expected.het_with_waiting_count) "Zero source with waiting stock remains visible: $($held.Count)"
    Assert-EE ((Get-EEScalar 'PRAGMA integrity_check') -eq 'ok' -and $null -eq (Get-EEScalar 'PRAGMA foreign_key_check')) 'Read-only copy passes integrity and FK checks'
    Write-Output "PASS snapshot stock, exhausted reel with waiting stock, integrity_check and foreign_key_check"
} finally {
    Close-ExecutionEditFixture
    Assert-EE ((Get-FileHash -LiteralPath $snapshot).Hash -eq $before) 'Snapshot bytes must remain unchanged'
}
