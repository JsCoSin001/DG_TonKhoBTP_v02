param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" $TestAssemblyPath
$type=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.Database.Kho.XuatKho.ExecutionEdit_DB',$true)
$codec=$type.GetMethod('BuildCutExportQr',[Reflection.BindingFlags]'Static,NonPublic')
$raw=$codec.Invoke($null,[object[]]@([long]187,'TP.32400606',[int]200,[int]500,[int]300,[long]1129,'DH001_01'))
Assert-EE ($raw -ceq 'xuat;v1;le;187;TP.32400606;200;500;300;1129;DH001_01') 'B4 QR exact fixture'
$raw=$codec.Invoke($null,[object[]]@([long]1,'A; %!',[int]10,[int]20,[int]10,[long]2,'ĐH 1'))
Assert-EE ($raw -ceq 'xuat;v1;le;1;A%3B%20%25%21;10;20;10;2;%C4%90H%201') 'RFC3986 UTF8 canonical encoding'
Write-Output 'PASS: canonical CUT QR vectors (physical printing separate)'
