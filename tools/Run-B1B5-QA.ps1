# RC01 QA runner: Windows PowerShell 5.1 x64. No application launch, no production DB.
[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$SourceRoot,
    [Parameter(Mandatory=$true)][string]$ReportDir,
    [string]$MSBuildPath,
    [ValidateRange(30,3600)][int]$TimeoutSeconds=300,
    [switch]$ConfirmIsolated
)
$ErrorActionPreference='Stop'
if(-not $ConfirmIsolated){throw 'Confirm offline isolated test VM, no production DB or printer, then pass -ConfirmIsolated.'}
if($PSVersionTable.PSEdition -ne 'Desktop' -or -not [Environment]::Is64BitProcess){throw 'Use Windows PowerShell 5.1 x64.'}
$root=(Resolve-Path -LiteralPath $SourceRoot).Path
$report=[IO.Path]::GetFullPath($ReportDir)
if(Test-Path -LiteralPath $report){throw 'ReportDir must be a new directory.'}
if(-not (Test-Path -LiteralPath (Join-Path $root 'DG_TonKhoBTP_v02.sln'))){throw 'Wrong SourceRoot.'}
$null=New-Item -ItemType Directory -Path $report
$log=Join-Path $report 'logs'; $null=New-Item -ItemType Directory -Path $log
$ps=Join-Path $PSHOME 'powershell.exe'
$results=New-Object 'System.Collections.Generic.List[object]'
function Record($name,$status,$exitCode,$command,$note){
    $results.Add([pscustomobject]@{Name=$name;Status=$status;ExitCode=$exitCode;Command=$command;Note=$note})
    $results | Export-Csv -LiteralPath (Join-Path $report 'runner-results.csv') -NoTypeInformation -Encoding UTF8
}
function Run-Logged([string]$name,[string]$exe,[string[]]$argv,[int]$timeout=$TimeoutSeconds){
    $argString=($argv | ForEach-Object { if($_ -match '[\s"]'){ '"'+($_ -replace '"','\"')+'"' } else { $_ } }) -join ' '
    $cmd='"'+$exe+'" '+$argString
    try {
        $p=Start-Process -FilePath $exe -ArgumentList $argString -WorkingDirectory $root -RedirectStandardOutput (Join-Path $log ($name+'.stdout.txt')) -RedirectStandardError (Join-Path $log ($name+'.stderr.txt')) -WindowStyle Hidden -PassThru
        # Keep the process handle so Windows PowerShell can read the exit code after it exits.
        $null=$p.Handle
        if(-not $p.WaitForExit($timeout*1000)){
            # Kill the timed-out process tree only, never unrelated processes.
            & "$env:SystemRoot\System32\taskkill.exe" /PID $p.Id /T /F 2>&1 | Out-File -LiteralPath (Join-Path $log ($name+'.timeout.txt')) -Encoding utf8
            Record $name 'TIMEOUT' $null $cmd 'Inspect logs; do not mark PASS.'; return $false
        }
        $exit=$p.ExitCode
        if($null -eq $exit){Record $name 'ERROR' $null $cmd 'No process exit code was available.';return $false}
        if($exit -eq 0){Record $name 'EXIT_0' $exit $cmd 'QA must inspect assertions/skips before PASS.'; return $true}
        Record $name 'NONZERO' $exit $cmd 'Inspect failure and classify ENV/TEST/PRODUCT.'; return $false
    } catch {Record $name 'ERROR' $null $cmd $_.Exception.Message; return $false}
}
$envInfo=@('UTC='+[DateTime]::UtcNow.ToString('o'),'OS='+[Environment]::OSVersion.VersionString,'PS='+$PSVersionTable.PSVersion.ToString(),'x64='+[Environment]::Is64BitProcess,'Source='+$root)
foreach($tool in @('php','python','nuget','msbuild')){ $c=Get-Command $tool -ErrorAction SilentlyContinue; if($c){$envInfo+=($tool+'='+$c.Source)}else{$envInfo+=($tool+'=NOT_FOUND')} }
$envInfo | Set-Content -LiteralPath (Join-Path $report 'environment.txt') -Encoding UTF8
$python=Get-Command py.exe -ErrorAction SilentlyContinue
$pythonArgs=@('-3')
if(-not $python){$python=Get-Command python.exe -ErrorAction SilentlyContinue;$pythonArgs=@()}
if($python){foreach($test in @('test_stock_sql.py','test_rc01_sql.py','test_kiemke_migration.py')){$null=Run-Logged $test $python.Source ($pythonArgs+@((Join-Path $root ('tests\'+$test))))}}
else{Record 'SQL' 'BLOCKED' $null '' 'Python not found.'}
if(-not $MSBuildPath){
    $ms=Get-Command msbuild -ErrorAction SilentlyContinue
    if($ms){$MSBuildPath=$ms.Source}else{
        $vswhere=Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
        if(Test-Path -LiteralPath $vswhere){$MSBuildPath=@(& $vswhere -latest -products '*' -requires Microsoft.Component.MSBuild -find 'MSBuild\**\Bin\MSBuild.exe') | Select-Object -First 1}
    }
}
if(-not $MSBuildPath -or -not (Test-Path -LiteralPath $MSBuildPath)) {Record 'Build' 'BLOCKED' $null '' 'MSBuild not found.'; exit 2}
$built=Run-Logged 'build' $MSBuildPath @((Join-Path $root 'DG_TonKhoBTP_v02.sln'),'/restore','/p:RestorePackagesConfig=true','/t:Rebuild','/p:Configuration=Debug','/p:Platform=Any CPU','/m','/nologo') 1800
$assembly=Join-Path $root 'DG_TonKhoBTP_v02\bin\Debug\DG_TonKhoBTP_v02.exe'
if(-not $built -or -not (Test-Path -LiteralPath $assembly)){Record 'CSharpSuite' 'BLOCKED' $null '' 'Fresh Debug build failed or expected assembly missing. Never use previous executable.';exit 3}
Get-FileHash -LiteralPath $assembly -Algorithm SHA256 | Format-List | Out-File -LiteralPath (Join-Path $report 'assembly-sha256.txt') -Encoding utf8
$withAssembly=@('B1B5.Stock.Tests.ps1','B1B5.Export.Tests.ps1','B1B5.LegacyLedger.Tests.ps1','B1B5.PrintLabels.Tests.ps1','B1B5.Integration.Tests.ps1','B1B5.PlanProgress.Tests.ps1','ExecutionEdit.DesignedForm.Tests.ps1','ExecutionEdit.Review.Tests.ps1','KiemKe.SignedStock.Tests.ps1','KiemKe.B1Guard.Tests.ps1','KiemKe.B1View.Tests.ps1','KiemKe.B2.Tests.ps1','KiemKe.B5.Tests.ps1','KiemKe.WaitingExport.Tests.ps1','KiemKe.LegacyRemoved.Tests.ps1','KiemKe.Flag.Tests.ps1')
$withOtherAssembly=@('LapKeHoachCatDay.ChiTiet.Tests.ps1','TaoTonDau.Tests.ps1','Inventory.NewEdit.Tests.ps1')
$withoutArgs=@('ExecutionEdit.Read.Tests.ps1','ExecutionEdit.Schema.Tests.ps1','ExecutionEdit.MigrationTransaction.Tests.ps1','ExecutionEdit.Corrections.Tests.ps1','ExecutionEdit.CutLength.Tests.ps1','ExecutionEdit.Integrity.Tests.ps1','ExecutionEdit.UndoPlan.Tests.ps1','ExecutionEdit.Undo.Tests.ps1','ExecutionEdit.UI.Tests.ps1','ExecutionEdit.Preview.Tests.ps1','ExecutionEdit.ParentDraft.Tests.ps1','ExecutionEdit.CrossApp.Tests.ps1','UC_BCTonKho.RowDetails.Tests.ps1')
foreach($test in ($withAssembly+$withOtherAssembly+$withoutArgs)){
    $path=Join-Path $root ('tests\'+$test)
    if(-not (Test-Path -LiteralPath $path)){Record $test 'BLOCKED' $null '' 'Test script missing.';continue}
    $argsForTest=@('-NoProfile','-NonInteractive','-STA','-File',$path)
    if($test -in $withAssembly){$argsForTest+=@('-TestAssemblyPath',$assembly)}
    if($test -in $withOtherAssembly){$argsForTest+=@('-AssemblyPath',$assembly)}
    $null=Run-Logged $test $ps $argsForTest
}
Write-Host "Runner complete: $report. Read logs; EXIT_0 is not an acceptance verdict. Fill TC matrix and issues."
if(@($results | Where-Object {$_.Status -ne 'EXIT_0'}).Count -gt 0){exit 1}; exit 0
