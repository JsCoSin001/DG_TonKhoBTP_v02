param([string]$Case='All',[string]$TestAssemblyPath)
. "$PSScriptRoot/ExecutionEdit.TestSupport.ps1" -TestAssemblyPath $TestAssemblyPath
$flags=[Reflection.BindingFlags]'Instance,Public,NonPublic'
$type=$script:EEAssembly.GetType('DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.XuatKho.Frm_ChiTietThucHienKeHoach',$true)
Add-Type -ReferencedAssemblies System.Windows.Forms,System,System.Core -TypeDefinition @'
using System.Reflection;
using System.Threading;
using System.Threading.Tasks;
using System.Windows.Forms;
public static class EEDesignedFormDriver {
    public static void CommitSelection(ComboBox combo) {
        var previous = SynchronizationContext.Current;
        SynchronizationContext.SetSynchronizationContext(new WindowsFormsSynchronizationContext());
        try {
            typeof(ComboBox).GetMethod("OnSelectionChangeCommitted", BindingFlags.Instance|BindingFlags.NonPublic)
                .Invoke(combo, new object[] { System.EventArgs.Empty });
        }
        finally { SynchronizationContext.SetSynchronizationContext(previous); }
    }
    public static Task<bool> StartSave(Form form) {
        var previous = SynchronizationContext.Current;
        SynchronizationContext.SetSynchronizationContext(new WindowsFormsSynchronizationContext());
        try { return (Task<bool>)form.GetType().GetMethod("SaveAsync", BindingFlags.Instance|BindingFlags.NonPublic).Invoke(form, null); }
        finally { SynchronizationContext.SetSynchronizationContext(previous); }
    }
}
'@
function Control($name) { return $form.Controls.Find($name,$true)[0] }
function Invoke-Form($name) { return $type.GetMethod($name,$flags).Invoke($form,@()) }
function Click-PrintCell($grid,[int]$row) {
    $argsForCell=[Windows.Forms.DataGridViewCellEventArgs]::new($grid.Columns['colInTem'].Index,$row)
    $grid.GetType().GetMethod('OnCellContentClick',$flags).Invoke($grid,@($argsForCell))
}
function Save-Form {
    $task=[EEDesignedFormDriver]::StartSave($form);$deadline=[DateTime]::UtcNow.AddSeconds(12)
    while(-not $task.IsCompleted -and [DateTime]::UtcNow -lt $deadline){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
    Assert-EE $task.IsCompleted 'Save must complete without a stuck UI continuation'
    return $task.GetAwaiter().GetResult()
}
$failed=0
foreach($name in @('Binding','Input','PrintCut','ReprintCut','PrintWhole','ExportDraft','ExportIndependentDraft','ExportDependentDraft','ExportReadOnly','ExportCancelledPlan','ReasonSave','MarkerConfirm','MarkerSave','Conflict','IdenticalReload','Undo','Conversion','Whole','Closing','Rollback')) {
    if($Case -ne 'All' -and $Case -ne $name){continue}
    $path=$null;$form=$null;$empty=$null
    try {
        $path=New-ExecutionEditFixture;$null=Add-EETestCut $path
        if($name -eq 'ReprintCut'){
            Invoke-EESql "UPDATE LichSuCat SET FlgXuatKho=1,NguoiXacNhanXuat='editor',ThoiGianXuatKho='2026-12-12T00:00:00Z'"
        }
        Invoke-EESql "UPDATE B3TinhNangDuLieu SET ChoPhepSua=1 WHERE Ten='EXECUTION_EDIT';"
        if($name -eq 'Input'){Invoke-EESql 'UPDATE KeHoachCatChiTiet SET ChieuDaiCanCat=140 WHERE id=60'}
        if($name -eq 'ExportReadOnly'){Invoke-EESql "UPDATE users SET is_active=0 WHERE username='editor'"}
        if($name -eq 'ExportCancelledPlan'){Invoke-EESql "UPDATE KeHoach SET TrangThai='HUY' WHERE id=1"}
        if($name -in @('ExportIndependentDraft','ExportDependentDraft')){$null=Add-EETestCut $path 61 '22222222-2222-4222-8222-222222222222'}
        $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,[long]70)
        if($name -eq 'Conversion') {
            $converted=Invoke-EEB3 $path cut @{raw_qr='cuontp;MB001;1000;DESIGNED-CONVERT';ke_hoach_id=1;ke_hoach_hang_id=40;group_id=51;detail_id=62;end_value=1000;direction=1;operation_token='44444444-4444-4444-8444-444444444444'}
            Assert-EE $converted.ok 'Prepare converted reel in real B3'
            $generatedReel=[long](Get-EEScalar 'SELECT TonCuonLe_ID FROM KeHoachCatNhom WHERE id=51')
            $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,$null,$generatedReel)
        }
        if($name -in @('Whole','PrintWhole')) {
            $taken=Invoke-EEB3 $path take @{raw_qr='cuontp;MB001;1000;DESIGNED-TAKE';ke_hoach_id=1;ke_hoach_hang_id=40;quy_cach_cuon_chan_id=80;operation_token='55555555-5555-4555-8555-555555555555'}
            Assert-EE $taken.ok 'Prepare whole reel in real B3'
            $q=New-EEObject 'ExecutionDetailQuery' @([long]1,[long]40,[long]80,$null)
        }
        $constructor=$type.GetConstructor($flags,$null,[type[]]@($q.GetType(),[string]),$null)
        Assert-EE ($null -ne $constructor) 'Designed form must accept the existing execution query and bind actual business data'
        $empty=[Activator]::CreateInstance($type);$captions=@{}
        $pendingControls=New-Object Collections.Queue;$pendingControls.Enqueue($empty)
        while($pendingControls.Count){$parent=$pendingControls.Dequeue();foreach($c in $parent.Controls){if($c -is [Windows.Forms.Label] -and $c.Name -notin @('lblTacDong','lblTenSP','lblThongTinSP')){$captions[$c.Name]=$c.Text};$pendingControls.Enqueue($c)}}
        $empty.Dispose();$empty=$null
        $form=$constructor.Invoke(@($q,'Actual product'))
        $form.ShowInTaskbar=$false;$form.StartPosition=[Windows.Forms.FormStartPosition]::Manual
        $form.Location=[Drawing.Point]::new(-30000,-30000);$form.Opacity=0
        $form.Show();[Windows.Forms.Application]::DoEvents()
        $script:DialogAnswer=[Windows.Forms.DialogResult]::Yes
        $script:Dialogs=New-Object Collections.Generic.List[string]
        $script:DialogAction=$null
        $prompt=[Func[string,Windows.Forms.MessageBoxButtons,Windows.Forms.DialogResult]]{
            param($message,$buttons)
            $script:Dialogs.Add($message)
            $currentAnswer=$script:DialogAnswer
            if($script:DialogAction){& $script:DialogAction}
            return $currentAnswer
        }
        $type.GetProperty('DialogPrompt',$flags).SetValue($form,$prompt)
        $grid=Control 'grvDsChiTietCuon';$person=Control 'cbxNguoiThucHien';$reason=Control 'rtbLyDoSua';$errorLabel=Control 'lblTacDong';$end=Control 'tbxSoCuoi_Sua'
        $length=Control 'textBox2';$direction=Control 'cbxChieu'
        $executed=@($grid.Rows|Where-Object {$_.Tag.Done})[0];$grid.CurrentCell=$executed.Cells[0]
        if($name -eq 'Binding') {
            Assert-EE ((Control 'lblTenSP').Text -eq 'Actual product') 'Header shows the product passed from the clicked planning row'
            $scopeHeader=(Control 'lblThongTinSP').Text
            Assert-EE ($scopeHeader.Contains('LE-001') -and $scopeHeader.Contains('650') -and $scopeHeader.Contains('1/2')) 'Header identifies the selected partial reel, current stock and scoped execution progress'
            Assert-EE ($grid.Rows.Count -eq 2 -and $grid.Columns.Count -eq 8 -and $grid.Columns['colXuatKho'].ReadOnly) 'Both execution rows, read-only export status and print actions are shown'
            foreach($key in $captions.Keys){Assert-EE ((Control $key).Text -eq $captions[$key]) ('Static label unchanged: '+$key)}
            Assert-EE ($person.SelectedValue -eq 'worker') 'Selected executed row binds performer'
            Assert-EE (-not (Control 'dtNgayThucHien').Enabled) 'Stored date and time cannot be edited'
            Assert-EE ((Control 'tbxQr').ReadOnly -and (Control 'tbxNguonNhap').ReadOnly) 'Source and QR remain read-only'
            Assert-EE ($grid.Rows[1].Cells['colTrangThai'].ReadOnly) 'Pending execution cannot be created at B2'
            Assert-EE (-not (Control 'btnLuuThayDoi').Enabled) 'No changes starts with Save disabled'
            foreach($removed in @('rtbThongTinThucHien','btnBoThayDoi','btnDoiChieuDuLieuMoi','cbxLyDoSuaDong','cbxLyDoSuaMoc')){Assert-EE ($form.Controls.Find($removed,$true).Count -eq 0) ('Removed control must not be created: '+$removed)}
            $reason.Text='Shared explanation';$grid.CurrentCell=$grid.Rows[1].Cells[0]
            Assert-EE ((Control 'lblTenSP').Text -eq 'Actual product' -and (Control 'lblThongTinSP').Text -eq $scopeHeader) 'Selecting a segment does not replace the clicked parent row header'
            Assert-EE ($reason.Text -eq 'Shared explanation' -and (Control 'dtNgayThucHien').CustomFormat -eq "'—'") 'Pending row has no invented timestamp and selection keeps explanation'
            $grid.CurrentCell=$grid.Rows[0].Cells[0]
            Assert-EE ($end.ReadOnly -and $end.Text -eq '800' -and (Control 'tbxSoDau_SoCuoi_ConLai_DB').Text.Contains('650')) 'Cut base and saved historical remainder bind independently'
        }
        elseif($name -eq 'Input') {
            $reason.Text='Check actual marks'
            foreach($invalid in @('','abc','-1','2147483648','0')){
                $length.Text=$invalid
                Assert-EE (-not (Save-Form)) ('Invalid cut length refused: '+$invalid)
                Assert-EE ($errorLabel.Text.Contains('#60') -and $length.Text -eq $invalid) 'The length error identifies the segment and preserves the input'
                Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 650) 'Invalid input never writes or reuses an older valid draft'
            }
            $length.Text='140';Assert-EE ((Control 'tbxSoDau_Sua').Text -eq '0' -and $end.Text -eq '660') 'Cut length changes only the end from the pre-cut range'
            $grid.CurrentCell=$grid.Rows[1].Cells[0];$grid.CurrentCell=$grid.Rows[0].Cells[0]
            Assert-EE ($end.Text -eq '660' -and $length.Text -eq '140') 'Cut draft survives selecting another segment'
        }
        elseif($name -in @('PrintCut','ReprintCut','PrintWhole')) {
            $script:PrintedLabels=New-Object 'System.Collections.Generic.List[DG_TonKhoBTP_v02.Models.PrinterModel]'
            $printer=[Action[DG_TonKhoBTP_v02.Models.PrinterModel]]{param($label) $script:PrintedLabels.Add($label)}
            $type.GetProperty('PrintExecutionLabel',$flags).SetValue($form,$printer)
            $before=(Get-FileHash -LiteralPath $path).Hash
            $grid.CurrentCell=$grid.Rows[1].Cells[0]
            Assert-EE ($grid.Rows[1].Cells['colInTem'] -is [Windows.Forms.DataGridViewTextBoxCell]) 'Pending row has no print button'
            Click-PrintCell $grid 1
            Assert-EE ($script:PrintedLabels.Count -eq 0) 'Pending row does not print'
            if($name -eq 'PrintCut'){
                $grid.CurrentCell=$grid.Rows[0].Cells[0]
                $length.Text='140'
                $grid.CurrentCell=$grid.Rows[1].Cells[0]
                Click-PrintCell $grid 0
                Assert-EE ($script:PrintedLabels.Count -eq 1 -and $script:PrintedLabels[0].ChieuDai -eq '150' -and $script:PrintedLabels[0].MaBin -match '^xuat;v1;le;\d+;CV6;150;800;650;70;KH-TEST$') 'Clicked CUT prints the saved length and marks once, even with another row selected'
                $grid.CurrentCell=$grid.Rows[0].Cells[0]
                Assert-EE ($length.Text -eq '140') 'Printing never saves or clears the B3 draft'
            }
            elseif($name -eq 'ReprintCut'){
                $script:ReprintReason='   '
                $script:ReprintChange=$false
                $reasonPrompt=[Func[string,string]]{
                    param($caption)
                    if($script:ReprintChange){Invoke-EESql 'UPDATE LichSuCat SET FlgXuatKho=0,NguoiXacNhanXuat=NULL,ThoiGianXuatKho=NULL,GhiChuXuatKho=NULL'}
                    return $script:ReprintReason
                }
                $type.GetProperty('ReprintReasonPrompt',$flags).SetValue($form,$reasonPrompt)
                Click-PrintCell $grid 0
                Assert-EE ($script:PrintedLabels.Count -eq 0) 'Blank reprint reason does not print'
                $script:ReprintReason='Replace damaged label'
                Click-PrintCell $grid 0
                Assert-EE ($script:PrintedLabels.Count -eq 1) 'A valid reason authorizes one reprint'
                Assert-EE ((Get-FileHash -LiteralPath $path).Hash -eq $before) 'QR and reprint reason never write business data'
                $script:ReprintChange=$true
                Click-PrintCell $grid 0
                Assert-EE ($script:PrintedLabels.Count -eq 1) 'B4 change during reprint confirmation blocks dispatch'
            }
            else {
                Click-PrintCell $grid 0
                Assert-EE ($script:PrintedLabels.Count -eq 1 -and $script:PrintedLabels[0].MaBin -ceq 'cuontp;MB001;1000;DESIGNED-TAKE') 'TAKE prints the original QR once'
                Assert-EE ((Get-FileHash -LiteralPath $path).Hash -eq $before) 'Reading the TAKE label is read-only'
                Invoke-EESql 'DELETE FROM B3QrSuDung WHERE LichSuLayCuon_ID IS NOT NULL'
                Click-PrintCell $grid 0
                Assert-EE ($script:PrintedLabels.Count -eq 1 -and $errorLabel.Text.Length -gt 0) 'A TAKE without its physical QR reports the error without printing'
            }
            if($name -eq 'PrintCut'){
                Assert-EE ((Get-FileHash -LiteralPath $path).Hash -eq $before) 'Reading CUT label is read-only'
            }
        }
        elseif($name -eq 'ExportDraft') {
            $combo=Control 'cbxTrangThaiXuatKho'
            Assert-EE ($combo.Enabled -and $combo.SelectedIndex -eq 1) 'An unexported CUT binds to the second Designer entry'
            $grid.CurrentCell=$grid.Rows[1].Cells[0]
            Assert-EE (-not $combo.Enabled -and $combo.SelectedIndex -eq -1) 'Pending CUT cannot export'
            $grid.CurrentCell=$grid.Rows[0].Cells[0]
            $reason.Text='Keep the Q22 draft'
            $length.Text='140'
            $script:DialogAnswer=[Windows.Forms.DialogResult]::No
            $combo.SelectedIndex=0
            Assert-EE ((Get-EEScalar 'SELECT FlgXuatKho FROM LichSuCat') -eq 0) 'Programmatic binding does not write'
            [EEDesignedFormDriver]::CommitSelection($combo)
            Assert-EE ($combo.SelectedIndex -eq 1 -and $length.Text -eq '140') 'No restores the live flag and keeps draft'
            Assert-EE ($script:Dialogs[0].Contains('150 m') -and $script:Dialogs[0].Contains('Actual product') -and $script:Dialogs[0].Contains('#60')) 'B4 prompt identifies persisted meters, product and segment'
            Assert-EE ((Get-EEScalar 'SELECT FlgXuatKho FROM LichSuCat') -eq 0) 'No does not write'
            $script:DialogAnswer=[Windows.Forms.DialogResult]::Yes
            foreach($target in @(1,0)) {
                $combo.SelectedIndex=1-$target
                [EEDesignedFormDriver]::CommitSelection($combo)
                $deadline=[DateTime]::UtcNow.AddSeconds(12)
                while(-not $combo.Enabled -and [DateTime]::UtcNow -lt $deadline){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
                Assert-EE ($combo.Enabled -and $combo.SelectedIndex -eq (1-$target)) 'B4 completes and rebinds the new flag'
                Assert-EE ((Get-EEScalar 'SELECT FlgXuatKho FROM LichSuCat') -eq $target) 'B4 writes immediately after Yes'
                Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat') -eq 150) 'B4 uses saved length instead of draft'
                Assert-EE ($reason.Text -eq 'Keep the Q22 draft' -and $length.Text -eq '140' -and $grid.CurrentRow.Tag.DetailId -eq 60) 'Q22 keeps text, reason and row key'
                if($target -eq 1) {
                    Assert-EE ($length.ReadOnly -and -not $person.Enabled -and $grid.CurrentRow.Cells['colTrangThai'].ReadOnly) 'Exported CUT locks B3 changes'
                    Assert-EE (-not (Save-Form)) 'Draft cannot overwrite the exported CUT'
                }
            }
            Assert-EE (Save-Form) 'Cancellation lets the retained draft save after revalidation'
            Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat') -eq 140) 'B3 persists the retained draft only after explicit Save'
        }
        elseif($name -in @('ExportIndependentDraft','ExportDependentDraft')) {
            $independent=$name -eq 'ExportIndependentDraft'
            if($independent){$person.SelectedValue='inactive'}else{$length.Text='140'}
            $reason.Text='Retain the edit to cut A'
            $grid.CurrentCell=$grid.Rows[1].Cells[0]
            $combo=Control 'cbxTrangThaiXuatKho'
            $combo.SelectedIndex=0
            [EEDesignedFormDriver]::CommitSelection($combo)
            $deadline=[DateTime]::UtcNow.AddSeconds(12)
            while(-not $combo.Enabled -and [DateTime]::UtcNow -lt $deadline){[Windows.Forms.Application]::DoEvents();Start-Sleep -Milliseconds 10}
            Assert-EE ($combo.Enabled -and $combo.SelectedIndex -eq 0) 'Export B completes independently of the draft on A'
            $grid.CurrentCell=$grid.Rows[0].Cells[0]
            Assert-EE ($reason.Text -eq 'Retain the edit to cut A') 'The draft explanation survives B export'
            if($independent){
                Assert-EE ($person.SelectedValue -eq 'inactive') 'Performer draft for A survives B export'
                Assert-EE (Save-Form) 'An independent edit of A can save while B remains exported'
                Assert-EE ((Get-EEScalar 'SELECT NguoiThucHien FROM LichSuCat WHERE KeHoachCatChiTiet_ID=60') -eq 'inactive') 'A performer edit is saved'
            }else{
                Assert-EE ($length.Text -eq '140') 'Length draft for A survives B export'
                Assert-EE (-not (Save-Form)) 'A draft that would alter exported markers for B is rejected'
                Assert-EE ((Get-EEScalar 'SELECT ChieuDaiCat FROM LichSuCat WHERE KeHoachCatChiTiet_ID=60') -eq 150) 'Rejection leaves A at its saved length'
            }
            Assert-EE ((Get-EEScalar 'SELECT FlgXuatKho FROM LichSuCat WHERE KeHoachCatChiTiet_ID=61') -eq 1) 'Independent save leaves B exported'
        }
        elseif($name -in @('ExportReadOnly','ExportCancelledPlan')) {
            $combo=Control 'cbxTrangThaiXuatKho'
            Assert-EE (-not $combo.Enabled -and $combo.SelectedIndex -eq 1) 'A read-only editor displays the saved export status'
            $combo.SelectedIndex=0
            [EEDesignedFormDriver]::CommitSelection($combo)
            Assert-EE ($script:Dialogs.Count -eq 0 -and (Get-EEScalar 'SELECT FlgXuatKho FROM LichSuCat') -eq 0) 'A read-only editor never prompts or writes'
            $snapshot=Invoke-EE 'Load' @($q)
            $row=@($snapshot.Rows | Where-Object Done)[0]
            $request=New-EEObject 'ExecutionExportRequest'
            $request.Query=$q; $request.Kind=$row.Kind; $request.HistoryId=$row.HistoryId
            $request.ExpectedFlag=0; $request.TargetFlag=1
            $request.ExpectedFactoryVersion=$snapshot.Versions['FACTORY']; $request.ExpectedRow=$row
            Assert-EE (-not (Invoke-EE 'SetExportStatus' @($request)).Success) 'Direct API calls cannot bypass plan and actor checks'
        }
        elseif($name -eq 'ReasonSave') {
            $person.SelectedValue='inactive'
            Assert-EE ((Control 'btnLuuThayDoi').Enabled) 'Save stays available to report incomplete reason'
            Assert-EE (-not (Save-Form)) 'Blank explanation prevents Save'
            Assert-EE ($errorLabel.Text.Length -gt 0) 'Blank reason is explained by dynamic label'
            $reason.Text='Correct performer after checking the record'
            Assert-EE (Save-Form) 'Performer edit saves using existing transactional service'
            Assert-EE ((Get-EEScalar "SELECT NguoiThucHien FROM LichSuCat WHERE KeHoachCatChiTiet_ID=60") -eq 'inactive') 'Selected inactive performer persisted'
            Assert-EE ((Get-EEScalar "SELECT GhiChu FROM B2DieuChinhSuKien WHERE Loai='DOI_NGUOI'") -eq 'Correct performer after checking the record') 'Typed explanation is retained in immutable audit'
            Assert-EE ((Get-EEScalar "SELECT LyDo FROM B2DieuChinhSuKien WHERE Loai='DOI_NGUOI'") -eq 'INFO') 'Internal reason classification remains compatible'
            Assert-EE ((Get-EEScalar 'SELECT NguoiSua FROM B2DieuChinhLanLuu') -eq 'editor') 'Editor is separate from performer'
            Assert-EE ($reason.Text.Length -eq 0 -and -not (Control 'btnLuuThayDoi').Enabled) 'Successful save clears only completed detail draft'
        }
        elseif($name -eq 'MarkerConfirm') {
            $grid.CurrentCell=$grid.Rows[1].Cells[0];$direction.SelectedValue=-1
            $markerWarning=$errorLabel.Text
            Assert-EE ($markerWarning.Length -gt 0) 'Swapping the current reel markers also warns about the impact'
            $reason.Text='Verify the physical reel';$script:DialogAnswer=[Windows.Forms.DialogResult]::No
            Assert-EE (-not (Save-Form)) 'Rejecting marker impact confirmation cancels write'
            Assert-EE ($script:Dialogs.Count -eq 1 -and $script:Dialogs[0].Contains('LE-001') -and $script:Dialogs[0].Contains('650 m')) 'Confirmation identifies reel and unchanged length'
            Assert-EE ($reason.Text -eq 'Verify the physical reel' -and $end.Text -eq '0' -and (Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 650) 'Cancel retains complete draft without writing'
            Assert-EE ($errorLabel.Text -eq $markerWarning) 'Canceling save keeps the marker warning visible'
            $script:DialogAnswer=[Windows.Forms.DialogResult]::Yes
            $script:DialogAction={Invoke-EESql "UPDATE B3PhienBanDuLieu SET GiaTri=GiaTri+1 WHERE Khoa='FACTORY';";$script:DialogAction=$null;$script:DialogAnswer=[Windows.Forms.DialogResult]::No}
            Assert-EE (-not (Save-Form)) 'Data changed during confirmation is refused by existing version check'
            Assert-EE ($script:Dialogs.Count -eq 3) 'Accepted stale confirmation must reach Save and produce a separate reload prompt'
            Assert-EE ((Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 650) 'Stale confirmation cannot write'
        }
        elseif($name -eq 'Conflict') {
            $person.SelectedValue='inactive';$reason.Text='Retain this reason'
            Invoke-EESql "UPDATE B3PhienBanDuLieu SET GiaTri=GiaTri+1 WHERE Khoa='FACTORY';"
            $script:DialogAnswer=[Windows.Forms.DialogResult]::No
            Assert-EE (-not (Save-Form)) 'Version conflict asks before reloading'
            Assert-EE ($script:Dialogs.Count -eq 1 -and $person.SelectedValue -eq 'inactive' -and $reason.Text -eq 'Retain this reason') 'Declining reload preserves intended performer and reason'
            $script:DialogAnswer=[Windows.Forms.DialogResult]::Yes
            Assert-EE (-not (Save-Form)) 'Reload does not silently resubmit the draft'
            Assert-EE ($person.SelectedValue -eq 'inactive' -and $reason.Text -eq 'Retain this reason') 'Reload preserves the same user draft'
            Assert-EE (Save-Form) 'Explicit next Save persists revalidated draft'
        }
        elseif($name -eq 'MarkerSave') {
            $grid.CurrentCell=$grid.Rows[1].Cells[0];$direction.SelectedValue=-1;$reason.Text='Real reel marks confirmed'
            $grid.CurrentCell=$grid.Rows[0].Cells[0];$grid.CurrentCell=$grid.Rows[1].Cells[0]
            Assert-EE (Save-Form) 'Confirmed marker correction saves through the new form'
            Assert-EE ((Get-EEScalar 'SELECT SoDau FROM TonCuonLe WHERE id=70') -eq 650 -and (Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 0) 'Swapping current markers preserves 650m of stock'
            Assert-EE ((Get-EEScalar "SELECT COUNT(*) FROM B2DieuChinhSuKien WHERE Loai='DOI_MOC'") -eq 1 -and (Get-EEScalar "SELECT GhiChu FROM B2DieuChinhSuKien WHERE Loai='DOI_MOC'") -eq 'Real reel marks confirmed') 'One physical reel has one audited correction with the typed reason'
            Assert-EE ($errorLabel.Text -eq '') 'A successful save clears the warning'
        }
        elseif($name -eq 'IdenticalReload') {
            $grid.CurrentCell=$grid.Rows[1].Cells[0];$direction.SelectedValue=-1;$reason.Text='Same correction as the other editor'
            $other=New-EERequest (Invoke-EE 'Load' @($q));$otherMarker=New-EEObject 'ReelMarkerEdit'
            $otherMarker.ReelId=70;$otherMarker.NewEnd=0;$otherMarker.NewDirection=-1;$otherMarker.Reason='MARKERS';$other.ReelEdits.Add($otherMarker)
            Assert-EE (Invoke-EE 'Save' @($other)).Success 'Another editor already applies the identical marker correction'
            Assert-EE (-not (Save-Form)) 'Conflict reload does not implicitly write'
            Assert-EE (-not (Control 'btnLuuThayDoi').Enabled -and -not $type.GetProperty('HasChanges',$flags).GetValue($form)) 'Identical latest marker values leave no phantom unsaved draft'
            $closeArgs=[Windows.Forms.FormClosingEventArgs]::new([Windows.Forms.CloseReason]::UserClosing,$false)
            $beforeDialogs=$script:Dialogs.Count
            $type.GetMethod('ClosingWithDraft',$flags).Invoke($form,[object[]]@($form,$closeArgs))
            Assert-EE (-not $closeArgs.Cancel -and $script:Dialogs.Count -eq $beforeDialogs) 'Closing an identical reloaded state does not ask to save nonexistent changes'
        }
        elseif($name -eq 'Undo') {
            $grid.Rows[0].Cells['colTrangThai'].Value='Chưa thực hiện';$reason.Text='Mistaken execution, no physical cut'
            Assert-EE (Save-Form) 'Existing operation can be undone through the new grid'
            Assert-EE ($script:Dialogs.Count -eq 1 -and $script:Dialogs[0].Contains('800')) 'Undo restoration impact is confirmed before writing'
            Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM LichSuCat') -eq 0 -and (Get-EEScalar 'SELECT SoCuoi FROM TonCuonLe WHERE id=70') -eq 800) 'Undo restores stock and history atomically'
            Assert-EE ((Control 'lblThongTinSP').Text.Contains('800') -and (Control 'lblThongTinSP').Text.Contains('0/2')) 'Header refreshes stock and progress after the scoped execution is undone'
        }
        elseif($name -eq 'Closing') {
            $person.SelectedValue='inactive';$reason.Text='Keep while deciding';$script:DialogAnswer=[Windows.Forms.DialogResult]::Cancel
            $closeArgs=[Windows.Forms.FormClosingEventArgs]::new([Windows.Forms.CloseReason]::UserClosing,$false)
            $type.GetMethod('ClosingWithDraft',$flags).Invoke($form,[object[]]@($form,$closeArgs))
            Assert-EE ($closeArgs.Cancel -and $reason.Text -eq 'Keep while deciding') 'Cancel closing retains all draft data'
            $script:DialogAnswer=[Windows.Forms.DialogResult]::No;$closeArgs.Cancel=$false
            $type.GetMethod('ClosingWithDraft',$flags).Invoke($form,[object[]]@($form,$closeArgs))
            Assert-EE (-not $closeArgs.Cancel -and (Get-EEScalar 'SELECT NguoiThucHien FROM LichSuCat') -eq 'worker') 'Close without saving replaces discard button and never writes'
        }
        elseif($name -eq 'Conversion') {
            Assert-EE ($end.ReadOnly -and $end.Text -eq '1000' -and (Control 'tbxSoDau_SoCuoi_ConLai_DB').Text.Contains('800')) 'Converted reel exposes its cut base and saved 800m remainder'
            $executed.Cells['colTrangThai'].Value='Chưa thực hiện';$reason.Text='Conversion recorded by mistake'
            Assert-EE (Save-Form) 'Conversion can be undone from generated partial scope'
            Assert-EE ($form.IsDisposed -and (Get-EEScalar "SELECT COUNT(*) FROM TonCuonLe WHERE id=$generatedReel") -eq 0) 'Removing generated scope closes form after a successful atomic save'
            Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM KeHoachCatNhom WHERE id=51 AND TonCuonLe_ID IS NULL') -eq 1) 'Conversion group returns to full reel planning'
        }
        elseif($name -eq 'Whole') {
            Assert-EE ((Control 'lblThongTinSP').Text.Contains('1000') -and (Control 'lblThongTinSP').Text.Contains('1/2')) 'Whole reel header identifies the standard length and executed/planned take quantity'
            Assert-EE (-not $end.Visible -and (Control 'tbxSoDau_SoCuoi_DB').Text -eq ([string][char]0x2014)) 'Whole take has no editable markers or fabricated cut history'
            $executed.Cells['colTrangThai'].Value='Chưa thực hiện';$reason.Text='No actual whole reel was taken'
            Assert-EE (Save-Form) 'Whole take can be undone using existing status edit'
            Assert-EE ((Get-EEScalar 'SELECT COUNT(*) FROM LichSuLayCuon') -eq 0 -and (Get-EEScalar 'SELECT SoCuon FROM TTCuonDay WHERE id=30') -eq 10) 'Whole undo preserves imported reel count and clears effective take'
        }
        elseif($name -eq 'Rollback') {
            $person.SelectedValue='inactive';$reason.Text='Retain on failure'
            Invoke-EESql "CREATE TRIGGER DesignedAuditFail BEFORE INSERT ON B2DieuChinhSuKien BEGIN SELECT RAISE(ABORT,'designed_audit_failure'); END;"
            Assert-EE (-not (Save-Form)) 'Audit failure prevents successful save'
            Assert-EE ($errorLabel.Text.Length -gt 0 -and $person.SelectedValue -eq 'inactive' -and $reason.Text -eq 'Retain on failure') 'Error label and complete unsaved draft survive database failure'
            Assert-EE ((Get-EEScalar 'SELECT NguoiThucHien FROM LichSuCat') -eq 'worker' -and (Get-EEScalar 'SELECT COUNT(*) FROM B2DieuChinhLanLuu') -eq 0) 'Existing service rolls back all effects'
        }
        Write-Output ('PASS: '+$name)
    } catch {$failed++;Write-Output ('FAIL: '+$name+' - '+$_.Exception.Message)}
    finally {if($empty){$empty.Dispose()};if($form){$form.Dispose()};Close-ExecutionEditFixture $path}
}
if($failed){throw "$failed designed-form cases failed"}
