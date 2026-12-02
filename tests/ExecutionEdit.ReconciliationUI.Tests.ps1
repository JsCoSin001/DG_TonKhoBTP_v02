param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
Add-Type -ReferencedAssemblies System.Windows.Forms,System,System.Core -TypeDefinition @'
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
public static class EEReconciliationFormDriver {
    public static Task<bool> StartSave(Form form) {
        var previous=SynchronizationContext.Current;
        SynchronizationContext.SetSynchronizationContext(new WindowsFormsSynchronizationContext());
        try { return (Task<bool>)form.GetType().GetMethod("SaveAsync",BindingFlags.Instance|BindingFlags.NonPublic).Invoke(form,null); }
        finally { SynchronizationContext.SetSynchronizationContext(previous); }
    }
}
'@
$flags=[Reflection.BindingFlags]'Instance,NonPublic'
$arrow=[char]0x2192
$screenshotDirectory=Join-Path $PSScriptRoot '../artifacts/cut-reconciliation'
$null=New-Item -ItemType Directory -Path $screenshotDirectory -Force
function Save-ReconciliationScreenshot($form,[string]$name){
    $bitmap=New-Object Drawing.Bitmap($form.Width,$form.Height)
    try {$form.DrawToBitmap($bitmap,[Drawing.Rectangle]::new(0,0,$form.Width,$form.Height));$bitmap.Save((Join-Path $screenshotDirectory $name))}finally{$bitmap.Dispose()}
}
$first='11111111-1111-4111-8111-111111111111';$second='22222222-2222-4222-8222-222222222222'
foreach($case in @(@(100,70,330),@(120,50,330),@(120,70,310))) {
    $path=$null;$form=$null
    try {
        $path=New-EEReconciliationFixture
        $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
        $form=New-EEForm $q 'Wire 500 m';$form.ShowInTaskbar=$false;$form.StartPosition='Manual';$form.Location=[Drawing.Point]::new(-30000,-30000)
        $script:Dialogs=New-Object 'Collections.Generic.List[string]';$script:DialogAnswer=[Windows.Forms.DialogResult]::Yes
        $ask=[Func[string,Windows.Forms.MessageBoxButtons,Windows.Forms.DialogResult]]{param($t,$b) $script:Dialogs.Add($t);return $script:DialogAnswer}
        $form.GetType().GetProperty('DialogPrompt',$flags).SetValue($form,$ask)
        $form.Show();[Windows.Forms.Application]::DoEvents()
        $grid=$form.Controls.Find('grvDsChiTietCuon',$true)[0]
        $length=$form.Controls.Find('textBox2',$true)[0];$start=$form.Controls.Find('tbxSoDau_Sua',$true)[0];$end=$form.Controls.Find('tbxSoCuoi_Sua',$true)[0]
        foreach($removed in @('btnXacNhanDoiChieu','btnKiemTraLanTruoc','chkXacNhanDoiMoc','tbxXemTruocDoiChieu','pnlDoiChieuActions')) {
            Assert-EE ($form.Controls.Find($removed,$true).Count -eq 0) ('Minimal UI removes redundant control: '+$removed)
        }
        $reason=$form.Controls.Find('rtbLyDoSua',$true)[0];$reason.Text='Physical reel measured'
        $grid.CurrentCell=$grid.Rows[1].Cells[0]
        Assert-EE ($start.Text -eq '0' -and $end.Text -eq '350') 'Editor always describes remaining markers after the selected cut'
        $length.Text=[string]$case[1];$end.Text=[string]$case[2]
        $preview=$form.GetType().GetField('_reconciliationPreview',$flags).GetValue($form)
        if($case[0] -ne 100) {
            Assert-EE (-not $preview.Valid -and $preview.ErrorsByKey.ContainsKey($first)) 'Remaining markers detect an earlier discrepancy automatically even when the later length stays 50'
            Assert-EE (-not $form.Controls.Find('btnLuuThayDoi',$true)[0].Enabled) 'A chain discrepancy blocks Save immediately'
            Assert-EE ($form.Controls.Find('lblTacDong',$true)[0].Text.Contains('380')) 'Existing notification explains the earlier boundary mismatch'
            Save-ReconciliationScreenshot $form 'b2-needs-previous.png'
            $grid.CurrentCell=$grid.Rows[0].Cells[0]
            Assert-EE ($grid.CurrentRow.Tag.OperationToken -eq $first) 'User selects the earlier cut directly in the existing grid'
            $length.Text=[string]$case[0];$end.Text=[string](500-$case[0])
        }
        $preview=$form.GetType().GetField('_reconciliationPreview',$flags).GetValue($form)
        Assert-EE $preview.Valid 'Measured observations reconcile automatically without an extra action'
        $status=$form.Controls.Find('lblTacDong',$true)[0]
        Assert-EE ($status.Text.Contains([string]$case[2]) -and $status.Text.Contains('LE-001')) 'Existing notification identifies the reel and proposed stock'
        Assert-EE ($script:Dialogs.Count -eq 0) 'Ordinary length corrections never ask for a numbering-change exception'
        $grid.CurrentCell=$grid.Rows[1].Cells[0]
        Assert-EE ($length.Text -eq [string]$case[1] -and $end.Text -eq [string]$case[2]) 'Manually returning to a row preserves its measurements'
        Assert-EE ($preview.Rows[1].Proposed.ActualCutLength -eq $case[1]) 'Earlier correction never silently changes an entered later length'
        $save=$form.Controls.Find('btnLuuThayDoi',$true)[0];Assert-EE $save.Enabled 'Valid entered physical changes can be saved'
        if($case[0] -eq 120 -and $case[1] -eq 50) {
            Save-ReconciliationScreenshot $form 'b2-confirmed.png'
        }
        $script:DialogAnswer=[Windows.Forms.DialogResult]::No
        $task=[EEReconciliationFormDriver]::StartSave($form)
        $deadline=[DateTime]::UtcNow.AddSeconds(15)
        while(-not $task.IsCompleted -and [DateTime]::UtcNow -lt $deadline){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
        Assert-EE ($task.IsCompleted -and -not $task.GetAwaiter().GetResult()) 'Declining the Save summary cancels the write'
        Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350 -and $save.Enabled -and $length.Text -eq [string]$case[1]) 'Cancel preserves the complete draft and stored stock'
        $summary=$script:Dialogs[0]
        Assert-EE ($summary.Contains('LE-001') -and $summary.Contains('350') -and $summary.Contains([string]$case[2]) -and $summary.Contains("50 $arrow "+$case[1]+' m')) 'Save summary includes reel, previous/projected stock and actual length before/after'
        Assert-EE ($summary.Contains("0 $arrow 350") -and $summary.Contains("0 $arrow "+$case[2])) 'Save summary includes the remaining markers before and after correction'
        $script:DialogAnswer=[Windows.Forms.DialogResult]::Yes
        $expectedDialogs=2
        if($case[0] -eq 120 -and $case[1] -eq 50) {
            Invoke-EESql "UPDATE B3PhienBanDuLieu SET GiaTri=GiaTri+1 WHERE Khoa='FACTORY'"
            $task=[EEReconciliationFormDriver]::StartSave($form);$deadline=[DateTime]::UtcNow.AddSeconds(15)
            while(-not $task.IsCompleted -and [DateTime]::UtcNow -lt $deadline){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
            Assert-EE ($task.IsCompleted -and -not $task.GetAwaiter().GetResult()) 'A stale Save reloads for comparison without automatically resubmitting'
            Assert-EE ($length.Text -eq '50' -and $end.Text -eq '330' -and $save.Enabled -and $reason.Text -eq 'Physical reel measured') 'Conflict reload preserves and revalidates the complete measurement draft'
            Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350) 'A stale Save cannot update physical stock'
            $expectedDialogs=3
        }
        $task=[EEReconciliationFormDriver]::StartSave($form)
        $deadline=[DateTime]::UtcNow.AddSeconds(15)
        while(-not $task.IsCompleted -and [DateTime]::UtcNow -lt $deadline){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
        Assert-EE ($task.IsCompleted -and $task.GetAwaiter().GetResult()) ('Save completes through the actual async form handler: '+$form.Controls.Find('lblTacDong',$true)[0].Text)
        Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq $case[2]) 'Form persists the physical remaining length'
        Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=60') -eq 100 -and (Get-EEScalar 'SELECT ChieuDaiCanCat FROM KeHoachCatChiTiet WHERE id=61') -eq 50) 'Physical corrections preserve planned lengths'
        Assert-EE ($grid.Rows[0].Tag.Done -and $grid.Rows[1].Tag.Done) 'Physical corrections preserve completed status'
        Assert-EE ($script:Dialogs.Count -eq $expectedDialogs) 'Only explicit Save confirmations or conflict reloads open dialogs'
        Assert-EE (-not $save.Enabled) 'Saved draft is cleared'
        $grid.CurrentCell=$grid.Rows[1].Cells[0]
        Assert-EE (-not $save.Enabled) 'Selecting unchanged values alone never creates a fake save'
        foreach($invalid in @('','70.5','2147483648','-1')) {
            $length.Text=$invalid
            Assert-EE (-not $save.Enabled -and $status.Text.Length -gt 0) 'Invalid temporary metres block Save and display an error immediately'
            $grid.CurrentCell=$grid.Rows[0].Cells[0];$grid.CurrentCell=$grid.Rows[1].Cells[0]
            Assert-EE ($length.Text -eq $invalid -and -not $save.Enabled) 'Invalid raw input survives switching rows and cannot reuse an older observation'
        }
        $length.Text=[string]$case[1]
        Assert-EE (-not $save.Enabled) 'Returning to the saved measurements leaves no phantom save'
    } finally {if($form){$form.Dispose()};if($path){Close-ExecutionEditFixture $path}}
}
$path=$null;$form=$null
try {
    $path=New-EEReconciliationFixture
    Invoke-EESql "INSERT INTO KeHoach(id,MaKeHoach,NgayKeHoach,Users_id) VALUES(2,'KH-OTHER','2026-11-20',1); INSERT INTO KeHoachHang(id,KeHoach_ID,DanhSachMaSP_ID) VALUES(41,2,1); INSERT INTO KeHoachCatNhom(id,KeHoachHang_ID,TonCuonLe_ID) VALUES(49,41,70); INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(59,49,30);"
    $b3=Invoke-EEB3 $path cut @{raw_qr='LE-001';ke_hoach_id=2;ke_hoach_hang_id=41;group_id=49;detail_id=59;operation_token='33333333-3333-4333-8333-333333333333'};Assert-EE $b3.ok 'Cross-plan UI fixture'
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $form=New-EEForm $q 'Cross-plan wire';$form.ShowInTaskbar=$false;$form.StartPosition='Manual';$form.Location=[Drawing.Point]::new(-30000,-30000);$form.Show();[Windows.Forms.Application]::DoEvents()
    $grid=$form.Controls.Find('grvDsChiTietCuon',$true)[0]
    $form.Controls.Find('rtbLyDoSua',$true)[0].Text='Measured cross-plan chain'
    Assert-EE ($grid.Rows.Count -eq 3) 'Cross-plan dependencies are available without leaving the form'
    $grid.CurrentCell=$grid.Rows[2].Cells[0]
    Assert-EE ($grid.Rows[2].Cells['colTrangThai'].ReadOnly -and -not $form.Controls.Find('cbxNguoiThucHien',$true)[0].Enabled) 'Cross-plan expansion does not broaden undo or performer edits'
    $form.Controls.Find('tbxSoCuoi_Sua',$true)[0].Text='300'
    $grid.CurrentCell=$grid.Rows[1].Cells[0]
    $form.Controls.Find('tbxSoCuoi_Sua',$true)[0].Text='330'
    $grid.CurrentCell=$grid.Rows[0].Cells[0]
    $form.Controls.Find('textBox2',$true)[0].Text='120';$form.Controls.Find('tbxSoCuoi_Sua',$true)[0].Text='380'
    $preview=$form.GetType().GetField('_reconciliationPreview',$flags).GetValue($form)
    Assert-EE ($preview.Valid -and $preview.Rows[2].Proposed.AfterEnd -eq 300) 'Backward observations reconcile across plan boundaries'
    $form.Controls.Find('textBox2',$true)[0].Text=''
    $grid.CurrentCell=$grid.Rows[1].Cells[0]
    Assert-EE (-not $form.Controls.Find('btnLuuThayDoi',$true)[0].Enabled -and $form.Controls.Find('tbxSoCuoi_Sua',$true)[0].Text -eq '330') 'Invalid input on another row blocks a batch without losing valid measurements'
    $grid.CurrentCell=$grid.Rows[0].Cells[0]
    Assert-EE ($form.Controls.Find('textBox2',$true)[0].Text -eq '') 'An empty measurement is retained separately from valid rows'
    $form.Controls.Find('textBox2',$true)[0].Text='120'
    Assert-EE $form.Controls.Find('btnLuuThayDoi',$true)[0].Enabled 'Completing the missing measurement automatically restores a valid batch'
    Invoke-EESql "UPDATE B3PhienBanDuLieu SET GiaTri=GiaTri+1 WHERE Khoa='FACTORY'"
    $form.GetType().GetMethod('ReloadPreservingDraft',$flags).Invoke($form,@())
    Assert-EE ($form.Controls.Find('textBox2',$true)[0].Text -eq '120' -and $form.Controls.Find('btnLuuThayDoi',$true)[0].Enabled) 'Reload keeps and automatically revalidates measured inputs without writing'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 320) 'Reload never implicitly submits a valid draft'
    $form.Scale([Drawing.SizeF]::new(1.5,1.5));[Windows.Forms.Application]::DoEvents()
    foreach($name in @('textBox2','tbxSoDau_Sua','tbxSoCuoi_Sua','rtbLyDoSua','btnLuuThayDoi')) {
        $control=$form.Controls.Find($name,$true)[0]
        Assert-EE ($control.Right -le $control.Parent.ClientSize.Width -and $control.Bottom -le $control.Parent.ClientSize.Height) ('Actions remain inside their layout at 150 percent scale: '+$name+' '+$control.Bounds+' parent '+$control.Parent.ClientSize)
    }
    Save-ReconciliationScreenshot $form 'b2-150-percent.png'
} finally {if($form){$form.Dispose()};if($path){Close-ExecutionEditFixture $path}}
$path=$null;$form=$null
try {
    $path=New-EEReconciliationFixture
    Invoke-EESql 'INSERT INTO KeHoachCatChiTiet(id,KeHoachCatNhom_ID,ChieuDaiCanCat) VALUES(64,50,200),(65,50,140)'
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $form=New-EEForm $q 'Wire shortage';$form.ShowInTaskbar=$false;$form.StartPosition='Manual';$form.Location=[Drawing.Point]::new(-30000,-30000);$form.Show();[Windows.Forms.Application]::DoEvents()
    $grid=$form.Controls.Find('grvDsChiTietCuon',$true)[0];$grid.CurrentCell=$grid.Rows[1].Cells[0]
    $form.Controls.Find('textBox2',$true)[0].Text='70';$form.Controls.Find('tbxSoCuoi_Sua',$true)[0].Text='330'
    $form.Controls.Find('rtbLyDoSua',$true)[0].Text='Physical reel measured'
    $preview=$form.GetType().GetField('_reconciliationPreview',$flags).GetValue($form)
    Assert-EE ($preview.Valid -and $preview.ReelBalances[70].Shortage -eq 10) 'UI previews truth and shortage without blocking reconciliation'
    Assert-EE $form.Controls.Find('btnLuuThayDoi',$true)[0].Enabled 'Shortage does not disable saving physical truth'
    $status=$form.Controls.Find('lblTacDong',$true)[0]
    Assert-EE ($status.Text.Contains('LE-001') -and $status.Text.Contains('10')) 'Existing notification exposes projected shortage'
    $request=$form.GetType().GetMethod('BuildRequest',$flags).Invoke($form,@())
    $summary=$form.GetType().GetMethod('ConfirmationText',$flags).Invoke($form,@($request,(Invoke-EE 'Preview' @($request))))
    Assert-EE ($summary.Contains('340') -and $summary.Contains('10') -and $summary.Contains('350') -and $summary.Contains('330')) 'Save confirmation includes reservation, shortage and stock before/after'
    Save-ReconciliationScreenshot $form 'b2-shortage.png'
} finally {if($form){$form.Dispose()};if($path){Close-ExecutionEditFixture $path}}
Write-Output 'PASS: automatic inputs save all three cases; backward cross-plan validation, reload, invalid/reverted inputs and 150-percent layout'
