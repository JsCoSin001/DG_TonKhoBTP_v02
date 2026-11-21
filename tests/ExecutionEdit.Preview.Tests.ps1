. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1"
$path=$null;$form=$null
$output=Join-Path $PSScriptRoot '../artifacts/execution-edit'
$null=New-Item -ItemType Directory -Path $output -Force
try {
    $path=New-ExecutionEditFixture;$null=Add-EETestCut $path
    Invoke-EESql "UPDATE B3TinhNangDuLieu SET ChoPhepSua=1 WHERE Ten='EXECUTION_EDIT';"
    $type=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.XuatKho.Frm_ChiTietThucHienKeHoach',$true)
    foreach($case in @('partial','convert','whole')) {
        if($case -eq 'convert') {
            $r=Invoke-EEB3 $path cut @{raw_qr='cuontp;MB001;1000;PREVIEW-CUT';ke_hoach_id=1;ke_hoach_hang_id=40;group_id=51;detail_id=62;end_value=1000;direction=1;operation_token='66666666-6666-4666-8666-666666666666'}
            Assert-EE $r.ok 'Conversion preview fixture'
        }
        if($case -eq 'whole') {
            $r=Invoke-EEB3 $path take @{raw_qr='cuontp;MB001;1000;PREVIEW-TAKE';ke_hoach_id=1;ke_hoach_hang_id=40;quy_cach_cuon_chan_id=80;operation_token='77777777-7777-4777-8777-777777777777'}
            Assert-EE $r.ok 'Whole preview fixture'
        }
        $q=switch($case){
            'partial' {New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)}
            'convert' {New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long](Get-EEScalar 'SELECT TonCuonLe_ID FROM KeHoachCatNhom WHERE id=51'))}
            'whole' {New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,[long]80,$null)}
        }
        $form=New-EEForm $q ('Cap CV 1x6 - '+$case)
        $form.ShowInTaskbar=$false;$form.StartPosition=[Windows.Forms.FormStartPosition]::Manual
        $form.Location=New-Object Drawing.Point(-30000,-30000);$form.Opacity=0
        $form.Show();[Windows.Forms.Application]::DoEvents()
        $grid=$form.Controls.Find('grvDsChiTietCuon',$true)[0]
        Assert-EE $grid.IsHandleCreated 'Preview requires a fully laid out grid handle'
        $row=@($grid.Rows|Where-Object {$_.Tag.Done -and $(if($case -eq 'whole'){$_.Tag.Kind -eq 'TAKE'}else{$_.Tag.Kind -eq 'CUT'})})[0]
        $grid.CurrentCell=$row.Cells[0]
        $person=$form.Controls.Find('cbxNguoiThucHien',$true)[0]
        Assert-EE ($person.SelectedValue -eq 'worker') 'Selecting an executed row updates its detail fields even when the first row is pending'
        if($case -eq 'convert') {
            $end=$form.Controls.Find('tbxSoCuoi_Sua',$true)[0]
            $remaining=$form.Controls.Find('tbxSoDau_SoCuoi_ConLai_DB',$true)[0]
            Assert-EE ($end.Visible -and -not $end.ReadOnly -and $end.Text -eq '800' -and $remaining.Text.Contains('800')) 'Converted reel exposes editable remaining physical markers beside saved history'
        }
        $bitmap=New-Object Drawing.Bitmap($form.Width,$form.Height)
        try { $form.DrawToBitmap($bitmap,(New-Object Drawing.Rectangle(0,0,$form.Width,$form.Height)));$bitmap.Save((Join-Path $output ($case+'.png')),[Drawing.Imaging.ImageFormat]::Png) } finally {$bitmap.Dispose()}
        $form.Dispose();$form=$null
    }
    Write-Output 'PASS: rendered three actual WinForms cases using isolated fixtures'
} finally { if($form){$form.Dispose()};Close-ExecutionEditFixture $path }
