param([string]$PlaywrightModule=$env:B3_PLAYWRIGHT_MODULE,[string]$BrowserExecutable=$env:B3_BROWSER_EXECUTABLE)
$ErrorActionPreference='Stop'
$repository=[IO.Path]::GetFullPath((Join-Path $PSScriptRoot '..'))
Push-Location $repository
try {
    $output=Join-Path $repository 'artifacts/cut-reconciliation/verification'
    $null=New-Item -ItemType Directory -Path $output -Force
    $msbuild=(Get-Command MSBuild -ErrorAction SilentlyContinue).Source
    if(-not $msbuild){$msbuild='C:/Program Files/Microsoft Visual Studio/18/Community/MSBuild/Current/Bin/MSBuild.exe'}
    & $msbuild DG_TonKhoBTP_v02/DG_TonKhoBTP_v02.csproj /t:Build /p:Configuration=Debug /p:Platform=AnyCPU /nologo /v:quiet *> "$output/build.log"
    if($LASTEXITCODE -ne 0){throw "Build failed: $output/build.log"}
    $scripts=@(Get-ChildItem tests/ExecutionEdit*.Tests.ps1 | Where-Object {$_.Name -ne 'ExecutionEdit.RealDatabase.Tests.ps1'} | Sort-Object Name)
    foreach($script in $scripts){
        & powershell -NoProfile -ExecutionPolicy Bypass -STA -File $script.FullName *> (Join-Path $output ($script.BaseName+'.log'))
        if($LASTEXITCODE -ne 0){throw "Failed: $($script.Name); see $output"}
        Write-Output "PASS: $($script.Name)"
    }
    $scoped=@('CanonicalReelParameters','ReconciledStock','ReconciledWorklist','ContinuousCutSession','PartialQrPrefixLookup','ConcurrencyAndIdempotency','CutMarkerAdjustment','PartialCutMarkers','PlanWorklistPage','OperationLedger','AdjustedReelVersion') | ForEach-Object {"integrations/B3/tests/Feature/B3/$($_)Test.php"}
    & php integrations/B3/vendor/bin/phpunit -c integrations/B3/phpunit.xml @scoped *> "$output/php-scoped.log"
    if($LASTEXITCODE -ne 0){throw "B3 feature regression failed: $output/php-scoped.log"}
    & php integrations/B3/vendor/bin/phpunit -c integrations/B3/phpunit.xml --log-junit "$output/php-full.xml" *> "$output/php-full.log"
    $fullExit=$LASTEXITCODE
    if(-not (Test-Path "$output/php-full.xml")){throw 'PHPUnit did not produce full-suite results'}
    $full=[xml](Get-Content "$output/php-full.xml" -Raw)
    $baseline=Get-Content docs/verification/2026-11-20-b3-baseline.json -Raw | ConvertFrom-Json
    $failures=@($full.SelectNodes('//testcase[failure or error]')|ForEach-Object {$_.classname+'::'+$_.name})
    $new=@($failures|Where-Object {$_ -notin $baseline.baseline_failing_tests})
    if($new.Count -gt 0){throw ('New PHP failures: '+($new -join ', '))}
    if($fullExit -ne 0 -and $failures.Count -eq 0){throw 'Unexpected PHPUnit failure without test results'}
    Write-Output "B3 full suite: $($full.SelectNodes('//testcase').Count) tests; $($failures.Count) pre-existing failures/errors; $($new.Count) new failures."
    if(-not $PlaywrightModule){throw 'Supply -PlaywrightModule; browser coverage must actually run'}
    $env:B3_PLAYWRIGHT_MODULE=$PlaywrightModule
    if($BrowserExecutable){$env:B3_BROWSER_EXECUTABLE=$BrowserExecutable}
    $javascript=@(Get-ChildItem integrations/B3/tests/JavaScript/*.cjs | Sort-Object Name | ForEach-Object {$_.FullName})
    & node --test --test-concurrency=2 --test-reporter=tap @javascript *> "$output/javascript.log"
    if($LASTEXITCODE -ne 0){throw "JavaScript/browser regression failed: $output/javascript.log"}
    $javascriptResult=Get-Content "$output/javascript.log" -Raw
    if($javascriptResult -notmatch '# skipped 0'){throw 'Browser checks were skipped or did not complete'}
    & powershell -NoProfile -ExecutionPolicy Bypass -File tests/B3ReconciliationPackage.Tests.ps1 *> "$output/package.log"
    if($LASTEXITCODE -ne 0){throw "Package verification failed: $output/package.log"}
    $summary=[ordered]@{build_exit=0;root_scripts=$scripts.Count;scoped_php_exit=0;full_php_exit=$fullExit;full_php_tests=$full.SelectNodes('//testcase').Count;pre_existing_php_failures=$failures.Count;new_php_failures=$new.Count;javascript_exit=0;javascript_skipped=0;package_exit=0;production_database_used=$false}
    [IO.File]::WriteAllText((Join-Path $output 'summary.json'),($summary|ConvertTo-Json),(New-Object Text.UTF8Encoding($false)))
    Write-Output "PASS: reconciliation checks and package; full PHP suite retains $($failures.Count) documented baseline failures/errors."
} finally {Pop-Location}
