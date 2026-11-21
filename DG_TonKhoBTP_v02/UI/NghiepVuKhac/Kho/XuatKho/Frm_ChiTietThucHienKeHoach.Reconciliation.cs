using DG_TonKhoBTP_v02.Database.Kho.XuatKho;
using DG_TonKhoBTP_v02.Models.Kho.XuatKho;
using System;
using System.Collections.Generic;
using System.Drawing;
using System.Globalization;
using System.Linq;
using System.Windows.Forms;

namespace DG_TonKhoBTP_v02.UI.NghiepVuKhac.Kho.XuatKho
{
    public partial class Frm_ChiTietThucHienKeHoach
    {
        private sealed class ObservationInput
        {
            internal string Length = "", Start = "", End = "";
            internal int Direction;
            internal bool Numbering;
        }
        private readonly Dictionary<string, ObservationInput> _editorInputs = new Dictionary<string, ObservationInput>();
        private ExecutionReconciliationPreview? _reconciliationPreview;
        private Button btnXacNhanDoiChieu = null!, btnKiemTraLanTruoc = null!;
        private CheckBox chkXacNhanDoiMoc = null!;
        private TextBox tbxXemTruocDoiChieu = null!;

        private IEnumerable<ExecutionDetailRow> DisplayRows()
        {
            var chainTokens = new HashSet<string>(_snapshot.ReelChainRows.Select(x => x.OperationToken));
            return _snapshot.Rows.Where(x => x.Kind == "TAKE")
                .Concat(_snapshot.ReelChainRows.OrderBy(x => x.CutSequence))
                .Concat(_snapshot.Rows.Where(x => x.Kind != "TAKE" && !chainTokens.Contains(x.OperationToken)));
        }
        private bool HasUnconfirmedInputs => _editorInputs.Any(p => !_draft.Observations.ContainsKey(p.Key) && InputDiffers(p.Key, p.Value));
        private bool InputDiffers(string token, ObservationInput input)
        {
            var row = _snapshot.ReelChainRows.Concat(_snapshot.Rows).FirstOrDefault(x => x.OperationToken == token);
            return row == null || !ParseLength(input.Length, out int length) || !ParseMarker(input.Start, out int start) ||
                !ParseMarker(input.End, out int end) || length != row.ActualCutLength || start != row.AfterStart ||
                end != row.AfterEnd || input.Direction != row.CutDirection;
        }
        private static bool ParseMarker(string text, out int value) => int.TryParse(text, NumberStyles.None, CultureInfo.InvariantCulture, out value) && value >= 0;

        private void ConfigureReconciliationControls()
        {
            var grid = grvDsChiTietCuon;
            grid.Columns.Insert(0, new DataGridViewTextBoxColumn { Name = "colMaKeHoach", HeaderText = "Kế hoạch", Width = 100, ReadOnly = true });
            grid.Columns["colChieuDai"].HeaderText = "Kế hoạch (m)";
            grid.Columns.Insert(3, new DataGridViewTextBoxColumn { Name = "colChieuDaiThucTe", HeaderText = "Thực tế (m)", Width = 85, ReadOnly = true });
            grid.Columns.Insert(4, new DataGridViewTextBoxColumn { Name = "colDoiChieu", HeaderText = "Đối chiếu", Width = 160, ReadOnly = true });
            grid.Columns["colMaCuon"].MinimumWidth = 125;
            label13.Text = "Đang ghi trong hệ thống"; label8.Text = "Đối chiếu thực tế sau lần cắt";
            label14.Text = "Thực tế đã lưu (m)"; label15.Text = "Thực tế cắt (m)";
            label9.Text = "Số đầu còn lại"; label10.Text = "Số cuối còn lại"; label11.Text = "Chiều cắt";
            btnXacNhanDoiChieu = new Button { Name = "btnXacNhanDoiChieu", Text = "Xác nhận đối chiếu", AutoSize = true, Height = 30 };
            btnKiemTraLanTruoc = new Button { Name = "btnKiemTraLanTruoc", Text = "Kiểm tra lần trước", AutoSize = true, Height = 30 };
            chkXacNhanDoiMoc = new CheckBox { Name = "chkXacNhanDoiMoc", Text = "Xác nhận đổi mốc / chiều tại ranh giới này", AutoSize = true, Dock = DockStyle.Fill };
            tbxXemTruocDoiChieu = new TextBox { Name = "tbxXemTruocDoiChieu", ReadOnly = true, Multiline = true, ScrollBars = ScrollBars.Vertical, Dock = DockStyle.Fill,
                Font = new Font("Tahoma", 9F), BackColor = SystemColors.ControlLight, BorderStyle = BorderStyle.FixedSingle };
            var actions = new FlowLayoutPanel { Name = "pnlDoiChieuActions", Dock = DockStyle.Fill, AutoSize = false, WrapContents = false, Margin = Padding.Empty };
            actions.Controls.Add(btnXacNhanDoiChieu); actions.Controls.Add(btnKiemTraLanTruoc);
            tableLayoutPanel3.SuspendLayout();
            tableLayoutPanel3.RowCount = 11;
            tableLayoutPanel3.SetCellPosition(label12, new TableLayoutPanelCellPosition(0, 9));
            tableLayoutPanel3.SetCellPosition(rtbLyDoSua, new TableLayoutPanelCellPosition(0, 10));
            tableLayoutPanel3.Controls.Add(chkXacNhanDoiMoc, 0, 6);
            tableLayoutPanel3.Controls.Add(actions, 0, 7);
            tableLayoutPanel3.Controls.Add(tbxXemTruocDoiChieu, 0, 8);
            foreach (Control control in new Control[] { label13, label8, label12, rtbLyDoSua, chkXacNhanDoiMoc, actions, tbxXemTruocDoiChieu })
                tableLayoutPanel3.SetColumnSpan(control, 4);
            int[] heights = { 26, 30, 28, 28, 30, 28, 26, 36, 100, 24, 65 };
            tableLayoutPanel3.RowStyles.Clear();
            foreach (int height in heights) tableLayoutPanel3.RowStyles.Add(new RowStyle(SizeType.Absolute, height));
            tableLayoutPanel3.Height = heights.Sum() + 6; tableLayoutPanel2.Height = 130;
            tableLayoutPanel3.ResumeLayout();
            tabPage1.AutoScroll = true; tableLayoutPanel4.Height = 112;
            var area = Screen.FromControl(this).WorkingArea;
            MinimumSize = new Size(1100, 700);
            ClientSize = new Size(Math.Max(1100, Math.Min(1480, area.Width - 48)), Math.Max(700, Math.Min(850, area.Height - 60)));
            ClientSizeChanged += (s, e) => FitReconciliationColumns();
            Layout += (s, e) => FitReconciliationColumns();
            FitReconciliationColumns();
            btnXacNhanDoiChieu.Click += (s, e) => ConfirmSelectedObservation();
            btnKiemTraLanTruoc.Click += (s, e) => SelectPreviousReconciliationRow();
            tbxSoDau_Sua.TextChanged += (s, e) => ReconciliationInputChanged();
            tbxSoCuoi_Sua.TextChanged += (s, e) => ReconciliationInputChanged();
            chkXacNhanDoiMoc.CheckedChanged += (s, e) => ReconciliationInputChanged();
        }

        private void FitReconciliationColumns()
        {
            int width = Math.Max(460, (int)(ClientSize.Width * .52));
            if (panel1.Width != width) panel1.Width = width;
        }

        private ObservationInput ReadObservationInput() => new ObservationInput { Length = textBox2.Text, Start = tbxSoDau_Sua.Text,
            End = tbxSoCuoi_Sua.Text, Direction = cbxChieu.SelectedValue is int direction ? direction : 0, Numbering = chkXacNhanDoiMoc.Checked };

        private void BindObservationEditor(ExecutionDetailRow row, bool undoing)
        {
            _editorInputs.TryGetValue(row.OperationToken, out var input);
            textBox2.Text = input?.Length ?? row.ActualCutLength?.ToString(CultureInfo.InvariantCulture) ?? "";
            tbxSoDau_Sua.Text = input?.Start ?? row.AfterStart.ToString(CultureInfo.InvariantCulture);
            tbxSoCuoi_Sua.Text = input?.End ?? row.AfterEnd.ToString(CultureInfo.InvariantCulture);
            cbxChieu.SelectedValue = input?.Direction ?? row.CutDirection;
            chkXacNhanDoiMoc.Checked = input?.Numbering ?? false;
            bool editable = !_saving && _snapshot.EditingEnabled && row.PlanStatus == "ACTIVE" && !undoing;
            textBox2.ReadOnly = tbxSoDau_Sua.ReadOnly = tbxSoCuoi_Sua.ReadOnly = !editable;
            tbxSoDau_Sua.Enabled = tbxSoCuoi_Sua.Enabled = true;
            cbxChieu.Enabled = chkXacNhanDoiMoc.Enabled = editable;
        }
        private void BindReconciliationActions(ExecutionDetailRow? row)
        {
            bool undoing = row?.ReelId != null && _draft.RowEdits.Values.Any(x => x.Undo && _snapshot.Rows.Any(r => r.OperationToken == x.OperationToken && r.ReelId == row.ReelId));
            btnXacNhanDoiChieu.Enabled = !_saving && _snapshot.EditingEnabled && IsCutEditor(row) && row!.PlanStatus == "ACTIVE" && !undoing;
            btnKiemTraLanTruoc.Enabled = !_saving && row?.ReelId != null && _snapshot.ReelChainRows.Any(x => x.ReelId == row.ReelId && x.CutSequence < row.CutSequence);
            chkXacNhanDoiMoc.Visible = IsCutEditor(row);
            if (!IsCutEditor(row)) { tbxSoDau_Sua.ReadOnly = tbxSoCuoi_Sua.ReadOnly = true; }
            RenderReconciliationPreview();
        }
        private void ReconciliationInputChanged()
        {
            var row = SelectedRow();
            if (_binding || _saving || !IsCutEditor(row) || row!.PlanStatus != "ACTIVE" || textBox2.ReadOnly) return;
            _editorInputs[row.OperationToken] = ReadObservationInput();
            _draft.RemoveObservation(row.OperationToken);
            Changed();
        }
        private void ConfirmSelectedObservation()
        {
            var row = SelectedRow();
            if (row == null || !btnXacNhanDoiChieu.Enabled) return;
            var input = ReadObservationInput();
            if (!ParseLength(input.Length, out int length) || !ParseMarker(input.Start, out int start) || !ParseMarker(input.End, out int end))
            { ShowError("Nhập chiều dài dương và các mốc bằng mét nguyên không âm."); UpdateDraftState(); return; }
            _editorInputs[row.OperationToken] = input;
            _draft.SetObservation(new ExecutionCutObservation { OperationToken = row.OperationToken, ActualLength = length,
                AfterStart = start, AfterEnd = end, CutDirection = input.Direction, Confirmed = true,
                ConfirmNumberingChange = input.Numbering, Note = rtbLyDoSua.Text });
            Changed();
        }
        private void SelectPreviousReconciliationRow()
        {
            var row = SelectedRow(); if (row == null) return;
            var previous = _snapshot.ReelChainRows.Where(x => x.ReelId == row.ReelId && x.CutSequence < row.CutSequence)
                .OrderByDescending(x => x.CutSequence).FirstOrDefault();
            if (previous == null) return;
            foreach (DataGridViewRow r in grvDsChiTietCuon.Rows)
                if (((ExecutionDetailRow)r.Tag).OperationToken == previous.OperationToken)
                { grvDsChiTietCuon.CurrentCell = r.Cells[0]; return; }
        }
        private void RefreshLocalReconciliation()
        {
            _reconciliationPreview = _draft.HasObservations && _snapshot.CutContext != null
                ? ExecutionReconciliationPlanner.Build(_snapshot.CutContext, _draft.Observations.Values.ToList()).Preview : null;
            if (_reconciliationPreview != null)
                foreach (var balance in _reconciliationPreview.ReelBalances.Values)
                    if (_snapshot.ReelBalances.TryGetValue(balance.ReelId, out var stored)) balance.ReservedLength = stored.ReservedLength;
            RenderReconciliationPreview();
        }
        private void RenderReconciliationPreview()
        {
            if (tbxXemTruocDoiChieu == null) return;
            var lines = new List<string>();
            if (_reconciliationPreview != null)
            {
                lines.AddRange(_reconciliationPreview.ErrorsByKey.Values.Distinct());
                foreach (var c in _reconciliationPreview.Rows.Where(x => x.State != ExecutionReconciliationState.Unreviewed))
                    lines.Add(c.Stored.PlanCode + " · đoạn #" + c.Stored.DetailId + ": " + c.Stored.ActualCutLength + " → " + c.Proposed.ActualCutLength +
                        " m; trước " + c.Proposed.BeforeStart + " → " + c.Proposed.BeforeEnd + "; còn " + c.Proposed.AfterStart + " → " + c.Proposed.AfterEnd + ".");
                foreach (var b in _reconciliationPreview.ReelBalances.Values)
                    lines.Add("Tồn dự kiến: " + b.StockLength + " m · Đặt trước: " + b.ReservedLength + " m" + (b.Shortage > 0 ? " · Thiếu " + b.Shortage + " m; xử lý kế hoạch trước khi cắt tiếp." : "."));
            }
            else
                foreach (var b in _snapshot.ReelBalances.Values.Where(x => x.Shortage > 0))
                    lines.Add("Cuộn đang thiếu " + b.Shortage + " m so với đặt trước. Điều chỉnh thực tế vẫn được lưu.");
            tbxXemTruocDoiChieu.Text = lines.Count == 0 ? "Xác nhận chiều dài và mốc còn lại thực tế. Nếu không khớp, kiểm tra ngược về lần trước." : string.Join(Environment.NewLine, lines);
            foreach (DataGridViewRow r in grvDsChiTietCuon.Rows)
            {
                var row = (ExecutionDetailRow)r.Tag;
                var c = _reconciliationPreview?.Rows.FirstOrDefault(x => x.Stored.OperationToken == row.OperationToken);
                string state = c?.State == ExecutionReconciliationState.NeedsPrevious ? "Cần kiểm tra lần trước" :
                    c?.State == ExecutionReconciliationState.Confirmed ? "Đã xác nhận" :
                    c?.State == ExecutionReconciliationState.Recalculated ? "Sẽ tính lại mốc" :
                    _editorInputs.ContainsKey(row.OperationToken) && !_draft.Observations.ContainsKey(row.OperationToken) ? "Chưa xác nhận" : "";
                r.Cells["colDoiChieu"].Value = state;
                r.Cells["colDoiChieu"].ToolTipText = c?.Message ?? state;
            }
        }
    }
}
