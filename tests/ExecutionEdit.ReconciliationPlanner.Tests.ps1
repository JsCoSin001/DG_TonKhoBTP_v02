param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$first='11111111-1111-4111-8111-111111111111';$second='22222222-2222-4222-8222-222222222222'
foreach($case in @(@(100,70,330),@(120,50,330),@(120,70,310))) {
    $c=New-EEReconciliationContext;$r=New-EEObject 'ExecutionEditRequest'
    Add-EEObservation $r $second $case[1] 0 $case[2]
    $p=Invoke-EEReconciliationPlanner $c $r.CutObservations
    if($case[0] -ne 100) {
        Assert-EE (-not $p.Preview.Valid) 'A later observation cannot silently change earlier consumption'
        Assert-EE ($p.Preview.ErrorsByKey.ContainsKey($first)) 'The earlier cut is identified'
        Add-EEObservation $r $first $case[0] 0 (500-$case[0])
        $p=Invoke-EEReconciliationPlanner $c $r.CutObservations
    }
    Assert-EE $p.Preview.Valid "Actual $($case[0])/$($case[1]) must reconcile"
    $last=$p.Preview.Rows | Where-Object {$_.Stored.OperationToken -eq $second}
    Assert-EE ($last.Proposed.AfterEnd -eq $case[2] -and $last.Proposed.ActualCutLength -eq $case[1] -and $last.Proposed.Length -eq 50) 'Actual markers update; planned 50 stays'
    Assert-EE ($c.ChainRows[0].ActualCutLength -eq 100 -and $c.ChainRows[1].AfterEnd -eq 350) 'Input state is immutable'
}
$c=New-EEReconciliationContext;$r=New-EEObject 'ExecutionEditRequest'
Add-EEObservation $r $first 120 0 380
Add-EEObservation $r $second 50 0 350
Assert-EE (-not (Invoke-EEReconciliationPlanner $c $r.CutObservations).Preview.Valid) 'Contradictory confirmed later markers are preserved and rejected'
$r=New-EEObject 'ExecutionEditRequest';Add-EEObservation $r $first 80 0 420
$p=Invoke-EEReconciliationPlanner $c $r.CutObservations
Assert-EE ($p.Preview.Valid -and $p.Preview.Rows[0].Proposed.Done -and $p.Preview.Rows[1].Proposed.AfterEnd -eq 370) 'Actual 80 fulfils planned 100 and propagates without reopening'
$r=New-EEObject 'ExecutionEditRequest';Add-EEObservation $r $first 100 10 410 1 $true
$p=Invoke-EEReconciliationPlanner $c $r.CutObservations
Assert-EE ($p.Preview.Valid -and $p.Preview.Rows[0].Proposed.BeforeEnd -eq 510 -and $p.Preview.Rows[1].Proposed.AfterStart -eq 10) 'Confirmed numbering changes preserve physical length'
$r=New-EEObject 'ExecutionEditRequest';Add-EEObservation $r $first 100 400 0 1
$p=Invoke-EEReconciliationPlanner $c $r.CutObservations
Assert-EE ($p.Preview.Valid -and $p.Preview.Rows[0].Proposed.AfterStart -eq 400) 'Post-cut reversal is explicit and persists'
foreach($bad in @(@(0,0,400,1),@(100,-1,399,1),@(100,0,400,0),@(2147483647,0,400,1))) {
    $r=New-EEObject 'ExecutionEditRequest';Add-EEObservation $r $first $bad[0] $bad[1] $bad[2] $bad[3]
    Assert-EE (-not (Invoke-EEReconciliationPlanner $c $r.CutObservations).Preview.Valid) 'Invalid length, direction or overflow is rejected'
}
$c=New-EEReconciliationContext @(500) @(100);$r=New-EEObject 'ExecutionEditRequest';Add-EEObservation $r $first 500 0 0 1
Assert-EE (Invoke-EEReconciliationPlanner $c $r.CutObservations).Preview.Valid 'Zero remaining retains an explicit cutting direction'
$c=New-EEReconciliationContext;$c.ChainRows[0].PlanStatus='HUY';$r=New-EEObject 'ExecutionEditRequest';Add-EEObservation $r $second 70 0 330
Assert-EE (Invoke-EEReconciliationPlanner $c $r.CutObservations).Preview.Valid 'Unchanged cancelled history can be a read-only anchor'
$c.ChainRows[1].PlanStatus='HUY';Assert-EE (-not (Invoke-EEReconciliationPlanner $c $r.CutObservations).Preview.Valid) 'Cancelled history cannot be changed'
Write-Output 'PASS: backward/forward actual reconciliation, immutable input, confirmations, numbering, direction, HET, bounds and HUY'
