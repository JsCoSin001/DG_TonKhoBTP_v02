param([string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$flags=[Reflection.BindingFlags]'Instance,NonPublic'
$path=$null;$form=$null
$second='22222222-2222-4222-8222-222222222222'
try {
    $path=New-EEReconciliationFixture
    $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
    $form=New-EEForm $q 'Numbering confirmation';$form.ShowInTaskbar=$false;$form.StartPosition='Manual';$form.Location=[Drawing.Point]::new(-30000,-30000)
    $script:Dialogs=New-Object 'Collections.Generic.List[string]';$script:Answer=[Windows.Forms.DialogResult]::No
    $ask=[Func[string,Windows.Forms.MessageBoxButtons,Windows.Forms.DialogResult]]{param($text,$buttons) $script:Dialogs.Add($text);return $script:Answer}
    $form.GetType().GetProperty('DialogPrompt',$flags).SetValue($form,$ask)
    $form.Show();[Windows.Forms.Application]::DoEvents()
    $grid=$form.Controls.Find('grvDsChiTietCuon',$true)[0];$grid.CurrentCell=$grid.Rows[1].Cells[0]
    $start=$form.Controls.Find('tbxSoDau_Sua',$true)[0];$end=$form.Controls.Find('tbxSoCuoi_Sua',$true)[0]
    $confirm=$form.Controls.Find('btnXacNhanDoiChieu',$true)[0];$save=$form.Controls.Find('btnLuuThayDoi',$true)[0]
    $form.Controls.Find('rtbLyDoSua',$true)[0].Text='Measured numbering change'
    $start.Text='100';$end.Text='450';$confirm.PerformClick()
    Assert-EE ($script:Dialogs.Count -eq 1) 'A same-length numbering boundary opens a conditional confirmation dialog'
    Assert-EE ($script:Dialogs[0].Contains('LE-001') -and $script:Dialogs[0].Contains('400') -and $script:Dialogs[0].Contains('500')) 'Numbering confirmation identifies the reel and old/new boundary markers'
    $draft=$form.GetType().GetField('_draft',$flags).GetValue($form)
    Assert-EE (-not $draft.Observations.ContainsKey($second) -and -not $save.Enabled -and $start.Text -eq '100' -and $end.Text -eq '450') 'Declining numbering confirmation leaves measured input unconfirmed and intact'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350 -and (Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhLanLuu') -eq 0) 'Neither accepting nor declining a row confirmation writes data'
    $script:Answer=[Windows.Forms.DialogResult]::Yes;$confirm.PerformClick()
    $preview=$form.GetType().GetField('_reconciliationPreview',$flags).GetValue($form)
    Assert-EE ($script:Dialogs.Count -eq 2 -and $preview.Valid -and $draft.Observations[$second].ConfirmNumberingChange -and $save.Enabled) 'Accepting the dialog explicitly confirms the numbering boundary'
    $grid.CurrentCell=$grid.Rows[0].Cells[0];$grid.CurrentCell=$grid.Rows[1].Cells[0];$confirm.PerformClick()
    Assert-EE ($script:Dialogs.Count -eq 2 -and $start.Text -eq '100') 'Row selection and re-confirming unchanged measurements retain explicit consent'
    $end.Text='460';$confirm.PerformClick()
    $preview=$form.GetType().GetField('_reconciliationPreview',$flags).GetValue($form)
    Assert-EE ($script:Dialogs.Count -eq 2 -and -not $preview.Valid -and -not $save.Enabled) 'A length mismatch cannot be waived by a numbering dialog'
    Assert-EE (-not $draft.Observations[$second].ConfirmNumberingChange) 'Editing a measurement invalidates previous numbering consent'
    $end.Text='450';$confirm.PerformClick()
    Assert-EE ($script:Dialogs.Count -eq 3 -and $save.Enabled) 'A later genuine numbering boundary requires fresh consent'
    $start.Text='110';$end.Text='460';$confirm.PerformClick()
    Assert-EE ($script:Dialogs.Count -eq 4 -and $save.Enabled) 'A different same-length shift also requires fresh consent'
    $form.GetType().GetMethod('ReloadPreservingDraft',$flags).Invoke($form,@())
    Assert-EE (-not $save.Enabled -and $start.Text -eq '110' -and $end.Text -eq '460') 'Reload retains measurements and requires confirmation again'
    $confirm.PerformClick()
    Assert-EE ($script:Dialogs.Count -eq 5 -and $save.Enabled) 'Reload cannot silently reuse numbering consent from the older snapshot'
    Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 350) 'All row confirmations leave stored stock unchanged before Save'
    $request=$form.GetType().GetMethod('BuildRequest',$flags).Invoke($form,@())
    $result=Invoke-EE 'Save' @($request)
    Assert-EE $result.Success ('Confirmed numbering change saves through the existing service: '+$result.Message)
    Assert-EE ((Get-EEScalar 'SELECT SoDau FROM TonCuonLe WHERE id=70') -eq 110 -and (Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 460) 'Saved numbering reflects the physical reel while preserving 350 metres'
    Write-Output 'PASS: conditional numbering consent, cancellation, invalid-length rejection, row switching, editing and reload'
} finally {if($form){$form.Dispose()};if($path){Close-ExecutionEditFixture $path}}
