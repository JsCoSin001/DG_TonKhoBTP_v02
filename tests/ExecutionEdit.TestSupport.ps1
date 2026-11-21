param([string]$TestAssemblyPath)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
if(-not $TestAssemblyPath){$TestAssemblyPath=Join-Path $PSScriptRoot '../DG_TonKhoBTP_v02/bin/Debug/DG_TonKhoBTP_v02.exe'}
$script:EEAssembly = [Reflection.Assembly]::LoadFrom($TestAssemblyPath)
$null = [Reflection.Assembly]::LoadFrom((Join-Path (Split-Path $TestAssemblyPath) 'System.Data.SQLite.dll'))
$script:EEOriginalConnection = [DG_TonKhoBTP_v02.Database.DB_Base]::_connStr
function Assert-EE($condition, [string]$message) { if (-not $condition) { throw "ASSERT: $message" } }
function Invoke-EESql([string]$sql) {
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try { $cmd = $conn.CreateCommand(); $cmd.CommandText=$sql; $null=$cmd.ExecuteNonQuery(); $cmd.Dispose() } finally { $conn.Dispose() }
}
function Get-EEScalar([string]$sql) {
    $conn = [DG_TonKhoBTP_v02.Database.DB_Base]::OpenConnection()
    try { $cmd=$conn.CreateCommand(); $cmd.CommandText=$sql; $value=$cmd.ExecuteScalar(); $cmd.Dispose(); return $value } finally { $conn.Dispose() }
}
function New-ExecutionEditFixture([switch]$WithoutMigration) {
    $path=Join-Path ([IO.Path]::GetTempPath()) ('ExecutionEdit.'+[Guid]::NewGuid().ToString('N')+'.db')
    $extensionDir=(Join-Path (Split-Path (Get-Command php -ErrorAction Stop).Source) 'ext').Replace('\','/')
    $settings=@(('extension_dir="'+$extensionDir+'"'),'memory_limit=512M','date.timezone=Asia/Ho_Chi_Minh')
    foreach($extension in @('openssl','curl','fileinfo','mbstring','pdo_sqlite','sqlite3','zip')) {$settings+=('extension='+$extension)}
    [IO.File]::WriteAllText(($path+'.php.ini'),($settings -join [Environment]::NewLine),(New-Object Text.UTF8Encoding($false)))
    [DG_TonKhoBTP_v02.Database.DB_Base]::SetDatabasePath($path)
    Invoke-EESql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/execution-edit/base-schema.sql')))
    Invoke-EESql ([IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures/execution-edit/seed.sql')))
    if(-not $WithoutMigration) { Apply-ExecutionEditMigration $path }
    $login=New-Object DG_TonKhoBTP_v02.Models.LoginResult
    $login.Success=$true; $login.UserId=2; $login.UserName='editor'; $login.Name='Editor'
    [DG_TonKhoBTP_v02.Models.UserContext]::Set($login)
    return $path
}
function Apply-ExecutionEditMigration([string]$path) {
    $migration=Join-Path $PSScriptRoot '../database/Migration_B2B3_ExecutionEdit_20261026.sql'
    Assert-EE (Test-Path $migration) 'Shared execution edit schema is missing'
    Invoke-EESql ([IO.File]::ReadAllText($migration))
}
function Close-ExecutionEditFixture([string]$path) {
    [DG_TonKhoBTP_v02.Database.DB_Base]::_connStr=$script:EEOriginalConnection
    [System.Data.SQLite.SQLiteConnection]::ClearAllPools()
    if($path -and (Split-Path $path -Leaf) -like 'ExecutionEdit.*.db') {
        Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath ($path+'.php.ini') -ErrorAction SilentlyContinue
    }
}
function New-EEObject([string]$name, [object[]]$arguments=@()) {
    $type=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.Models.Kho.XuatKho.'+$name,$true)
    return [Activator]::CreateInstance($type,$arguments)
}
function New-EEForm($query,[string]$productName) {
    $formType=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.XuatKho.Frm_ChiTietThucHienKeHoach',$true)
    $constructor=$formType.GetConstructor([Reflection.BindingFlags]'Instance,Public,NonPublic',$null,[type[]]@($query.GetType(),[string]),$null)
    return $constructor.Invoke([object[]]@($query,$productName))
}
function Invoke-EE([string]$method, [object[]]$arguments=@()) {
    $type=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.ExecutionEdit_DB',$true)
    try { return ,$type.GetMethod($method,[Reflection.BindingFlags]'Static,Public').Invoke($null,$arguments) }
    catch { if($_.Exception.InnerException) { throw $_.Exception.InnerException }; throw }
}
function Invoke-EEB3([string]$path,[string]$action,[hashtable]$payload) {
    $jsonPath=$path+'.json'
    try {
        [IO.File]::WriteAllText($jsonPath,($payload | ConvertTo-Json -Depth 15),(New-Object Text.UTF8Encoding($false)))
        $ini=$path+'.php.ini'
        $output=& php -c $ini (Join-Path $PSScriptRoot 'fixtures/execution-edit/b3-bridge.php') --db $path --action $action --payload $jsonPath
        if($LASTEXITCODE -ne 0) { throw "PHP bridge failed: $output" }
        return ($output | ConvertFrom-Json)
    } finally { Remove-Item -LiteralPath $jsonPath -ErrorAction SilentlyContinue }
}
function Add-EETestCut([string]$path,[int]$detail=60,[string]$token='11111111-1111-4111-8111-111111111111') {
    $scan=Invoke-EEB3 $path scan @{raw_qr='LE-001';ke_hoach_id=1}
    Assert-EE $scan.ok 'A new fixture cut starts from a fresh B3 scan'
    $r=Invoke-EEB3 $path 'cut' @{raw_qr='LE-001';ke_hoach_id=1;ke_hoach_hang_id=40;group_id=50;detail_id=$detail;operation_token=$token;source_version=$scan.result.source_version}
    Assert-EE $r.ok "B3 cut fixture: $($r.message)"
    return $r
}
function New-EERequest($snapshot) {
    $request=New-EEObject 'ExecutionEditRequest'
    $request.Query=$snapshot.Query
    foreach($key in $snapshot.Versions.Keys) { $request.ExpectedVersions.Add($key,$snapshot.Versions[$key]) }
    return $request
}
function Add-EEUndo($request,[string]$token) {
    $edit=New-EEObject 'ExecutionRowEdit'; $edit.OperationToken=$token; $edit.Undo=$true; $edit.Reason='MISTAKE'
    $request.RowEdits.Add($edit)
}
function New-EEReconciliationFixture {
    $path=New-ExecutionEditFixture
    try {
        Invoke-EESql 'UPDATE TTCuonDay SET ChieuDai_1cuon=500,SoDau=0,SoCuoi=500 WHERE id=31; UPDATE TonCuonLe SET SoDau=0,SoCuoi=500 WHERE id=70; UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=100 WHERE id=60; UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=50 WHERE id=61;'
        $null=Add-EETestCut $path 60 '11111111-1111-4111-8111-111111111111'
        $null=Add-EETestCut $path 61 '22222222-2222-4222-8222-222222222222'
        return $path
    } catch {Close-ExecutionEditFixture $path;throw}
}
function Add-EEObservation($request,[string]$token,[int]$length,[int]$afterStart,[int]$afterEnd,[int]$direction=1,[bool]$confirmNumbering=$false) {
    $o=New-EEObject 'ExecutionCutObservation'
    $o.OperationToken=$token;$o.ActualLength=$length;$o.AfterStart=$afterStart;$o.AfterEnd=$afterEnd
    $o.CutDirection=$direction;$o.Confirmed=$true;$o.ConfirmNumberingChange=$confirmNumbering;$o.Note='Physical reel checked'
    $request.CutObservations.Add($o)
}
function Invoke-EEReconciliationPlanner($context,$observations) {
    $type=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.ExecutionReconciliationPlanner',$true)
    return $type.GetMethod('Build',[Reflection.BindingFlags]'Public,Static').Invoke($null,@($context,$observations))
}
function New-EEReconciliationContext([int[]]$RecordedLengths=@(100,50),[int[]]$PlannedLengths=@(100,50),[int]$SourceLength=500) {
    $c=New-EEObject 'ExecutionUndoContext';$c.Snapshot=New-EEObject 'ExecutionDetailSnapshot'
    $c.SourceLengths.Add([long]70,[long]$SourceLength)
    $end=$SourceLength
    for($i=0;$i -lt $RecordedLengths.Count;$i++) {
        $id=[long]($i+1);$token=if($i -eq 0){'11111111-1111-4111-8111-111111111111'}elseif($i -eq 1){'22222222-2222-4222-8222-222222222222'}else{'33333333-3333-4333-8333-333333333333'}
        $r=New-EEObject 'ExecutionDetailRow';$r.RowKey='CUT:'+($i+60);$r.Kind='CUT';$r.Done=$true;$r.PlanId=1;$r.PlanCode='KH-TEST';$r.PlanStatus='ACTIVE';$r.IsInRequestedScope=$true
        $r.ReelId=70;$r.HistoryId=$id;$r.DetailId=$i+60;$r.OperationToken=$token;$r.CutSequence=$id;$r.Length=$PlannedLengths[$i];$r.ActualCutLength=$RecordedLengths[$i];$r.CutDirection=1
        $r.BeforeStart=0;$r.BeforeEnd=$end;$r.CutStart=$end;$r.CutEnd=$end-$RecordedLengths[$i];$r.AfterStart=0;$r.AfterEnd=$r.CutEnd
        $c.ChainRows.Add($r);$c.Snapshot.Rows.Add($r)
        $h=New-Object 'Collections.Generic.Dictionary[string,object]'
        foreach($p in @{id=$id;KeHoachCatChiTiet_ID=($i+60);TonCuonLe_ID=70;LoaiNguon='CUON_LE';ChieuDaiCat=$RecordedLengths[$i];SoDauTruoc=0;SoCuoiTruoc=$end;SoDauCat=$end;SoCuoiCat=$r.CutEnd;SoDauSau=0;SoCuoiSau=$r.AfterEnd;HeSoChieu=1;DieuChinhThongSo=$null;NguoiThucHien='worker'}.GetEnumerator()){$h.Add($p.Key,$p.Value)}
        $before=New-Object 'Collections.Generic.Dictionary[string,object]';$after=New-Object 'Collections.Generic.Dictionary[string,object]'
        foreach($p in @{id=70;SoDau=0;SoCuoi=$end;TrangThai='ACTIVE';TTCuonDay_ID=31;TTThanhPham_ID=10;MaCuon='LE-001'}.GetEnumerator()){$before.Add($p.Key,$p.Value)}
        foreach($p in $before.GetEnumerator()){$after.Add($p.Key,$p.Value)}
        $after['SoCuoi']=$r.AfterEnd;if($r.AfterEnd -eq 0){$after['TrangThai']='HET'}
        $op=New-EEObject 'ExecutionOperation';$op.Token=$token;$op.Sequence=$id;$op.Kind='CUT';$op.HistoryId=$id;$op.PlanId=1;$op.ReelId=70;$op.SourceId=31
        $op.Before.Add('version',1);$op.Before.Add('reel',$before);$op.After.Add('version',1);$op.After.Add('reel',$after);$op.After.Add('history',$h)
        $c.Operations.Add($op);$c.LiveCuts.Add($id,$h);$c.PlannedCutLengths.Add($id,$PlannedLengths[$i]);$end=$r.AfterEnd
    }
    $c.CurrentReels.Add([long]70,$after)
    return $c
}
