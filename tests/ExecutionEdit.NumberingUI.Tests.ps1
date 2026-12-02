param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
Add-Type -ReferencedAssemblies System.Windows.Forms,System,System.Core -TypeDefinition @'
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
public static class EENumberingFormDriver {
    public static Task<bool> StartSave(Form form) {
        var previous=SynchronizationContext.Current;
        SynchronizationContext.SetSynchronizationContext(new WindowsFormsSynchronizationContext());
        try { return (Task<bool>)form.GetType().GetMethod("SaveAsync",BindingFlags.Instance|BindingFlags.NonPublic).Invoke(form,null); }
        finally { SynchronizationContext.SetSynchronizationContext(previous); }
    }
}
'@
function Save-NumberingForm {
    $task=[EENumberingFormDriver]::StartSave($form);$deadline=[DateTime]::UtcNow.AddSeconds(15)
    while(-not $task.IsCompleted -and [DateTime]::UtcNow -lt $deadline){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
    Assert-EE $task.IsCompleted 'Save must complete without a stuck dialog or continuation'
    return $task.GetAwaiter().GetResult()
}
$flags=[Reflection.BindingFlags]'Instance,NonPublic'
$path=$null;$form=$null
$second='22222222-2222-4222-8222-222222222222'
try {
    $path=New-EEReconciliationFixture
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $form=New-EEForm $q 'Numbering confirmation';$form.ShowInTaskbar=$false;$form.StartPosition='Manual';$form.Location=[Drawing.Point]::new(-30000,-30000)
    $script:Dialogs=New-Object 'Collections.Generic.List[string]';$script:Answers=New-Object 'Collections.Generic.Queue[Windows.Forms.DialogResult]'
    $ask=[Func[string,Windows.Forms.MessageBoxButtons,Windows.Forms.DialogResult]]{param($text,$buttons) $script:Dialogs.Add($text);if($script:Answers.Count){return $script:Answers.Dequeue()};return [Windows.Forms.DialogResult]::Yes}
    $form.GetType().GetProperty('DialogPrompt',$flags).SetValue($form,$ask)
    $form.Show();[Windows.Forms.Application]::DoEvents()
    $grid=$form.Controls.Find('grvDsChiTietCuon',$true)[0];$grid.CurrentCell=$grid.Rows[1].Cells[0]
    $start=$form.Controls.Find('tbxSoDau_Sua',$true)[0];$end=$form.Controls.Find('tbxSoCuoi_Sua',$true)[0];$save=$form.Controls.Find('btnLuuThayDoi',$true)[0]
    $form.Controls.Find('rtbLyDoSua',$true)[0].Text='Measured numbering change'
    $start.Text='100';$end.Text='450'
    Assert-EE ($script:Dialogs.Count -eq 0 -and $save.Enabled) 'Typing a valid same-length numbering change produces a provisional preview without dialogs'
    $draft=$form.GetType().GetField('_draft',$flags).GetValue($form)
    Assert-EE ($draft.Observations.ContainsKey($second) -and -not $draft.Observations[$second].ConfirmNumberingChange) 'Automatic input never grants numbering write consent'
    $request=$form.GetType().GetMethod('BuildRequest',$flags).Invoke($form,@())
    Assert-EE (-not (Invoke-EE 'Preview' @($request)).Valid) 'An ordinary request cannot bypass the existing numbering-consent validator'
    $script:Answers.Enqueue([Windows.Forms.DialogResult]::No)
    Assert-EE (-not (Save-NumberingForm)) 'Declining the Save-time numbering dialog cancels the write'
    Assert-EE ($script:Dialogs.Count -eq 1 -and $script:Dialogs[0].Contains('LE-001') -and $script:Dialogs[0].Contains('400') -and $script:Dialogs[0].Contains('500')) 'Numbering dialog identifies the reel and old/new boundary markers'
    Assert-EE ($save.Enabled -and $start.Text -eq '100' -and $end.Text -eq '450') 'Declining keeps the measurements available for another explicit Save attempt'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350 -and (Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhLanLuu') -eq 0) 'Declining numbering confirmation never writes data'
    $script:Answers.Enqueue([Windows.Forms.DialogResult]::Yes);$script:Answers.Enqueue([Windows.Forms.DialogResult]::No)
    Assert-EE (-not (Save-NumberingForm)) 'Accepting numbering but declining the full Save summary also cancels'
    Assert-EE ($script:Dialogs.Count -eq 3 -and -not $draft.Observations[$second].ConfirmNumberingChange) 'Consent is not cached when the full Save is cancelled'
    $end.Text='460'
    Assert-EE (-not $save.Enabled -and -not (Save-NumberingForm) -and $script:Dialogs.Count -eq 3) 'A consumption mismatch blocks Save before any numbering exception dialog'
    $end.Text='450';$start.Text='110';$end.Text='460'
    Assert-EE ($save.Enabled -and $script:Dialogs.Count -eq 3) 'Different same-length measurements are checked without interrupting typing'
    $grid.CurrentCell=$grid.Rows[0].Cells[0];$grid.CurrentCell=$grid.Rows[1].Cells[0]
    Assert-EE ($start.Text -eq '110' -and $end.Text -eq '460') 'Row selection preserves numbering measurements'
    $form.GetType().GetMethod('ReloadPreservingDraft',$flags).Invoke($form,@())
    Assert-EE ($save.Enabled -and $start.Text -eq '110' -and $end.Text -eq '460') 'Reload automatically revalidates retained measurements'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350) 'Editing and reloading never submit the draft'
    Assert-EE (Save-NumberingForm) 'Explicit Save with both confirmations persists the measured numbering'
    Assert-EE ($script:Dialogs.Count -eq 5) 'Edited/reloaded data requires fresh numbering consent and a full Save confirmation'
    Assert-EE ((Get-EEScalar 'SELECT SoDau FROM TonCuonLe WHERE id=70') -eq 110 -and (Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 460) 'Saved markers reflect the physical reel and preserve 350 metres'
    Write-Output 'PASS: automatic numbering preview; Save-only consent, both cancellations, length mismatch, selection, reload and actual save'
} finally {if($form){$form.Dispose()};if($path){Close-ExecutionEditFixture $path}}
